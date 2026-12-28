import SwiftUI
import AppKit
import ServiceManagement

@main
struct ParleyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var settings = Settings.shared
    @StateObject private var store = DataStore.shared
    @StateObject private var controller = DictationController.shared
    @StateObject private var transcriber = Transcriber.shared

    init() {
        let arguments = CommandLine.arguments
        // Shows that the app can start, without opening it. The release checks use it.
        if arguments.contains("--version") {
            print("Parley", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "(not in an app)")
            exit(0)
        }
        #if DEBUG
        if let i = arguments.firstIndex(of: "--render"), arguments.indices.contains(i + 1) {
            _ = NSApplication.shared
            Demo.render(to: URL(fileURLWithPath: arguments[i + 1]))
            exit(0)
        }
        #endif
    }

    var body: some Scene {
        Window("Parley", id: "main") {
            MainView()
                .environmentObject(settings)
                .environmentObject(store)
                .environmentObject(controller)
                .environmentObject(transcriber)
                .themed()
                .frame(minWidth: 860, minHeight: 580)
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified(showsTitle: false))
        .defaultSize(width: 1040, height: 680)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .pasteboard) {
                Button("Paste Last Transcript") { controller.pasteAgain() }
                    .keyboardShortcut("v", modifiers: [.control, .command])
            }
        }

        MenuBarExtra {
            MenuBarContent()
                .environmentObject(settings)
                .environmentObject(store)
                .environmentObject(controller)
                .environmentObject(transcriber)
                .themed()
        } label: {
            Image(systemName: menuIcon)
        }
    }

    private var menuIcon: String {
        switch controller.phase {
        case .listening: "waveform.circle.fill"
        case .processing: "ellipsis.circle.fill"
        default: "waveform"
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var indicator: StatusIndicator?

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            Settings.shared.appearance.apply()
            indicator = StatusIndicator()
            DictationController.shared.start()
            Task {
                _ = await AudioRecorder.requestPermission()
                await Transcriber.shared.load()
            }
            Task { await OpenRouterClient.loadCatalogIfNeeded() }
            // Keyboard monitoring only works once Accessibility is granted; pick it up as soon as it is.
            if !TextInserter.hasAccessibility { pollAccessibility() }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { NSApp.windows.first { $0.identifier?.rawValue == "main" }?.makeKeyAndOrderFront(nil) }
        return true
    }

    @MainActor
    private func pollAccessibility() {
        Task { @MainActor in
            while !TextInserter.hasAccessibility { try? await Task.sleep(for: .seconds(1.5)) }
            DictationController.shared.restartHotkeys()
        }
    }
}

enum LaunchAtLogin {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }
    static func set(_ on: Bool) {
        do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
        catch { NSLog("Parley: launch at login failed: \(error)") }
    }
}
