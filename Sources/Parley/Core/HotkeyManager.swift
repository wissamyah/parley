import AppKit

/// Watches the dictation key system-wide.
///
/// - Hold the key: push-to-talk. Release to finish.
/// - Double-tap the key: hands-free. Tap once more to finish.
/// - Hold the key together with ⌃ Control (⇧ Shift when the key is ⌃⌥): Command Mode, which edits the selected text.
/// - Esc while recording: cancel.
@MainActor
final class HotkeyManager {
    enum Event { case startPushToTalk(command: Bool), finish, cancel, lockHandsFree, upgradeToCommand }

    var onEvent: ((Event) -> Void)?

    private var globalMonitors: [Any] = []
    private var localMonitors: [Any] = []
    private var isDown = false
    private var downAt = Date.distantPast
    private var lastTapUp = Date.distantPast
    private var mode: Mode = .idle
    private var pendingTapCancel: DispatchWorkItem?

    private enum Mode { case idle, holding, awaitingSecondTap, handsFree }

    private let tapThreshold: TimeInterval = 0.28
    private let doubleTapWindow: TimeInterval = 0.40

    func start() {
        stop()
        let flags = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] e in
            MainActor.assumeIsolated { self?.handleFlags(e) }
        }
        let keys = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] e in
            MainActor.assumeIsolated { self?.handleKey(e) }
        }
        globalMonitors = [flags, keys].compactMap { $0 }
        let lf = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] e in
            MainActor.assumeIsolated { self?.handleFlags(e) }; return e
        }
        let lk = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            MainActor.assumeIsolated { self?.handleKey(e) }; return e
        }
        localMonitors = [lf, lk].compactMap { $0 }
    }

    func stop() {
        (globalMonitors + localMonitors).forEach { NSEvent.removeMonitor($0) }
        globalMonitors = []; localMonitors = []
    }

    /// Called by the controller when a session ends for any reason.
    func reset() { mode = .idle; pendingTapCancel?.cancel() }

    // MARK: Key handling

    private func handleKey(_ e: NSEvent) {
        if e.keyCode == 53, mode != .idle { // Esc
            mode = .idle
            pendingTapCancel?.cancel()
            onEvent?(.cancel)
        }
    }

    private func handleFlags(_ e: NSEvent) {
        let trigger = Settings.shared.trigger
        let down = isTriggerDown(e, trigger)
        let command = isCommandModifierDown(e, trigger)

        if down && isDown && command && mode == .holding {
            onEvent?(.upgradeToCommand) // ⌃ pressed after the key
            return
        }
        guard down != isDown else { return }
        isDown = down

        if down { pressed(command: command) } else { released() }
    }

    private func pressed(command: Bool) {
        downAt = Date()
        switch mode {
        case .idle:
            mode = .holding
            onEvent?(.startPushToTalk(command: command))
        case .awaitingSecondTap:
            pendingTapCancel?.cancel()
            mode = .handsFree
            onEvent?(.lockHandsFree)
        case .handsFree:
            mode = .idle
            onEvent?(.finish)
        case .holding:
            break
        }
    }

    private func released() {
        guard mode == .holding else { return }
        let held = Date().timeIntervalSince(downAt)
        if held < tapThreshold && Settings.shared.doubleTapHandsFree {
            // Could be the first half of a double tap: keep listening briefly.
            mode = .awaitingSecondTap
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.mode == .awaitingSecondTap else { return }
                self.mode = .idle
                self.onEvent?(.cancel) // a lone short tap is not a dictation
            }
            pendingTapCancel = work
            DispatchQueue.main.asyncAfter(deadline: .now() + doubleTapWindow, execute: work)
        } else {
            mode = .idle
            onEvent?(.finish)
        }
    }

    // MARK: Key mapping

    private func isTriggerDown(_ e: NSEvent, _ t: DictationTrigger) -> Bool {
        let f = e.modifierFlags
        switch t {
        case .fn:
            // keyCode 63 is the fn/Globe key; checking the flag alone would also catch arrow keys.
            if e.keyCode == 63 { return f.contains(.function) }
            return isDown && f.contains(.function)
        case .rightOption:
            if e.keyCode == 61 { return f.contains(.option) }
            return isDown && f.contains(.option)
        case .rightCommand:
            if e.keyCode == 54 { return f.contains(.command) }
            return isDown && f.contains(.command)
        case .controlOption:
            return f.contains(.control) && f.contains(.option)
        }
    }

    private func isCommandModifierDown(_ e: NSEvent, _ t: DictationTrigger) -> Bool {
        t == .controlOption ? e.modifierFlags.contains(.shift) : e.modifierFlags.contains(.control)
    }
}
