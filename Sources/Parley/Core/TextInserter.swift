import AppKit
import ApplicationServices

/// Types text into the frontmost app by pasting, then restores the clipboard.
enum TextInserter {
    static var hasAccessibility: Bool { AXIsProcessTrusted() }

    static func promptForAccessibility() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    static func openAccessibilitySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    static func openMicrophoneSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
    }

    /// Pastes `text` at the cursor, then puts the user's clipboard back.
    @MainActor
    static func insert(_ text: String) async {
        let pb = NSPasteboard.general
        let saved = Settings.shared.restoreClipboard ? snapshot(pb) : nil

        pb.clearContents()
        pb.setString(text, forType: .string)
        // Mark as transient so clipboard managers skip it.
        pb.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))

        pressCmd(key: 9) // V
        if let saved {
            try? await Task.sleep(for: .milliseconds(450))
            if pb.string(forType: .string) == text { restore(saved, to: pb) }
        }
    }

    /// Copies the current selection without disturbing the clipboard. Tries Accessibility first, then ⌘C.
    @MainActor
    static func selectedText() async -> String? {
        if let ax = ContextReader.focusedSelectedText(), !ax.isEmpty { return ax }
        let pb = NSPasteboard.general
        let saved = snapshot(pb)
        let before = pb.changeCount
        pressCmd(key: 8) // C
        try? await Task.sleep(for: .milliseconds(180))
        let copied = pb.changeCount != before ? pb.string(forType: .string) : nil
        restore(saved, to: pb)
        return copied
    }

    private static func pressCmd(key: CGKeyCode) {
        let src = CGEventSource(stateID: .combinedSessionState)
        let down = CGEvent(keyboardEventSource: src, virtualKey: key, keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: key, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    private typealias Snapshot = [[NSPasteboard.PasteboardType: Data]]

    private static func snapshot(_ pb: NSPasteboard) -> Snapshot {
        (pb.pasteboardItems ?? []).map { item in
            var dict: [NSPasteboard.PasteboardType: Data] = [:]
            for t in item.types { if let d = item.data(forType: t) { dict[t] = d } }
            return dict
        }
    }

    private static func restore(_ s: Snapshot, to pb: NSPasteboard) {
        pb.clearContents()
        let items = s.map { dict -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (t, d) in dict { item.setData(d, forType: t) }
            return item
        }
        if !items.isEmpty { pb.writeObjects(items) }
    }
}
