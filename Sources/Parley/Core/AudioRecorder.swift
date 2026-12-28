import AVFoundation
import CoreAudio
import Combine

/// Captures the microphone as 16 kHz mono Float samples (what Whisper expects) and publishes live levels for the waveform.
final class AudioRecorder: ObservableObject {
    @Published private(set) var levels: [Float] = Array(repeating: 0, count: 24)
    @Published private(set) var isRecording = false

    private let engine = AVAudioEngine()
    private var samples: [Float] = []
    private let lock = NSLock()
    private var converter: AVAudioConverter?
    private let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!
    private(set) var startedAt: Date?

    static func requestPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .audio)
        default: return false
        }
    }

    static var hasPermission: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }

    func start() throws {
        guard !isRecording else { return }
        lock.lock(); samples.removeAll(keepingCapacity: true); lock.unlock()

        applyPreferredInput()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else { throw RecorderError.noInput }
        converter = AVAudioConverter(from: format, to: target)

        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.process(buffer)
        }
        engine.prepare()
        try engine.start()
        startedAt = Date()
        DispatchQueue.main.async { self.isRecording = true }
    }

    /// What has been recorded so far, from sample `start` on.
    func samples(from start: Int) -> [Float] {
        lock.lock(); defer { lock.unlock() }
        return start < samples.count ? Array(samples[start...]) : []
    }

    /// Stops and returns the captured audio plus its length in seconds.
    func stop() -> (samples: [Float], duration: TimeInterval) {
        guard engine.isRunning else { return ([], 0) }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        lock.lock(); let out = samples; lock.unlock()
        DispatchQueue.main.async {
            self.isRecording = false
            self.levels = Array(repeating: 0, count: self.levels.count)
        }
        return (out, Double(out.count) / 16_000)
    }

    private func process(_ buffer: AVAudioPCMBuffer) {
        guard let converter else { return }
        let ratio = target.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
        var fed = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if fed { status.pointee = .noDataNow; return nil }
            fed = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, let ch = out.floatChannelData?[0] else { return }
        let chunk = Array(UnsafeBufferPointer(start: ch, count: Int(out.frameLength)))
        lock.lock(); samples.append(contentsOf: chunk); lock.unlock()

        // RMS → 0…1 level, eased so the waveform feels alive but not jittery.
        let rms = sqrt(chunk.reduce(0) { $0 + $1 * $1 } / Float(max(chunk.count, 1)))
        let level = min(1, max(0, (20 * log10(max(rms, 1e-6)) + 50) / 40))
        DispatchQueue.main.async {
            var l = self.levels
            l.removeFirst()
            l.append(level)
            self.levels = l
        }
    }

    // MARK: Microphone choice

    struct Mic: Identifiable, Hashable { let id: String; let name: String }

    static func availableMics() -> [Mic] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified)
            .devices.map { Mic(id: $0.uniqueID, name: $0.localizedName) }
    }

    private func applyPreferredInput() {
        let uid = Settings.shared.microphoneID
        guard !uid.isEmpty, let deviceID = Self.audioDeviceID(forUID: uid),
              let unit = engine.inputNode.audioUnit else { return }
        var id = deviceID
        AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &id, UInt32(MemoryLayout<AudioDeviceID>.size))
    }

    private static func audioDeviceID(forUID uid: String) -> AudioDeviceID? {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size)
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids)
        for id in ids {
            var uidAddr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceUID, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var cf: Unmanaged<CFString>?
            var s = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            if AudioObjectGetPropertyData(id, &uidAddr, 0, nil, &s, &cf) == noErr, let str = cf?.takeRetainedValue() as String?, str == uid {
                return id
            }
        }
        return nil
    }

    enum RecorderError: LocalizedError {
        case noInput
        var errorDescription: String? { "No microphone found." }
    }
}

#if DEBUG
extension AudioRecorder {
    /// For the picture in the README.
    func stage(levels: [Float]) { self.levels = levels }
}
#endif
