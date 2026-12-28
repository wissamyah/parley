import AppKit
import SwiftUI
import Combine

/// Decides, for every dictation, whether the notch or the pill shows it.
/// The choice is made when dictation starts and kept until it's back to idle, so it never jumps mid-sentence.
@MainActor
final class StatusIndicator {
    private let pill = PillWindowController()
    private let notch = NotchWindowController()
    private var usingNotch = false
    private var lastPhase: DictationController.Phase = .idle
    private var cancellables: Set<AnyCancellable> = []

    init() {
        let controller = DictationController.shared
        controller.$phase
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.update(for: $0) }
            .store(in: &cancellables)
        Settings.shared.$showPillWhenIdle.combineLatest(Settings.shared.$indicatorStyle)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.update(for: controller.phase, rechoose: true) }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.notch.refreshGeometry()
                self?.update(for: controller.phase, rechoose: true)
            }
            .store(in: &cancellables)
    }

    private func update(for phase: DictationController.Phase, rechoose: Bool = false) {
        let settings = Settings.shared
        let notchAvailable = settings.indicatorStyle == .notch && notch.hasNotchScreen
        // Choose when a dictation starts (or settings/screens change), then stick with it until idle.
        if lastPhase == .idle || rechoose {
            usingNotch = notchAvailable && (phase == .idle || NotchWindowController.mouseIsOnNotchScreen)
        }
        lastPhase = phase

        if usingNotch {
            pill.update(for: .idle, visible: false)
            notch.update(for: phase, idleHover: settings.showPillWhenIdle)
        } else {
            // With a notch around, it is the idle affordance; the pill only appears for work on other screens.
            pill.update(for: phase, visible: phase != .idle || (settings.showPillWhenIdle && !notchAvailable))
            notch.update(for: .idle, idleHover: notchAvailable && settings.showPillWhenIdle)
        }
    }
}

// MARK: - Notch window

/// Shared between the notch window and its view: what to show, and the notch's real size.
@MainActor
final class NotchModel: ObservableObject {
    @Published var phase: DictationController.Phase = .idle
    @Published var hovering = false
    @Published var idleHover = true
    /// Whether live words are shown under the notch.
    @Published var captioned = false
    /// The hardware notch, in points.
    @Published var notch = CGSize(width: 185, height: 32)

    enum Look: Equatable { case closed, hover, listening, captioned, processing, done, error }

    var look: Look {
        switch phase {
        case .idle: hovering && idleHover ? .hover : .closed
        case .listening(_, let command): captioned && !command ? .captioned : .listening
        case .processing: .processing
        case .done: .done
        case .error: .error
        }
    }

    /// How far the black shape reaches either side of the notch, and below it.
    var size: CGSize {
        let w = notch.width, h = notch.height
        switch look {
        // A little smaller than the hardware so nothing peeks out around it.
        case .closed: return CGSize(width: w - 10, height: h - 4)
        case .hover: return CGSize(width: w + 2 * 34, height: h + 30)
        case .listening: return CGSize(width: w + 2 * 70, height: h)
        case .captioned: return CGSize(width: max(w + 2 * 96, 380), height: h + LiveCaption.height + 14)
        case .processing: return CGSize(width: w + 2 * 62, height: h)
        case .done: return CGSize(width: w + 2 * 54, height: h)
        case .error: return CGSize(width: max(w + 2 * 96, 380), height: h + 34)
        }
    }

    var topRadius: CGFloat { look == .closed ? 4 : 8 }
    var bottomRadius: CGFloat {
        switch look {
        case .closed: 8
        case .hover, .error, .captioned: 18
        default: 14
        }
    }

    /// Whether clicks should land on the notch rather than pass through to the menu bar or app below.
    var interactive: Bool {
        switch phase {
        case .idle: idleHover
        case .listening(let handsFree, _): handsFree
        default: false
        }
    }
}

/// The NSPanel that sits over the notch. Borderless windows are normally kept below the menu bar;
/// this one is allowed over it.
private final class NotchPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class NotchWindowController {
    private let panel: NotchPanel
    private let model = NotchModel()
    private var screen: NSScreen?
    private var monitors: [Any] = []
    private var cancellables: Set<AnyCancellable> = []

    /// Big enough for the widest state plus room for its glow; the shape inside does the animating.
    private static let canvas = CGSize(width: 520, height: 120)

