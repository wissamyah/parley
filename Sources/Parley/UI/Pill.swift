import AppKit
import SwiftUI
import Combine

/// The floating status pill at the bottom of the screen. Never takes focus away from the app you're typing in.
/// `StatusIndicator` decides when it shows; on a screen with a notch the notch is used instead.
@MainActor
final class PillWindowController {
    private let panel: NSPanel

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 120),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let host = NSHostingView(rootView: PillView()
            .environmentObject(DictationController.shared)
            .environmentObject(DictationController.shared.recorder)
            .environmentObject(DictationController.shared.live)
            .environmentObject(Settings.shared)
            .themed())
        host.frame = panel.contentRect(forFrameRect: panel.frame)
        panel.contentView = host
    }

    func update(for phase: DictationController.Phase, visible: Bool) {
        if visible {
            reposition()
            panel.orderFrontRegardless()
        } else {
            panel.orderOut(nil)
        }
        // Idle pill is clickable to start; while working it shouldn't block clicks around it.
        panel.ignoresMouseEvents = phase.isActive
    }

    /// Bottom-centre of the screen the mouse is on, just above the Dock.
    private func reposition() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { return }
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2, y: frame.minY + 14))
    }
}

struct PillView: View {
    @EnvironmentObject var controller: DictationController
    @EnvironmentObject var recorder: AudioRecorder
    @EnvironmentObject var live: LivePreview
    @Environment(\.accentTheme) private var theme
    @State private var hovering = false

    var body: some View {
        VStack {
            Spacer(minLength: 0)
            if case .listening(_, false) = controller.phase, live.showsCaption {
                LiveCaption(text: live.text)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .frame(width: 380)
                    .background(.black.opacity(0.88), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
                    .transition(.opacity.combined(with: .offset(y: 6)))
            }
            content
                .animation(.spring(response: 0.38, dampingFraction: 0.78), value: controller.phase)
                .animation(.spring(response: 0.3, dampingFraction: 0.8), value: hovering)
        }
        .animation(.spring(response: 0.38, dampingFraction: 0.78), value: live.showsCaption)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private var content: some View {
        switch controller.phase {
        case .idle:
            Capsule()
                .fill(.black.opacity(hovering ? 0.85 : 0.45))
                .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
                .overlay {
                    if hovering {
                        HStack(spacing: 6) {
                            Image(systemName: "waveform").font(.system(size: 10, weight: .semibold))
                            Text("Click or hold \(Settings.shared.trigger == .fn ? "fn" : "your key") to dictate")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundStyle(.white.opacity(0.9))
                        .transition(.opacity)
                    }
                }
                .frame(width: hovering ? 230 : 44, height: hovering ? 28 : 8)
                .onHover { hovering = $0 }
                .onTapGesture { controller.begin(handsFree: true) }
                .padding(.bottom, 6)

        case .listening(let handsFree, let command):
            shell(accent: command ? theme.bright : .white) {
                HStack(spacing: 10) {
                    if command {
                        Label("Command", systemImage: "sparkles")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(theme.bright.gradient)
                            .labelStyle(.titleAndIcon)
                    }
                    Waveform(levels: recorder.levels, tint: command ? theme.bright : .white)
                        .frame(width: command ? 92 : 120, height: 22)
                    if handsFree {
                        Button { controller.finish() } label: {
                            Image(systemName: "stop.fill").font(.system(size: 9, weight: .bold))
                                .frame(width: 20, height: 20)
                                .background(.red.gradient, in: Circle())
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

        case .processing(let command):
            shell(accent: command ? theme.bright : .white) {
                HStack(spacing: 8) {
                    ThinkingDots(tint: command ? theme.bright : .white)
                    Text(command ? "Working on it" : "Polishing")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                }
            }

        case .done:
            shell(accent: .green) {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.green)
                    .transition(.scale.combined(with: .opacity))
            }

        case .error(let message):
            shell(accent: .orange) {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(message).lineLimit(1)
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white)
            }
        }
    }

    private func shell<C: View>(accent: Color, @ViewBuilder _ c: () -> C) -> some View {
        c()
            .padding(.horizontal, 14)
            .frame(height: 38)
            .background {
                Capsule().fill(.black.opacity(0.88))
                Capsule().fill(.ultraThinMaterial).opacity(0.25)
            }
            .overlay(Capsule().strokeBorder(accent.opacity(0.35), lineWidth: 0.75))
            .shadow(color: accent.opacity(0.25), radius: 12, y: 2)
            .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
            .environment(\.colorScheme, .dark)
            .transition(.scale(scale: 0.6).combined(with: .opacity))
            .padding(.bottom, 4)
    }
}

/// Live bars driven by microphone level; mirrored so the middle is loudest.
struct Waveform: View {
    var levels: [Float]
    var tint: Color = .white

    var body: some View {
        GeometryReader { geo in
            let count = levels.count
            let spacing: CGFloat = 2.5
            let w = max(1.5, (geo.size.width - spacing * CGFloat(count - 1)) / CGFloat(count))
            HStack(alignment: .center, spacing: spacing) {
                ForEach(0..<count, id: \.self) { i in
                    let centre = 1 - abs(Double(i) - Double(count - 1) / 2) / (Double(count) / 2)
                    let l = CGFloat(levels[i]) * CGFloat(0.55 + 0.45 * centre)
                    Capsule()
                        .fill(tint.opacity(0.55 + 0.45 * Double(l)))
                        .frame(width: w, height: max(3, geo.size.height * l))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .animation(.interpolatingSpring(stiffness: 260, damping: 18), value: levels)
        }
    }
}

struct ThinkingDots: View {
    var tint: Color = .white
    @State private var on = false
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3) { i in
                Circle().fill(tint).frame(width: 5, height: 5)
                    .scaleEffect(on ? 1 : 0.5)
                    .opacity(on ? 1 : 0.35)
                    .animation(.easeInOut(duration: 0.5).repeatForever().delay(Double(i) * 0.15), value: on)
            }
        }
        .onAppear { on = true }
    }
}

/// The words heard so far, on two lines that always show the newest. Words that may still change are dimmed.
struct LiveCaption: View {
    var text: LivePreview.Text

    var body: some View {
        (Text(text.settled).foregroundStyle(.white.opacity(0.95))
            + Text(text.settled.isEmpty || text.tentative.isEmpty ? "" : " ")
            + Text(text.tentative).foregroundStyle(.white.opacity(0.5)))
            .font(.system(size: 12, weight: .medium))
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Older lines slide out at the top.
            .frame(height: Self.height, alignment: .bottom)
            .clipped()
            .animation(.easeOut(duration: 0.15), value: text)
    }

    static let height: CGFloat = 30
}
