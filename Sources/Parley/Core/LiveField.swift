import AppKit
import ApplicationServices

/// Types provisional text into the field being dictated into, and later swaps it for the finished text.
///
/// It only ever changes text it typed itself. Before each change it checks that the same field is focused and that
/// its own text is right before the cursor; if you click elsewhere or type, it stops for the rest of the dictation.
@MainActor
final class LiveField {
    enum Outcome {
        /// The finished text is in place.
        case replaced
        /// Nothing was typed live: insert the text the usual way.
        case untouched
        /// Live text is in a field that has since changed, so it was left alone.
        case lost
    }

    private let field: AXUIElement
    private let pid: pid_t
    /// Native text views take text directly. Web pages and Electron apps need key events for their editors to notice.
    private let usesKeys: Bool
    private let originalCaret: Int
    private var typed = ""
    private var stopped = false

    /// Terminals report the whole screen as one text field, so own text can't be told apart or selected there.
    private static let terminals = ["com.apple.terminal", "com.googlecode.iterm2", "dev.warp", "ghostty", "kitty",
                                    "alacritty", "wezterm", "co.zeit.hyper", "tabby"]

    /// Chrome and Electron apps only describe their fields to other apps once asked to, and take a moment, so ask early.
    /// Chrome reacts to its role being read; Electron has a switch.
    static func prepare() {
        guard TextInserter.hasAccessibility, let app = NSWorkspace.shared.frontmostApplication else { return }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        let _: String? = AX.attr(element, kAXRoleAttribute)
        guard let url = app.bundleURL,
              FileManager.default.fileExists(atPath: url.appendingPathComponent("Contents/Frameworks/Electron Framework.framework").path)
        else { return }
        AXUIElementSetAttributeValue(element, "AXManualAccessibility" as CFString, kCFBooleanTrue)
    }

    /// The focused field, or nil if it isn't safe to type into while listening.
    init?(context: DictationContext) {
        guard TextInserter.hasAccessibility,
              // Selected text would be replaced by the first word, and Esc couldn't bring it back.
              (context.selectedText ?? "").isEmpty,
              let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier == context.bundleID,
              app.processIdentifier != getpid(),
              let field = AX.focusedElement() else { return nil }
        let id = (app.bundleIdentifier ?? "").lowercased()
        guard !Self.terminals.contains(where: id.contains) else { return nil }
        AXUIElementSetMessagingTimeout(field, 0.25)

        guard let role: String = AX.attr(field, kAXRoleAttribute),
              [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role),
              AX.attr(field, kAXSubroleAttribute) as String? != kAXSecureTextFieldSubrole,
              let selection = AX.selectedRange(field), selection.length == 0,
              // Make sure the text can be read back before typing anything.
              selection.location == 0 || AX.text(field, NSRange(location: selection.location - 1, length: 1)) != nil
        else { return nil }

        var settable: DarwinBoolean = false
        AXUIElementIsAttributeSettable(field, kAXSelectedTextAttribute as CFString, &settable)
        var names: CFArray?
        AXUIElementCopyAttributeNames(field, &names)
        let isWeb = (names as? [String])?.contains("AXDOMIdentifier") == true

        self.field = field
        pid = app.processIdentifier
        usesKeys = isWeb || !settable.boolValue
        originalCaret = selection.location
    }

    /// Changes the live text to `text`. Returns false once live typing isn't possible here.
    func update(to text: String) async -> Bool {
        guard !stopped else { return false }
        // Return would send the message in most chat apps.
        let text = text.replacingOccurrences(of: "\n", with: " ")
        guard text != typed else { return true }
        guard let caret = await ownCaret() else { stopped = true; return false }

        let (delete, insert) = Self.difference(from: typed, to: text)
        if usesKeys {
            pressDelete(times: delete.count)
            type(insert)
        } else {
            let length = delete.utf16.count
            if length > 0 { AX.select(field, NSRange(location: caret.location - length, length: length)) }
            replaceSelection(with: insert)
        }
        typed = text
        if await ownCaret(patience: 60) == nil { stopped = true }
        return !stopped
    }