    init() {
        panel = NotchPanel(contentRect: NSRect(origin: .zero, size: Self.canvas),
                           styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let host = NSHostingView(rootView: NotchView()
            .environmentObject(model)
            .environmentObject(DictationController.shared)
            .environmentObject(DictationController.shared.recorder)
            .environmentObject(DictationController.shared.live)
            .themed())
        host.frame = NSRect(origin: .zero, size: Self.canvas)
        panel.contentView = host

        refreshGeometry()

        let live = DictationController.shared.live
        live.$text.combineLatest(live.$isInField)
            .map { !$0.isEmpty && !$1 }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.model.captioned = $0 }
            .store(in: &cancellables)

        // Mouse-moved monitors don't need Accessibility. They decide when the notch takes clicks,
        // so the transparent canvas around it never blocks the menu bar.
        let handler: (NSEvent) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.mouseMoved() }
        }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: handler) {
            monitors.append(m)
        }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: { e in
            handler(e); return e
        }) {
            monitors.append(m)
        }
        model.$phase.combineLatest(model.$hovering)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.mouseMoved() }
            .store(in: &cancellables)
    }

    /// The built-in display, if it has a notch.
    static var notchScreen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 && $0.auxiliaryTopLeftArea != nil }
    }

    var hasNotchScreen: Bool { screen != nil }

    static var mouseIsOnNotchScreen: Bool {
        guard let s = notchScreen else { return false }
        return NSMouseInRect(NSEvent.mouseLocation, s.frame, false)
    }

    func refreshGeometry() {
        screen = Self.notchScreen
        guard let screen, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea else {
            panel.orderOut(nil)
            return
        }
        let frame = screen.frame
        let width = frame.width - left.width - right.width
        model.notch = CGSize(width: width, height: screen.safeAreaInsets.top)
        let midX = frame.minX + left.width + width / 2
        panel.setFrame(NSRect(x: midX - Self.canvas.width / 2, y: frame.maxY - Self.canvas.height,
                              width: Self.canvas.width, height: Self.canvas.height), display: true)
    }

    func update(for phase: DictationController.Phase, idleHover: Bool) {
        model.idleHover = idleHover
        model.phase = phase
        if phase != .idle { model.hovering = false }
        if screen != nil { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
    }

    /// The black shape's area on screen, a few points generous so the edge is easy to hit.
    private var shapeRect: NSRect {
        guard let screen else { return .zero }
        let size = model.size
        let midX = panel.frame.midX
        return NSRect(x: midX - size.width / 2, y: screen.frame.maxY - size.height,
                      width: size.width, height: size.height).insetBy(dx: -4, dy: -4)
    }

    private func mouseMoved() {
        guard screen != nil else { return }
        let mouse = NSEvent.mouseLocation
        let inside = NSMouseInRect(mouse, shapeRect, false)
        if model.phase == .idle, model.idleHover, model.hovering != inside {
            // Hovering grows the shape; test the exit against the grown shape so it doesn't flicker.
            model.hovering = inside
        }
        panel.ignoresMouseEvents = !(inside && model.interactive)
    }
}

// MARK: - Shape

/// The notch outline: square to the top edge with small flared "ears", rounded at the bottom.
/// The ears make the grown shape read as part of the hardware rather than a badge stuck under it.
struct NotchShape: Shape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set { topRadius = newValue.first; bottomRadius = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let t = topRadius, b = min(bottomRadius, (rect.height - t) / 2, (rect.width - 2 * t) / 2)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.minX + t, y: rect.minY + t), control: CGPoint(x: rect.minX + t, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + t, y: rect.maxY - b))
        p.addQuadCurve(to: CGPoint(x: rect.minX + t + b, y: rect.maxY), control: CGPoint(x: rect.minX + t, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - t - b, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - t, y: rect.maxY - b), control: CGPoint(x: rect.maxX - t, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - t, y: rect.minY + t))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.maxX - t, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

// MARK: - View

struct NotchView: View {
    @EnvironmentObject var model: NotchModel
    @Environment(\.accentTheme) private var theme
    @EnvironmentObject var controller: DictationController
    @EnvironmentObject var recorder: AudioRecorder
    @EnvironmentObject var live: LivePreview

    private let spring = Animation.spring(response: 0.42, dampingFraction: 0.82)

