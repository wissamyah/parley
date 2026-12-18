import Foundation
import WhisperKit
import FluidAudio
import Combine

/// On-device speech-to-text with WhisperKit or Parakeet (FluidAudio), both Core ML on the Neural Engine.
/// Audio never leaves the Mac.
@MainActor
final class Transcriber: ObservableObject {
    static let shared = Transcriber()

    enum State: Equatable {
        case notLoaded
        case downloading(Double)
        case loading
        case ready
        case failed(String)
    }

    struct ModelOption: Identifiable, Hashable {
        let id: String
        let title: String
        let detail: String
        let size: String
    }

    static let parakeetID = "parakeet-ultra"

    static let models: [ModelOption] = [
        .init(id: parakeetID, title: "Parakeet Ultra", detail: "Fastest, very accurate. English and 24 European languages (not Arabic or Asian languages).", size: "600 MB"),
        .init(id: "openai_whisper-large-v3-v20240930_turbo_632MB", title: "Whisper Large v3 Turbo", detail: "Very accurate, 99 languages. Slower than Parakeet.", size: "632 MB"),
        .init(id: "openai_whisper-small", title: "Small", detail: "Good accuracy, lighter on older Macs.", size: "216 MB"),
        .init(id: "openai_whisper-base", title: "Base", detail: "Fast, fine for clear English.", size: "74 MB"),
        .init(id: "openai_whisper-tiny", title: "Tiny", detail: "Fastest, lowest accuracy.", size: "39 MB"),
    ]

    @Published private(set) var state: State = .notLoaded
    @Published private(set) var loadedModel: String?
    private var whisper: WhisperKit?
    private var parakeet: AsrManager?

    static let modelsFolder: URL = DataStore.folder.appendingPathComponent("Models", isDirectory: true)

    var isReady: Bool { state == .ready }

    func load(_ model: String? = nil) async {
        let name = model ?? Settings.shared.whisperModel
        if loadedModel == name, whisper != nil || parakeet != nil { return }
        whisper = nil
        parakeet = nil
        loadedModel = nil
        if name == Self.parakeetID { return await loadParakeet() }
        do {
            // Use the copy on disk if there is one; only go online the first time.
            let local = Self.modelsFolder.appendingPathComponent("models/argmaxinc/whisperkit-coreml/\(name)")
            let isDownloaded = FileManager.default.fileExists(atPath: local.appendingPathComponent("AudioEncoder.mlmodelc").path)
                && FileManager.default.fileExists(atPath: local.appendingPathComponent("TextDecoder.mlmodelc").path)
            state = isDownloaded ? .loading : .downloading(0)
            let folder = isDownloaded ? local : try await WhisperKit.download(
                variant: name,
                downloadBase: Self.modelsFolder,
                from: "argmaxinc/whisperkit-coreml",
                progressCallback: { p in
                    let f = p.fractionCompleted
                    Task { @MainActor in Transcriber.shared.state = .downloading(f) }
                }
            )
            state = .loading
            let config = WhisperKitConfig(modelFolder: folder.path, verbose: false, logLevel: .error, prewarm: true, load: true, download: false)
            whisper = try await WhisperKit(config)
            loadedModel = name
            state = .ready
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    private func loadParakeet() async {
        // FluidAudio keeps the bundle in a folder named after the repo, next to the path given here.
        let target = Self.modelsFolder.appendingPathComponent("parakeet/ultra", isDirectory: true)
        let isDownloaded = AsrModels.modelsExist(at: target, version: .ultra)
        state = isDownloaded ? .loading : .downloading(0)
        do {
            let models = try await AsrModels.downloadAndLoad(to: target, version: .ultra, progressHandler: { p in
                let f = p.fractionCompleted
                Task { @MainActor in
                    if case .downloading = Transcriber.shared.state { Transcriber.shared.state = .downloading(f) }
                }
            })
            state = .loading
            let manager = AsrManager(config: .default)
            try await manager.loadModels(models)
            // Prewarm: the first inference compiles and loads onto the Neural Engine.
            var warm = TdtDecoderState.make(decoderLayers: await manager.decoderLayerCount)
            _ = try? await manager.transcribe([Float](repeating: 0, count: 16_000), decoderState: &warm)
            parakeet = manager
            loadedModel = Self.parakeetID
            state = .ready
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// Transcribes 16 kHz mono samples.
    /// No decoder prompt is passed: with large-v3 turbo, WhisperKit returns empty text whenever `promptTokens` is set.
    /// The dictionary is applied afterwards in `TextPolisher` instead.
    func transcribe(_ samples: [Float]) async throws -> (text: String, language: String?) {
        if let parakeet {
            var state = TdtDecoderState.make(decoderLayers: await parakeet.decoderLayerCount)
            let result = try await parakeet.transcribe(samples, decoderState: &state)
            let lang = Settings.shared.language
            return (result.text.trimmingCharacters(in: .whitespacesAndNewlines), lang == "auto" ? nil : lang)
        }
        guard let whisper else { throw TranscriberError.notReady }
        let lang = Settings.shared.language
        let options = DecodingOptions(
            task: .transcribe,
            language: lang == "auto" ? nil : lang,
            temperature: 0,
            usePrefillPrompt: true,
            detectLanguage: lang == "auto",
            skipSpecialTokens: true,
            withoutTimestamps: true,
            suppressBlank: true,
            chunkingStrategy: .vad
        )
        let results = try await whisper.transcribe(audioArray: samples, decodeOptions: options)
        let text = results.map(\.text).joined(separator: " ")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (Self.stripHallucinations(text), results.first?.language)
    }

    /// Whisper sometimes "hears" stock phrases in silence.
    private static func stripHallucinations(_ s: String) -> String {
        let junk = ["thank you.", "thanks for watching!", "thanks for watching.", "you", "[blank_audio]", "(silence)", "[music]", "bye."]
        return junk.contains(s.lowercased()) ? "" : s
    }

    enum TranscriberError: LocalizedError {
        case notReady
        var errorDescription: String? { "The speech model is still loading." }
    }
}
