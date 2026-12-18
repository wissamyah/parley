import AppKit

/// Start/stop sounds and optional muting of other audio while dictating.
@MainActor
enum Feedback {
    private static var mutedByUs = false

    static func start() {
        play("Tink", volume: 0.35)
        if Settings.shared.muteMediaWhileDictating { setMuted(true) }
    }

    static func stop() {
        if mutedByUs { setMuted(false) }
        play("Pop", volume: 0.3)
    }

    static func cancel() {
        if mutedByUs { setMuted(false) }
        play("Funk", volume: 0.2)
    }

    static func error() { play("Basso", volume: 0.3) }

    private static func play(_ name: String, volume: Float) {
        guard Settings.shared.playSounds, let s = NSSound(named: NSSound.Name(name)) else { return }
        s.volume = volume
        s.play()
    }

    private static func setMuted(_ mute: Bool) {
        if mute {
            // Only mute if not already muted, so we never unmute something the user muted.
            let already = run("output muted of (get volume settings)") == "true"
            guard !already else { return }
            _ = run("set volume with output muted")
            mutedByUs = true
        } else {
            _ = run("set volume without output muted")
            mutedByUs = false
        }
    }

    @discardableResult
    private static func run(_ source: String) -> String? {
        var err: NSDictionary?
        return NSAppleScript(source: source)?.executeAndReturnError(&err).stringValue
    }
}
