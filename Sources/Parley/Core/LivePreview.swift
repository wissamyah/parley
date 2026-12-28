import Foundation
import Combine

/// Shows words while they are being spoken.
///
/// The speech models work on whole clips, so the audio since the last cut is transcribed again a few times a second.
/// The newest words can still change as more is heard. A word counts as settled once two passes in a row agree on it;
/// only settled words are typed into the field, the rest is shown dimmed in the notch or pill.
/// This text is provisional: the full recording is transcribed again when dictation ends.
@MainActor
final class LivePreview: ObservableObject {
    struct Text: Equatable {
        var settled = ""
        var tentative = ""
        var isEmpty: Bool { settled.isEmpty && tentative.isEmpty }
    }

    @Published private(set) var text = Text()
    /// True when the words are going into the field itself, so the notch or pill needn't repeat them.
    @Published private(set) var isInField = false

    var showsCaption: Bool { !isInField && !text.isEmpty }

    private var loop: Task<Void, Never>?

    /// - Parameters:
    ///   - audio: Returns the 16 kHz samples recorded so far, from the given index on.
    ///   - type: Types the settled words into the field. Returns false if they can't go there.
    func start(audio: @escaping (Int) -> [Float], type: @escaping @MainActor (String) async -> Bool) {
        loop?.cancel()
        text = Text()
        isInField = false
        loop = Task { [weak self] in
            var words = LiveWords()
            var start = 0       // where the current stretch of audio begins
            var heard = 0       // samples covered by the last pass
            var pause = Duration.milliseconds(100)
            while !Task.isCancelled {
                try? await Task.sleep(for: pause)
                if Task.isCancelled { return }
                pause = .milliseconds(100)

                let samples = audio(start)
                guard samples.count >= Self.minimum, start + samples.count - heard >= Self.step else { continue }
                heard = start + samples.count
                guard Self.hasSpeech(samples) else { continue }

                let began = ContinuousClock.now
                // Long stretches are cut at a quiet moment, so each pass stays quick however long you talk.
                let cut = samples.count > Self.longest ? Self.quietPoint(in: samples) : nil
                let clip = cut.map { Array(samples[..<$0]) } ?? samples
                guard let result = try? await Transcriber.shared.transcribe(clip) else { continue }
                if Task.isCancelled { return }
                if let cut {
                    guard let rest = try? await Transcriber.shared.transcribe(Array(samples[cut...])) else { continue }
                    if Task.isCancelled { return }
                    words.close(result.text, rest: rest.text)
                    start += cut
                } else {
                    words.update(result.text)
                }
                // Slow models get breathing room, so the Mac isn't transcribing flat out.
                pause = max(pause, (ContinuousClock.now - began) / 2)

                let next = words.text
                let inField = next.settled.isEmpty ? false : await type(next.settled)
                if Task.isCancelled { return }
                guard let self else { return }
                if !next.settled.isEmpty || !inField { self.isInField = inField }
                self.text = next
            }
        }
    }

    /// Stops at once. A pass or keystrokes may still be in progress: await the returned task before touching the field.
    @discardableResult
    func stop() -> Task<Void, Never>? {
        let running = loop
        loop = nil
        running?.cancel()
        text = Text()
        isInField = false
        return running
    }

    // MARK: Audio

    private static let rate = 16_000
    private static let minimum = rate * 8 / 10
    private static let step = rate * 3 / 10
    /// Under Parakeet's 15 s window, so every pass is a single inference.
    private static let longest = rate * 12

    private static func levels(_ s: [Float], window: Int) -> [Float] {
        stride(from: 0, to: s.count - window + 1, by: window).map { i in
            sqrt(s[i..<(i + window)].reduce(0) { $0 + $1 * $1 } / Float(window))
        }
    }

    /// Whisper invents phrases when given silence.
    private static func hasSpeech(_ s: [Float]) -> Bool {
        (levels(s, window: rate / 10).max() ?? 0) > 0.004
    }

    /// The quietest 200 ms, leaving out the start and the last second and a half, where words are still forming.
    private static func quietPoint(in s: [Float]) -> Int {
        let window = rate / 10
        let l = levels(s, window: window)
        let candidates = (l.count / 2)..<max(l.count / 2 + 1, l.count - 15)
        let best = candidates.min { l[$0] + l[$0 - 1] < l[$1] + l[$1 - 1] } ?? l.count / 2
        return best * window
    }
}

/// Turns a series of changing transcripts into settled and tentative words.
struct LiveWords {
    private var closed: [String] = []
    private var current: [String] = []
    private var settledCount = 0

    /// A new transcript of the audio since the last cut.
    mutating func update(_ transcript: String) {
        var new = Self.split(transcript)
        let agreed = zip(new, current).prefix { Self.key($0) == Self.key($1) }.count
        // Words already shown may be corrected, but never disappear only to come back a moment later.
        settledCount = max(agreed, min(settledCount, new.count))
        // The model wavers over commas and capitals. Once a word is a few words back, stop retyping it for those.
        for i in 0..<max(0, min(agreed, new.count - 4)) { new[i] = current[i] }
        current = new
    }

    /// The audio up to a cut won't be heard again: its words are final as far as the preview goes.
    /// `rest` is the transcript of the audio after the cut; as many words as before stay settled.
    mutating func close(_ transcript: String, rest: String) {
        let shown = closed.count + settledCount
        closed += Self.split(transcript)
        current = Self.split(rest)
        settledCount = min(current.count, max(0, shown - closed.count))
    }

    var text: LivePreview.Text {
        var settled = Array(current.prefix(settledCount))
        // The model ends every clip with a full stop, even mid-sentence.
        if settledCount == current.count, let last = settled.popLast() {
            let bare = last.trimmingCharacters(in: CharacterSet(charactersIn: ".,!?…"))
            settled.append(bare.isEmpty ? last : bare)
        }
        return .init(settled: (closed + settled).joined(separator: " "),
                     tentative: current.dropFirst(settledCount).joined(separator: " "))
    }

    private static func split(_ s: String) -> [String] { s.split(whereSeparator: \.isWhitespace).map(String.init) }

    private static func key(_ w: String) -> String {
        let k = w.lowercased().filter { $0.isLetter || $0.isNumber }
        return k.isEmpty ? w : k
    }
}