    var body: some View {
        let size = model.size
        let shape = NotchShape(topRadius: model.topRadius, bottomRadius: model.bottomRadius)
        // Content lives inside the black shape and is clipped by that same animated outline,
        // so text can never outlast the black it sits on.
        shape
            .fill(.black)
            .frame(width: size.width, height: size.height)
            .overlay(alignment: .top) {
                content
                    .frame(width: size.width - 2 * model.topRadius, height: size.height, alignment: .top)
            }
            .clipShape(shape)
            .shadow(color: glow.opacity(model.look == .closed ? 0 : 0.35), radius: 10, y: 2)
            .shadow(color: .black.opacity(model.look == .closed ? 0 : 0.4), radius: 8, y: 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(spring, value: model.look)
        .animation(spring, value: model.notch)
        .environment(\.colorScheme, .dark)
        .onTapGesture {
            switch model.phase {
            case .idle: controller.begin(handsFree: true)
            case .listening(true, _): controller.finish()
            default: break
            }
        }
    }

    /// Content leaves quickly, before the shape has visibly shrunk, and arrives once the shape has room for it.
    /// These timings override the shape's spring, which would otherwise leave text fading for half a second.
    private func reveal(offset: CGFloat = 0) -> AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .offset(y: offset))
                .animation(.easeOut(duration: 0.2).delay(0.1)),
            removal: .opacity.animation(.easeIn(duration: 0.08)))
    }

    private var command: Bool {
        switch model.phase {
        case .listening(_, let c), .processing(let c): c
        default: false
        }
    }

    private var tint: Color { command ? theme.bright : .white }

    private var glow: Color {
        switch model.look {
        case .listening, .captioned, .processing: command ? theme.bright : .white.opacity(0.6)
        case .done: .green
        case .error: .orange
        default: .clear
        }
    }

    /// Left and right of the camera; nothing is drawn over the notch itself.
    private func wings<L: View, R: View>(@ViewBuilder left: () -> L, @ViewBuilder right: () -> R) -> some View {
        HStack(spacing: 0) {
            left().frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: model.notch.width - 2 * model.topRadius)
            right().frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .frame(height: model.notch.height)
    }

    private var listeningWings: some View {
        wings {
            if case .listening(true, _) = model.phase {
                Image(systemName: "stop.fill")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 18, height: 18)
                    .background(.red.gradient, in: Circle())
                    .help("Stop dictation")
            } else if command {
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.bright.gradient)
            } else {
                RecordingDot()
            }
        } right: {
            Waveform(levels: Array(recorder.levels.suffix(9)), tint: tint)
                .frame(width: 40, height: 16)
        }
    }

    @ViewBuilder private var content: some View {
        switch model.look {
        case .closed:
            Color.clear

        case .hover:
            VStack(spacing: 0) {
                Color.clear.frame(height: model.notch.height)
                HStack(spacing: 6) {
                    Image(systemName: "waveform").font(.system(size: 10, weight: .semibold))
                    Text("Click or hold \(Settings.shared.trigger == .fn ? "fn" : "your key") to dictate")
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(.white.opacity(0.85))
                .frame(height: 26)
            }
            .transition(reveal(offset: -4))

        // One branch for both, so the waveform carries on while the caption opens below it.
        case .listening, .captioned:
            VStack(spacing: 0) {
                listeningWings
                if model.look == .captioned {
                    LiveCaption(text: live.text)
                        .padding(.horizontal, 20)
                        .padding(.top, 2)
                        .transition(reveal(offset: -4))
                }
            }
            .transition(reveal())

        case .processing:
            wings {
                Image(systemName: command ? "sparkles" : "text.redaction")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(command ? AnyShapeStyle(theme.bright.gradient) : AnyShapeStyle(.white.opacity(0.7)))
                    .symbolEffect(.pulse)
            } right: {
                ThinkingDots(tint: tint).scaleEffect(0.8)
            }
            .transition(reveal())

        case .done:
            wings {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .green)
                    .transition(.scale.combined(with: .opacity))
            } right: {
                Text("Done").font(.system(size: 11, weight: .semibold)).foregroundStyle(.green)
            }
            .transition(reveal())

        case .error:
            VStack(spacing: 0) {
                wings {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11)).foregroundStyle(.orange)
                } right: {
                    EmptyView()
                }
                if case .error(let message) = model.phase {
                    Text(message)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.horizontal, 22)
                        .frame(height: 30)
                }
            }
            .transition(reveal(offset: -4))
        }
    }
}

/// Small red dot that breathes while the mic is open.
private struct RecordingDot: View {
    @State private var on = false
    var body: some View {
        Circle()
            .fill(.red)
            .frame(width: 7, height: 7)
            .shadow(color: .red.opacity(on ? 0.9 : 0.3), radius: on ? 4 : 1)
            .opacity(on ? 1 : 0.6)
            .animation(.easeInOut(duration: 0.8).repeatForever(), value: on)
            .onAppear { on = true }
            .padding(.leading, 4)
    }
}
