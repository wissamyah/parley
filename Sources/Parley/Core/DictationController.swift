import AppKit
import Combine
import os

/// Runs one dictation from key press to inserted text, and publishes its phase for the floating pill.
@MainActor
final class DictationController: ObservableObject {
    static let shared = DictationController()

    enum Phase: Equatable {
        case idle
        case listening(handsFree: Bool, command: Bool)
        case processing(command: Bool)
        case done(String)
        case error(String)
    }

    @Published private(set) var phase: Phase = .idle
    /// Set when AI polishing last failed (the raw transcript was typed instead); cleared on success.
    @Published private(set) var lastAIError: String?
    let recorder = AudioRecorder()
    private let hotkeys = HotkeyManager()
    private var context = DictationContext()
    private var selection: String?
    private var isCommand = false
    private var maxLengthTimer: Task<Void, Never>?
    private var resetTask: Task<Void, Never>?
    private var work: Task<Void, Never>?

    var lastTranscript: Transcript? { DataStore.shared.history.first }

    func start() {
        hotkeys.onEvent = { [weak self] e in self?.handle(e) }
        hotkeys.start()
    }

    func restartHotkeys() { hotkeys.start() }

    private func handle(_ e: HotkeyManager.Event) {
        switch e {
        case .startPushToTalk(let command): begin(command: command)
        case .upgradeToCommand: Task { await enterCommandMode() }
        case .lockHandsFree:
            if case .listening(_, let c) = phase { phase = .listening(handsFree: true, command: c) }
        case .finish: finish()
        case .cancel: cancel()
        }
    }

    // MARK: Session

    /// Also used by the menu bar's "Start dictation" button (hands-free).
    func begin(command: Bool = false, handsFree: Bool = false) {
        guard !phase.isActive else { return }
        resetTask?.cancel()
        work?.cancel()

        guard AudioRecorder.hasPermission else {
            Task { _ = await AudioRecorder.requestPermission() }
            return show(error: "Allow microphone access for Parley in System Settings.")
        }
        guard Transcriber.shared.isReady else {
            if case .downloading(let p) = Transcriber.shared.state {
                return show(error: "Downloading speech model… \(Int(p * 100))%")
            }
            Task { await Transcriber.shared.load() }
            return show(error: "Speech model is loading, try again in a moment.")
        }

        // Open the OpenRouter connection now, so it is ready by the time the transcript is.
        if Settings.shared.aiEnabled, !Settings.shared.apiKey.isEmpty { OpenRouterClient.prewarm() }

        context = ContextReader.capture()
        selection = nil
        isCommand = false
        do { try recorder.start() } catch { return show(error: error.localizedDescription) }
        Feedback.start()
        phase = .listening(handsFree: handsFree, command: false)
        if command { Task { await enterCommandMode() } }

        maxLengthTimer?.cancel()
        maxLengthTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6 * 60))
            if !Task.isCancelled { self?.finish() }
        }
    }

    private func enterCommandMode() async {
        guard case .listening(let hf, _) = phase else { return }
        isCommand = true
        phase = .listening(handsFree: hf, command: true)
        selection = context.selectedText?.isEmpty == false ? context.selectedText : await TextInserter.selectedText()
    }

    func finish() {
        guard case .listening = phase else { return }
        maxLengthTimer?.cancel()
        hotkeys.reset()
        let (samples, duration) = recorder.stop()
        Feedback.stop()
        guard duration >= 0.35 else { phase = .idle; return }

        let command = isCommand
        phase = .processing(command: command)
        let ctx = context
        let sel = selection

        work = Task {
            do {
                let clock = ContinuousClock()
                let released = clock.now
                let (raw, lang) = try await Transcriber.shared.transcribe(samples)
                let transcribed = clock.now
                guard !raw.isEmpty else { return show(error: "Didn't catch that.") }
                if Task.isCancelled { return }

                let output: String
                if command {
                    output = try await TextPolisher.command(raw, selection: sel, context: ctx)
                } else {
                    do {
                        output = try await TextPolisher.polish(raw, context: ctx)
                        lastAIError = nil
                    } catch {
                        lastAIError = error.localizedDescription
                        // AI unavailable: still type what was said.
                        output = raw
                        Self.log.error("Parley: polishing failed, inserted raw text: \(error.localizedDescription, privacy: .public)")
                    }
                }
                if Task.isCancelled { return }

                // Key release to paste, per stage. No transcript text is logged.
                let polished = clock.now
                let route = command ? "AI, command" : (lastAIError == nil ? TextPolisher.lastRoute : "local, AI failed")
                let usedAI = route.hasPrefix("AI")
                let stage = command ? "command" : "polish"
                let aiModel = usedAI ? (command ? Settings.shared.commandModel : Settings.shared.openRouterModel) : "no AI"
                // Public, so macOS doesn't redact it: only numbers and model names, never the text.
                Self.log.notice("""
                    Parley timing: audio \(String(format: "%.1f", duration), privacy: .public)s \
                    | transcribe \(Self.ms(released, transcribed), privacy: .public)ms (\(Transcriber.shared.loadedModel ?? "?", privacy: .public)) \
                    | \(stage, privacy: .public) \(Self.ms(transcribed, polished), privacy: .public)ms (\(aiModel, privacy: .public)) \
                    | release to paste \(Self.ms(released, polished), privacy: .public)ms | \(output.count, privacy: .public) chars \
                    | \(route, privacy: .public)
                    """)

                await TextInserter.insert(output)
                if !command { CorrectionWatcher.shared.watch(inserted: output) }
                DataStore.shared.add(Transcript(raw: raw, polished: output, appName: ctx.appName, bundleID: ctx.bundleID,
                                                duration: duration, mode: command ? .command : .dictation, language: lang))
                show(done: output)
            } catch {
                show(error: error.localizedDescription)
            }
        }
    }

    func cancel() {
        maxLengthTimer?.cancel()
        work?.cancel()
        hotkeys.reset()
        if recorder.isRecording { _ = recorder.stop(); Feedback.cancel() }
        phase = .idle
    }

    /// Pastes the most recent result again (menu bar and History).
    func pasteAgain(_ text: String? = nil) {
        guard let text = text ?? lastTranscript?.polished else { return }
        Task {
            // Let the menu close and focus return to the previous app first.
            try? await Task.sleep(for: .milliseconds(250))
            await TextInserter.insert(text)
        }
    }

    private static let log = Logger(subsystem: "io.github.wissamyah.parley", category: "dictation")

    private static func ms(_ from: ContinuousClock.Instant, _ to: ContinuousClock.Instant) -> Int {
        let d = to - from
        return Int(d.components.seconds * 1000 + d.components.attoseconds / 1_000_000_000_000_000)
    }

    // MARK: Pill states

    private func show(done text: String) {
        phase = .done(text)
        scheduleReset(after: 1.2)
    }

    private func show(error message: String) {
        Feedback.error()
        phase = .error(message)
        scheduleReset(after: 3)
    }

    private func scheduleReset(after seconds: Double) {
        resetTask?.cancel()
        resetTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.phase = .idle }
        }
    }
}

extension DictationController.Phase {
    var isActive: Bool {
        switch self {
        case .listening, .processing: true
        default: false
        }
    }
}
