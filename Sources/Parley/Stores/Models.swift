import Foundation

/// One finished dictation, kept in History.
struct Transcript: Identifiable, Codable, Hashable {
    var id = UUID()
    var date = Date()
    var raw: String            // what the speech model heard
    var polished: String       // what was typed into the app
    var appName: String?
    var bundleID: String?
    var duration: TimeInterval // seconds of speech
    var mode: Mode = .dictation
    var language: String?

    enum Mode: String, Codable { case dictation, command }

    var wordCount: Int { polished.split(whereSeparator: { $0.isWhitespace }).count }
}

/// A word or phrase the user wants spelled a specific way (names, jargon, brands).
struct DictionaryEntry: Identifiable, Codable, Hashable {
    var id = UUID()
    var term: String               // correct spelling
    var soundsLike: String = ""    // optional: what the model tends to mishear, comma separated
    var addedAutomatically = false
}

/// A spoken trigger that expands into longer text ("my calendar link" → URL).
struct Snippet: Identifiable, Codable, Hashable {
    var id = UUID()
    var trigger: String
    var expansion: String
}

/// Writing tone, applied per kind of app.
enum Tone: String, Codable, CaseIterable, Identifiable {
    case formal, casual, veryCasual, excited
    var id: String { rawValue }
    var title: String {
        switch self {
        case .formal: "Formal"
        case .casual: "Casual"
        case .veryCasual: "Very casual"
        case .excited: "Excited"
        }
    }
    var example: String {
        switch self {
        case .formal: "Hi Sam, are we still on for Friday? Please let me know."
        case .casual: "Hey Sam, are we still on for Friday? Let me know."
        case .veryCasual: "hey sam are we still on for friday? lmk"
        case .excited: "Hey Sam! Are we still on for Friday? Let me know!"
        }
    }
    var instruction: String {
        switch self {
        case .formal: "Use a polished, professional tone with full capitalization and punctuation."
        case .casual: "Use a natural, friendly tone with normal capitalization and punctuation."
        case .veryCasual: "Use a relaxed texting tone: mostly lowercase, light punctuation, no trailing period. Keep the user's words."
        case .excited: "Use an upbeat, warm tone. Exclamation marks are welcome where they fit naturally."
        }
    }
}

/// Kinds of apps that get their own tone.
enum AppCategory: String, Codable, CaseIterable, Identifiable {
    case personal, work, email, code, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .personal: "Personal messages"
        case .work: "Work messages"
        case .email: "Email"
        case .code: "Code & terminals"
        case .other: "Everything else"
        }
    }
    var symbol: String {
        switch self {
        case .personal: "message.fill"
        case .work: "bubble.left.and.bubble.right.fill"
        case .email: "envelope.fill"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .other: "doc.text.fill"
        }
    }
    var examples: String {
        switch self {
        case .personal: "Messages, WhatsApp, Telegram, Discord"
        case .work: "Slack, Teams, Linear, Notion"
        case .email: "Mail, Gmail, Outlook, Superhuman"
        case .code: "Cursor, VS Code, Xcode, Terminal"
        case .other: "Notes, Docs, browsers, everything else"
        }
    }
}

enum DictationTrigger: String, Codable, CaseIterable, Identifiable {
    case fn, rightOption, rightCommand, controlOption
    var id: String { rawValue }
    var title: String {
        switch self {
        case .fn: "fn (Globe)"
        case .rightOption: "Right ⌥ Option"
        case .rightCommand: "Right ⌘ Command"
        case .controlOption: "⌃ Control + ⌥ Option"
        }
    }
}

/// Where the dictation status shows: grown out of the MacBook notch, or the floating pill at the bottom.
/// Where words appear while you are still speaking.
enum LiveTextMode: String, CaseIterable, Identifiable {
    /// In the text field, or the notch or pill where that isn't possible.
    case field
    case indicator
    case off
    var id: String { rawValue }
    var title: String {
        switch self {
        case .field: "In the text field"
        case .indicator: "In the notch or pill"
        case .off: "Off"
        }
    }
}

enum IndicatorStyle: String, CaseIterable, Identifiable {
    /// The notch when the screen you're on has one, the pill everywhere else.
    case notch
    case pill
    var id: String { rawValue }
    var title: String {
        switch self {
        case .notch: "Notch (pill on other screens)"
        case .pill: "Pill at the bottom"
        }
    }
}
