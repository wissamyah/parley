import Foundation
import Combine

/// All user preferences. Saved to UserDefaults on every change; the API key lives in the Keychain.
final class Settings: ObservableObject {
    static let shared = Settings()
    private let d = UserDefaults.standard

    // Hotkeys
    @Published var trigger: DictationTrigger { didSet { d.set(trigger.rawValue, forKey: "trigger") } }
    /// Double-tap the trigger to lock hands-free recording.
    @Published var doubleTapHandsFree: Bool { didSet { d.set(doubleTapHandsFree, forKey: "doubleTapHandsFree") } }

    // Speech model
    @Published var whisperModel: String { didSet { d.set(whisperModel, forKey: "whisperModel") } }
    /// "auto" or an ISO code such as "en", "fr", "ar".
    @Published var language: String { didSet { d.set(language, forKey: "language") } }
    @Published var microphoneID: String { didSet { d.set(microphoneID, forKey: "microphoneID") } }

    // AI
    @Published var aiEnabled: Bool { didSet { d.set(aiEnabled, forKey: "aiEnabled") } }
    @Published var openRouterModel: String { didSet { d.set(openRouterModel, forKey: "openRouterModel") } }
    @Published var commandModel: String { didSet { d.set(commandModel, forKey: "commandModel") } }
    @Published var removeFillers: Bool { didSet { d.set(removeFillers, forKey: "removeFillers") } }
    @Published var autoLearnWords: Bool { didSet { d.set(autoLearnWords, forKey: "autoLearnWords") } }
    @Published var useScreenContext: Bool { didSet { d.set(useScreenContext, forKey: "useScreenContext") } }
    /// Short, plain phrases are finished on the Mac instead of waiting for the AI.
    @Published var skipAIForShortPhrases: Bool { didSet { d.set(skipAIForShortPhrases, forKey: "skipAIForShortPhrases") } }
    @Published var tones: [AppCategory: Tone] { didSet { saveTones() } }
    @Published var customInstructions: String { didSet { d.set(customInstructions, forKey: "customInstructions") } }

    // Behaviour
    @Published var playSounds: Bool { didSet { d.set(playSounds, forKey: "playSounds") } }
    @Published var muteMediaWhileDictating: Bool { didSet { d.set(muteMediaWhileDictating, forKey: "muteMedia") } }
    @Published var showPillWhenIdle: Bool { didSet { d.set(showPillWhenIdle, forKey: "showPillWhenIdle") } }
    @Published var indicatorStyle: IndicatorStyle { didSet { d.set(indicatorStyle.rawValue, forKey: "indicatorStyle") } }
    @Published var liveText: LiveTextMode { didSet { d.set(liveText.rawValue, forKey: "liveText") } }
    @Published var keepHistory: Bool { didSet { d.set(keepHistory, forKey: "keepHistory") } }
    @Published var restoreClipboard: Bool { didSet { d.set(restoreClipboard, forKey: "restoreClipboard") } }
    @Published var hasOnboarded: Bool { didSet { d.set(hasOnboarded, forKey: "hasOnboarded") } }

    // Appearance
    @Published var accentTheme: AccentTheme { didSet { d.set(accentTheme.rawValue, forKey: "accentTheme") } }
    @Published var appearance: AppearanceMode { didSet { d.set(appearance.rawValue, forKey: "appearance") } }

    @Published var apiKey: String { didSet { Keychain.set(apiKey, for: "openrouter") } }

    static let defaultDictationModel = "google/gemini-3.8-flash"
    static let defaultCommandModel = "anthropic/claude-sonnet-5.5"

    private init() {
        d.register(defaults: [
            "trigger": DictationTrigger.fn.rawValue,
            "doubleTapHandsFree": true,
            "whisperModel": "parakeet-ultra",
            "language": "auto",
            "microphoneID": "",
            "aiEnabled": true,
            "openRouterModel": Settings.defaultDictationModel,
            "commandModel": Settings.defaultCommandModel,
            "removeFillers": true,
            "autoLearnWords": true,
            "useScreenContext": true,
            "skipAIForShortPhrases": true,
            "customInstructions": "",
            "playSounds": true,
            "muteMedia": false,
            "showPillWhenIdle": true,
            "indicatorStyle": IndicatorStyle.notch.rawValue,
            "liveText": LiveTextMode.field.rawValue,
            "keepHistory": true,
            "restoreClipboard": true,
            "hasOnboarded": false,
            "accentTheme": AccentTheme.violet.rawValue,
            "appearance": AppearanceMode.system.rawValue,
        ])
        trigger = DictationTrigger(rawValue: d.string(forKey: "trigger") ?? "") ?? .fn
        doubleTapHandsFree = d.bool(forKey: "doubleTapHandsFree")
        whisperModel = d.string(forKey: "whisperModel")!
        language = d.string(forKey: "language")!
        microphoneID = d.string(forKey: "microphoneID")!
        aiEnabled = d.bool(forKey: "aiEnabled")
        // Replace defaults from older builds that OpenRouter no longer serves.
        let retired = ["google/gemini-2.5-flash", "anthropic/claude-sonnet-4.5", "google/gemini-2.5-pro"]
        let savedDictation = d.string(forKey: "openRouterModel")!
        let savedCommand = d.string(forKey: "commandModel")!
        openRouterModel = retired.contains(savedDictation) ? Settings.defaultDictationModel : savedDictation
        commandModel = retired.contains(savedCommand) ? Settings.defaultCommandModel : savedCommand
        removeFillers = d.bool(forKey: "removeFillers")
        autoLearnWords = d.bool(forKey: "autoLearnWords")
        useScreenContext = d.bool(forKey: "useScreenContext")
        skipAIForShortPhrases = d.bool(forKey: "skipAIForShortPhrases")
        customInstructions = d.string(forKey: "customInstructions")!
        playSounds = d.bool(forKey: "playSounds")
        muteMediaWhileDictating = d.bool(forKey: "muteMedia")
        showPillWhenIdle = d.bool(forKey: "showPillWhenIdle")
        indicatorStyle = IndicatorStyle(rawValue: d.string(forKey: "indicatorStyle") ?? "") ?? .notch
        liveText = LiveTextMode(rawValue: d.string(forKey: "liveText") ?? "") ?? .field
        keepHistory = d.bool(forKey: "keepHistory")
        restoreClipboard = d.bool(forKey: "restoreClipboard")
        hasOnboarded = d.bool(forKey: "hasOnboarded")
        accentTheme = AccentTheme(rawValue: d.string(forKey: "accentTheme") ?? "") ?? .violet
        appearance = AppearanceMode(rawValue: d.string(forKey: "appearance") ?? "") ?? .system
        apiKey = Keychain.get("openrouter") ?? ""

        var t: [AppCategory: Tone] = [.personal: .casual, .work: .casual, .email: .formal, .code: .casual, .other: .casual]
        if let saved = d.dictionary(forKey: "tones") as? [String: String] {
            for (k, v) in saved { if let c = AppCategory(rawValue: k), let tone = Tone(rawValue: v) { t[c] = tone } }
        }
        tones = t
    }

    private func saveTones() {
        d.set(Dictionary(uniqueKeysWithValues: tones.map { ($0.key.rawValue, $0.value.rawValue) }), forKey: "tones")
    }

    func tone(for category: AppCategory) -> Tone { tones[category] ?? .casual }
}
