import AppKit
import ApplicationServices

/// What the user is dictating into: the app, its category, and the text around the cursor.
struct DictationContext {
    var appName: String?
    var bundleID: String?
    var category: AppCategory = .other
    var windowTitle: String?
    var textBeforeCursor: String?   // used for continuity: capitalization, spacing, topic
    var selectedText: String?
    var fieldIsEmpty = false
}

enum ContextReader {
    static func capture() -> DictationContext {
        var ctx = DictationContext()
        let app = NSWorkspace.shared.frontmostApplication
        ctx.appName = app?.localizedName
        ctx.bundleID = app?.bundleIdentifier
        ctx.category = category(for: app?.bundleIdentifier, name: app?.localizedName)

        guard TextInserter.hasAccessibility, let pid = app?.processIdentifier else { return ctx }
        let appEl = AXUIElementCreateApplication(pid)
        if let win: AXUIElement = AX.attr(appEl, kAXFocusedWindowAttribute) {
            ctx.windowTitle = AX.attr(win, kAXTitleAttribute)
        }
        if ctx.category == .other, let title = ctx.windowTitle?.lowercased() {
            // Browsers: infer from the page.
            if ["gmail", "outlook", "inbox", "superhuman", "proton mail"].contains(where: title.contains) { ctx.category = .email }
            else if ["slack", "teams", "linear", "notion", "jira", "asana"].contains(where: title.contains) { ctx.category = .work }
            else if ["whatsapp", "messenger", "telegram", "discord", "instagram"].contains(where: title.contains) { ctx.category = .personal }
            else if ["github", "gitlab", "stack overflow"].contains(where: title.contains) { ctx.category = .code }
        }
        if let field = AX.focusedElement() {
            let value: String? = AX.attr(field, kAXValueAttribute)
            ctx.selectedText = AX.attr(field, kAXSelectedTextAttribute)
            ctx.fieldIsEmpty = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if let value, let range = AX.selectedRange(field) {
                let ns = value as NSString
                let end = min(range.location, ns.length)
                let start = max(0, end - 600)
                ctx.textBeforeCursor = ns.substring(with: NSRange(location: start, length: end - start))
            }
        }
        return ctx
    }

    static func focusedSelectedText() -> String? {
        guard let el = AX.focusedElement() else { return nil }
        return AX.attr(el, kAXSelectedTextAttribute)
    }

    // MARK: App categories

    static func category(for bundleID: String?, name: String?) -> AppCategory {
        let id = (bundleID ?? "").lowercased()
        let n = (name ?? "").lowercased()
        let table: [(AppCategory, [String])] = [
            (.email, ["com.apple.mail", "com.microsoft.outlook", "com.superhuman", "com.readdle.smartemail", "com.google.gmail", "spark", "airmail", "mimestream"]),
            (.code, ["com.todesktop.230313mzl4w4u92", "cursor", "com.microsoft.vscode", "com.apple.dt.xcode", "com.apple.terminal", "com.googlecode.iterm2", "dev.warp", "jetbrains", "zed", "ghostty", "sublime", "nova"]),
            (.work, ["com.tinyspeck.slackmacgap", "slack", "com.microsoft.teams", "linear", "notion", "com.atlassian", "asana", "clickup", "basecamp", "zoom.us"]),
            (.personal, ["com.apple.mobilesms", "messages", "whatsapp", "telegram", "discord", "signal", "messenger", "instagram", "facebook"]),
        ]
        for (cat, keys) in table where keys.contains(where: { id.contains($0) || n.contains($0) }) { return cat }
        return .other
    }
}

/// Reading and selecting text in other apps through Accessibility.
enum AX {
    static func focusedElement() -> AXUIElement? {
        guard let el: AXUIElement = attr(AXUIElementCreateSystemWide(), kAXFocusedUIElementAttribute) else { return nil }
        // Electron can name the whole page when accessibility came on after the field was clicked.
        guard attr(el, kAXRoleAttribute) as String? == "AXWebArea" else { return el }
        return focusedDescendant(of: el) ?? el
    }

    /// Breadth first, and only for a moment: pages can be huge.
    private static func focusedDescendant(of root: AXUIElement) -> AXUIElement? {
        let deadline = Date().addingTimeInterval(0.05)
        var level: [AXUIElement] = attr(root, kAXChildrenAttribute) ?? []
        while !level.isEmpty {
            var next: [AXUIElement] = []
            for el in level {
                if Date() > deadline { return nil }
                if attr(el, kAXFocusedAttribute) as Bool? == true { return el }
                next += attr(el, kAXChildrenAttribute) as [AXUIElement]? ?? []
            }
            level = next
        }
        return nil
    }

    static func selectedRange(_ el: AXUIElement) -> NSRange? {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXSelectedTextRangeAttribute as CFString, &raw) == .success,
              let raw, CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        var r = CFRange()
        guard AXValueGetValue(raw as! AXValue, .cfRange, &r), r.location >= 0, r.length >= 0 else { return nil }
        return NSRange(location: r.location, length: r.length)
    }

    static func select(_ el: AXUIElement, _ range: NSRange) {
        var r = CFRange(location: range.location, length: range.length)
        guard let value = AXValueCreate(.cfRange, &r) else { return }
        AXUIElementSetAttributeValue(el, kAXSelectedTextRangeAttribute as CFString, value)
    }

    /// Part of the field's text. Asks for just that part, or reads the whole field where that isn't supported.
    static func text(_ el: AXUIElement, _ range: NSRange) -> String? {
        var r = CFRange(location: range.location, length: range.length)
        var out: CFTypeRef?
        if let value = AXValueCreate(.cfRange, &r),
           AXUIElementCopyParameterizedAttributeValue(el, kAXStringForRangeParameterizedAttribute as CFString, value, &out) == .success,
           let s = out as? String, s.utf16.count == range.length { return s }
        guard let all: String = attr(el, kAXValueAttribute) else { return nil }
        let ns = all as NSString
        return NSMaxRange(range) <= ns.length ? ns.substring(with: range) : nil
    }

    static func attr<T>(_ el: AXUIElement, _ name: String) -> T? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success else { return nil }
        return v as? T
    }
}