    /// Swaps the live text for the finished text. An empty string removes it.
    func finish(with text: String) async -> Outcome {
        guard !typed.isEmpty else { return .untouched }
        guard let caret = await ownCaret() else {
            // The app ignored the live text altogether.
            if isFocused, let now = AX.selectedRange(field), now.location == originalCaret, stopped { return .untouched }
            return .lost
        }
        let (delete, insert) = Self.difference(from: typed, to: text)
        if !delete.isEmpty {
            let length = delete.utf16.count
            let range = NSRange(location: caret.location - length, length: length + caret.length)
            AX.select(field, range)
            if await selected(range) {
                // Pasting replaces the selection; only a pure removal needs a key.
                if insert.isEmpty {
                    if usesKeys { pressDelete(times: 1) } else { replaceSelection(with: "") }
                }
            } else {
                // Some editors refuse to be selected from outside. Delete backwards, if the cursor hasn't moved.
                guard await ownCaret() != nil else { return .lost }
                pressDelete(times: delete.count)
                typed = String(typed.dropLast(delete.count))
                guard await ownCaret(patience: 60) != nil else { return .lost }
            }
        }
        if !insert.isEmpty { await TextInserter.insert(insert) }
        typed = ""
        stopped = true
        return .replaced
    }

    // MARK: Checks

    private var isFocused: Bool {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              let now = AX.focusedElement() else { return false }
        return CFEqual(now, field)
    }

    /// The cursor, if this field is focused and the live text is right before it. Apps apply changes
    /// a moment after they are sent, so it looks `patience` times, 10 ms apart.
    private func ownCaret(patience: Int = 15) async -> NSRange? {
        let length = typed.utf16.count
        for attempt in 0..<patience {
            if attempt > 0 { await Self.wait() }
            guard isFocused else { return nil }
            guard let caret = AX.selectedRange(field), caret.location >= length else { continue }
            if length == 0 { return caret }
            if let before = AX.text(field, NSRange(location: caret.location - length, length: length)),
               Self.same(before, typed) { return caret }
        }
        return nil
    }

    private func selected(_ range: NSRange) async -> Bool {
        for attempt in 0..<20 {
            if attempt > 0 { await Self.wait() }
            if AX.selectedRange(field) == range { return isFocused }
        }
        return false
    }

    /// Not cut short when the surrounding task is cancelled: a half-checked edit is worse than a late one.
    private static func wait() async {
        await withCheckedContinuation { c in DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) { c.resume() } }
    }

    /// Web editors use non-breaking spaces, and some fields curl quotes.
    private static func same(_ a: String, _ b: String) -> Bool {
        func plain(_ s: String) -> String {
            s.replacingOccurrences(of: "\u{a0}", with: " ").replacingOccurrences(of: "’", with: "'")
                .replacingOccurrences(of: "“", with: "\"").replacingOccurrences(of: "”", with: "\"")
        }
        return plain(a) == plain(b)
    }

    static func difference(from old: String, to new: String) -> (delete: String, insert: String) {
        let shared = zip(old, new).prefix { $0 == $1 }.count
        return (String(old.dropFirst(shared)), String(new.dropFirst(shared)))
    }

    private func replaceSelection(with text: String) {
        AXUIElementSetAttributeValue(field, kAXSelectedTextAttribute as CFString, text as CFString)
    }

    // MARK: Keys

    /// Sent to the app itself, so a focus change can't redirect them, and without modifiers:
    /// the dictation key is usually still held.
    private func post(_ key: CGKeyCode, _ string: [UniChar] = []) {
        let source = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down) else { continue }
            e.flags = []
            if !string.isEmpty { e.keyboardSetUnicodeString(stringLength: string.count, unicodeString: string) }
            e.postToPid(pid)
        }
    }

    private func pressDelete(times: Int) {
        for _ in 0..<times { post(51) }
    }

    private func type(_ text: String) {
        // One event carries at most 20 UTF-16 units; never split a character between two.
        var chunk: [UniChar] = []
        for c in text {
            let units = Array(String(c).utf16)
            if chunk.count + units.count > 20, !chunk.isEmpty { post(0, chunk); chunk = [] }
            chunk += units
        }
        if !chunk.isEmpty { post(0, chunk) }
    }
}
