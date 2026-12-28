#if DEBUG
import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Draws the moving picture in the README: `swift run Parley --render <folder>`.
/// The pill is the real one. The message is an example, and no settings, history or key are read.
@MainActor enum Demo {
    private static let size = CGSize(width: 860, height: 520), rate = 10.0, length = 17.0

    private static let spoken = "Um, so can we move lunch to one, actually make it one thirty, and I’ll, uh, book the table"
    private static let live = "So can we move lunch to one, actually make it one thirty, and I’ll book the table"
    private static let polished = "Can we move lunch to 1:30? I’ll book the table."
    private static let instruction = "Make this more formal"
    private static let formal = "Would it be possible to move our lunch to 1:30? I would be glad to reserve the table."

    static func render(to folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let controller = DictationController.shared, count = Int(length * rate)
        guard let output = CGImageDestinationCreateWithURL(folder.appendingPathComponent("demo.gif") as CFURL, UTType.gif.identifier as CFString, count, nil) else { return }
        CGImageDestinationSetProperties(output, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)

        let host = NSHostingView(rootView: AnyView(EmptyView()))
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -4000, y: -4000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = host
        window.orderFrontRegardless()
        for frame in 0..<count {
            let time = Double(frame) / rate, phase = phase(at: time)
            if controller.phase != phase { controller.stage(phase) }
            controller.recorder.stage(levels: (0..<24).map { bar in
                let beat = time * 9 + Double(bar) * 0.9
                return Float(max(0.08, 0.45 + 0.3 * sin(beat) + 0.25 * sin(beat * 1.7 + 1)))
            })
            host.rootView = AnyView(Scene(time: time)
                .environmentObject(controller).environmentObject(controller.recorder).environmentObject(controller.live)
                .environment(\.accentTheme, .violet)
                .frame(width: size.width, height: size.height))
            RunLoop.main.run(until: .now + 1 / rate)
            guard let picture = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
            picture.size = size
            host.cacheDisplay(in: host.bounds, to: picture)
            if let image = picture.cgImage {
                CGImageDestinationAddImage(output, image, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFUnclampedDelayTime: 1 / rate]] as CFDictionary)
            }
            if [5, 40, 66, 74, 112, 125, 140].contains(frame) { try? picture.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("demo-\(frame).png")) }
        }
        window.orderOut(nil)
        CGImageDestinationFinalize(output)
    }

    private static func phase(at time: Double) -> DictationController.Phase {
        switch time {
        case ..<0.8: .idle
        case ..<6.2: .listening(handsFree: false, command: false)
        case ..<7.1: .processing(command: false)
        case ..<8.3: .done(polished)
        case ..<10.0: .idle
        case ..<12.1: .listening(handsFree: false, command: true)
        case ..<13.1: .processing(command: true)
        case ..<14.3: .done(formal)
        default: .idle
        }
    }

    private struct Scene: View {
        var time: Double
        @Environment(\.accentTheme) private var theme

        private var isCommand: Bool { (10.0..<12.1).contains(time) }
        private var isTalking: Bool { (0.8..<6.2).contains(time) || isCommand }

        private func words(_ text: String, since start: Double, pace: Double) -> String {
            text.split(separator: " ").prefix(max(0, Int((time - start) / pace))).joined(separator: " ")
        }

        /// What is in the field: the live words, then the finished text in their place.
        private var typed: String {
            switch time {
            case ..<7.1: words(Demo.live, since: 1.5, pace: 0.28)
            case ..<13.1: Demo.polished
            default: Demo.formal
            }
        }

        private var said: String {
            if isCommand { return words(Demo.instruction, since: 10.1, pace: 0.3) }
            return (0.8..<6.2).contains(time) ? words(Demo.spoken, since: 0.8, pace: 0.255) : ""
        }

        var body: some View {
            ZStack(alignment: .top) {
                Color(red: 0.085, green: 0.07, blue: 0.16)
                message.frame(width: 640, height: 268).offset(y: 40)
                Text(said.isEmpty ? " " : "“\(said)…”")
                    .font(.system(size: 19, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.88))
                    .multilineTextAlignment(.center).lineLimit(2)
                    .frame(width: 680, height: 60).offset(y: 326)
                VStack(spacing: 0) {
                    PillView().padding(.bottom, 20).frame(width: 420, height: 100).drawingGroup().padding(.vertical, -20)
                    keys.frame(height: 50)
                }
                .offset(y: 388)
            }
        }

        private var message: some View {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    ForEach([Color(red: 1, green: 0.37, blue: 0.34), Color(red: 1, green: 0.74, blue: 0.18), Color(red: 0.16, green: 0.78, blue: 0.25)], id: \.self) { Circle().fill($0).frame(width: 11, height: 11) }
                    Spacer()
                }
                .overlay { Text("New message").font(.system(size: 13, weight: .semibold)).foregroundStyle(.black) }
                .padding(.horizontal, 14).frame(height: 38).background(Color(white: 0.94))
                line("To", "Dana")
                line("Subject", "Lunch on Friday")
                (Text(typed).foregroundStyle(.black) + Text(time < 9.2 && Int(time * 2) % 2 == 0 ? "|" : "").foregroundStyle(theme.color))
                    .font(.system(size: 18)).lineSpacing(5)
                    .background((9.2..<13.1).contains(time) ? theme.color.opacity(0.25) : .clear)
                    .padding(20)
                Spacer(minLength: 0)
            }
            .background(.white)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }

        private func line(_ label: String, _ value: String) -> some View {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text(label).foregroundStyle(.gray)
                    Text(value).foregroundStyle(.black)
                    Spacer()
                }
                .font(.system(size: 14)).padding(.horizontal, 20).frame(height: 36)
                Rectangle().fill(Color(white: 0.9)).frame(height: 1)
            }
        }

        private var keys: some View {
            HStack(spacing: 8) {
                key("fn", isDown: isTalking)
                if (9.2..<14.3).contains(time) { key("⌃", isDown: isCommand) }
                Text(isTalking ? "Hold and talk" : (time < 0.8 || (9.2..<10).contains(time)) ? "Hold" : "Let go")
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.65)).frame(width: 92, alignment: .leading)
            }
        }

        private func key(_ label: String, isDown: Bool) -> some View {
            Text(label).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 40, height: 32)
                .background(isDown ? AnyShapeStyle(theme.gradient) : AnyShapeStyle(Color.white.opacity(0.14)), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .offset(y: isDown ? 1 : 0)
        }
    }
}
#endif
