import SwiftUI
import Combine

enum Section: String, CaseIterable, Identifiable {
    case home, history, dictionary, snippets, style, settings
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .home: "house"
        case .history: "clock.arrow.circlepath"
        case .dictionary: "character.book.closed"
        case .snippets: "text.badge.plus"
        case .style: "paintbrush"
        case .settings: "gearshape"
        }
    }
    var selectedSymbol: String {
        switch self {
        case .home: "house.fill"
        case .history: "clock.arrow.circlepath"
        case .dictionary: "character.book.closed.fill"
        case .snippets: "text.badge.plus"
        case .style: "paintbrush.fill"
        case .settings: "gearshape.fill"
        }
    }
    var shortcut: KeyEquivalent { KeyEquivalent(Character("\((Section.allCases.firstIndex(of: self) ?? 0) + 1)")) }
}

struct MainView: View {
    @EnvironmentObject var settings: Settings
    @EnvironmentObject var transcriber: Transcriber
    @State private var section: Section = .home
    @AppStorage("sidebarCollapsed") private var storedCollapsed = false
    /// Drives the animation; @AppStorage changes don't animate reliably, so it only persists the value.
    @State private var collapsed = false

    static let sidebarWidth: CGFloat = 228
    private let slide = Animation.spring(response: 0.42, dampingFraction: 0.86)

    var body: some View {
        HStack(spacing: 0) {
            // Always in the hierarchy; its width animates to 0 so the content slides out instead of popping.
            Sidebar(section: $section)
                .frame(width: Self.sidebarWidth)
                .offset(x: collapsed ? -Self.sidebarWidth * 0.35 : 0)
                .opacity(collapsed ? 0 : 1)
                .frame(width: collapsed ? 0 : Self.sidebarWidth, alignment: .trailing)
                .clipped()
                .allowsHitTesting(!collapsed)
                .accessibilityHidden(collapsed)

            detail
                .id(section)
                .transition(.opacity.animation(.easeOut(duration: 0.14)))
                .safeAreaPadding(.top, 22)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .animation(slide, value: collapsed)
        .overlay(alignment: .topLeading) { sidebarToggle }
        .ignoresSafeArea(.container, edges: .top)
        .tint(Theme.accentColor)
        .onAppear {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { collapsed = storedCollapsed }
        }
        .onChange(of: collapsed) { _, v in storedCollapsed = v }
        .onChange(of: settings.appearance) { _, mode in mode.apply() }
        // Lives here, not in Settings, so switching from the sidebar footer loads the model too.
        .onChange(of: settings.whisperModel) { _, m in Task { await transcriber.load(m) } }
        .sheet(isPresented: Binding(get: { !settings.hasOnboarded }, set: { if !$0 { settings.hasOnboarded = true } })) {
            OnboardingView().themed()
        }
        .background {
            // ⌘1…⌘6 jump between sections.
            ForEach(Section.allCases) { s in
                Button("") { section = s }.keyboardShortcut(s.shortcut, modifiers: .command)
                    .opacity(0).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder private var detail: some View {
        switch section {
        case .home: HomeView(section: $section)
        case .history: HistoryView()
        case .dictionary: DictionaryView()
        case .snippets: SnippetsView()
        case .style: StyleView()
        case .settings: SettingsView()
        }
    }

    /// Sits beside the window's traffic lights, like the system sidebar button.
    private var sidebarToggle: some View {
        HoverIconButton(symbol: "sidebar.left", help: collapsed ? "Show sidebar (⌃⌘S)" : "Hide sidebar (⌃⌘S)") {
            withAnimation(slide) { collapsed.toggle() }
        }
        .keyboardShortcut("s", modifiers: [.control, .command])
        .padding(.leading, 74)
        .padding(.top, 3)
    }
}

// MARK: - Sidebar

private struct Sidebar: View {
    @Binding var section: Section
    @Namespace private var ns

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11) {
                AppLogo(size: 38)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Parley").font(.system(size: 15, weight: .bold, design: .rounded))
                    Text("Voice to text").font(.system(size: 10.5, weight: .medium)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 52)
            .padding(.bottom, 22)

            VStack(spacing: 3) {
                ForEach(Section.allCases) { s in
                    SidebarTab(section: s, selected: section == s, namespace: ns) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { section = s }
                    }
                }
            }
            .padding(.horizontal, 10)

            Spacer(minLength: 12)
            EngineFooter(section: $section).padding(12)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(VisualEffect(material: .sidebar).ignoresSafeArea())
        .overlay(alignment: .trailing) { Rectangle().fill(.separator.opacity(0.6)).frame(width: 0.5) }
    }
}

private struct SidebarTab: View {
    let section: Section
    let selected: Bool
    let namespace: Namespace.ID
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: selected ? section.selectedSymbol : section.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(selected ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                    .frame(width: 28, height: 28)
                    .background {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.quaternary.opacity(hovering ? 0.8 : 0.45)))
                    }
                Text(section.title)
                    .font(.system(size: 13.5, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                Spacer()
                if hovering && !selected {
                    Text("⌘\(Section.allCases.firstIndex(of: section)! + 1)")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.tertiary)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 40)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Theme.accentColor.opacity(0.14))
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.accentColor.opacity(0.25), lineWidth: 0.75))
                        .matchedGeometryEffect(id: "selection", in: namespace)
                } else if hovering {
                    RoundedRectangle(cornerRadius: 11, style: .continuous).fill(.quaternary.opacity(0.5))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
    }
}

/// A small square icon button with a hover fill.
struct HoverIconButton: View {
    let symbol: String
    var help: String = ""
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 24)
                .background(hovering ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hovering = $0 }
    }
}

/// Native translucent background (the macOS sidebar material).
struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .sidebar
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = .behindWindow
        v.state = .followsWindowActiveState
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) { v.material = material }
}
