import SwiftUI

struct MenuBarContent: View {
    @EnvironmentObject var settings: Settings
    @EnvironmentObject var store: DataStore
    @EnvironmentObject var controller: DictationController
    @EnvironmentObject var transcriber: Transcriber
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(statusLine)
        Divider()
        Button(controller.phase.isActive ? "Stop Dictation" : "Start Dictation (hands-free)") {
            controller.phase.isActive ? controller.finish() : controller.begin(handsFree: true)
        }
        Button("Paste Last Transcript") { controller.pasteAgain() }
            .disabled(store.history.isEmpty)
        Divider()
        Toggle("AI Polishing", isOn: $settings.aiEnabled)
        Menu("Language") {
            Picker("Language", selection: $settings.language) {
                ForEach(Languages.all, id: \.code) { Text($0.name).tag($0.code) }
            }
            .pickerStyle(.inline)
        }
        Divider()
        Button("Open Parley…") { open() }.keyboardShortcut(",")
        Button("Quit Parley") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }

    private var statusLine: String {
        switch transcriber.state {
        case .downloading(let p): return "Downloading speech model… \(Int(p * 100))%"
        case .loading: return "Loading speech model…"
        case .failed: return "Speech model failed to load"
        case .notLoaded: return "Speech model not loaded"
        case .ready:
            if !TextInserter.hasAccessibility { return "Needs Accessibility permission" }
            return "Ready: hold \(settings.trigger.title) to dictate"
        }
    }

    private func open() {
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "main")
    }
}

enum Languages {
    struct Language { let code: String; let name: String }
    static let all: [Language] = [
        .init(code: "auto", name: "Detect automatically"),
        .init(code: "en", name: "English"), .init(code: "fr", name: "French"), .init(code: "ar", name: "Arabic"),
        .init(code: "es", name: "Spanish"), .init(code: "de", name: "German"), .init(code: "it", name: "Italian"),
        .init(code: "pt", name: "Portuguese"), .init(code: "nl", name: "Dutch"), .init(code: "tr", name: "Turkish"),
        .init(code: "ru", name: "Russian"), .init(code: "zh", name: "Chinese"), .init(code: "ja", name: "Japanese"),
        .init(code: "ko", name: "Korean"), .init(code: "hi", name: "Hindi"), .init(code: "yo", name: "Yoruba"),
        .init(code: "ha", name: "Hausa"), .init(code: "sw", name: "Swahili"), .init(code: "pl", name: "Polish"),
        .init(code: "uk", name: "Ukrainian"), .init(code: "he", name: "Hebrew"), .init(code: "fa", name: "Persian"),
    ]
}
