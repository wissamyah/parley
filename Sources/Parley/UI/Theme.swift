import SwiftUI
import AppKit

/// The accent colours the user can choose in Settings › Appearance.
enum AccentTheme: String, CaseIterable, Identifiable {
    case violet, ocean, aurora, rose, sunset, amber, emerald, system
    var id: String { rawValue }

    var title: String {
        switch self {
        case .violet: "Violet"
        case .ocean: "Ocean"
        case .aurora: "Aurora"
        case .rose: "Rose"
        case .sunset: "Sunset"
        case .amber: "Amber"
        case .emerald: "Emerald"
        case .system: "System"
        }
    }

    /// Start and end of the accent gradient (buttons, selected tab, icons).
    var gradientColors: [Color] {
        switch self {
        case .violet: [rgb(0x6B5CFF), rgb(0xC75AF2)]
        case .ocean: [rgb(0x3D5BFF), rgb(0x1EA7E8)]
        case .aurora: [rgb(0x8B3DFF), rgb(0x18B0E0)]
        case .rose: [rgb(0xF0508C), rgb(0xB83CE0)]
        case .sunset: [rgb(0xFF7A3D), rgb(0xF03D78)]
        case .amber: [rgb(0xF5A30B), rgb(0xF2620A)]
        case .emerald: [rgb(0x14B886), rgb(0x0A8FA0)]
        case .system: [Color(nsColor: .controlAccentColor), Color(nsColor: Self.systemAccentEnd)]
        }
    }

    /// Solid accent for tints, soft fills and focus glows.
    var color: Color {
        switch self {
        case .violet: rgb(0x8561FF)
        case .ocean: rgb(0x2F7BFF)
        case .aurora: rgb(0x7058FF)
        case .rose: rgb(0xE2489A)
        case .sunset: rgb(0xFA5A4E)
        case .amber: rgb(0xF08C00)
        case .emerald: rgb(0x10A57F)
        case .system: Color(nsColor: .controlAccentColor)
        }
    }

    /// A lighter accent that stands out on the black notch and pill (Command Mode).
    var bright: Color {
        switch self {
        case .violet: rgb(0xA98CFF)
        case .ocean: rgb(0x5FB4FF)
        case .aurora: rgb(0x9C7BFF)
        case .rose: rgb(0xFF7AB6)
        case .sunset: rgb(0xFF8A6B)
        case .amber: rgb(0xFFBA3D)
        case .emerald: rgb(0x3DDBA8)
        case .system: Color(nsColor: Self.systemAccentEnd)
        }
    }

    var gradient: LinearGradient {
        LinearGradient(colors: gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Follows the macOS accent colour; the gradient ends on a lighter shade of it.
    private static let systemAccentEnd = NSColor(name: nil) { _ in
        NSColor.controlAccentColor.blended(withFraction: 0.35, of: .white) ?? .controlAccentColor
    }
}

private func rgb(_ hex: UInt32) -> Color {
    Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
}

/// Light, dark, or whatever macOS is set to.
enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    @MainActor func apply() {
        NSApp.appearance = switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

private struct AccentThemeKey: EnvironmentKey {
    static let defaultValue: AccentTheme = .violet
}

extension EnvironmentValues {
    var accentTheme: AccentTheme {
        get { self[AccentThemeKey.self] }
        set { self[AccentThemeKey.self] = newValue }
    }
}

/// Styles that read the current theme from the environment when SwiftUI draws them.
/// Views keep writing `Theme.accent` and repaint when the theme changes, with no state lost.
enum Theme {
    static var accent: AccentGradientStyle { AccentGradientStyle() }
    static var accentColor: AccentColorStyle { AccentColorStyle() }
}

struct AccentGradientStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> LinearGradient { environment.accentTheme.gradient }
}

struct AccentColorStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color { environment.accentTheme.color }
}

/// Puts the chosen theme in the environment and keeps it current. Apply at the root of every window.
private struct Themed: ViewModifier {
    @ObservedObject private var settings = Settings.shared
    func body(content: Content) -> some View {
        content.environment(\.accentTheme, settings.accentTheme)
    }
}

extension View {
    func themed() -> some View { modifier(Themed()) }
}

/// The app icon trimmed to its rounded square, for the sidebar and onboarding.
/// The icon sits on Apple's grid (an 824 px body on a 1024 canvas, see scripts/clean-icon.swift),
/// so the transparent margin and shadow are cropped off and the same continuous corner is redrawn.
struct AppLogo: View {
    var size: CGFloat

    var body: some View {
        Image(nsImage: Self.image)
            .resizable()
            .interpolation(.high)
            .antialiased(true)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * Self.corner, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: size * Self.corner, style: .continuous)
                .strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.22), radius: size * 0.06, y: size * 0.03)
    }

    /// Matches the corner clean-icon.swift draws (205.4 px on an 824 px body).
    private static let corner: CGFloat = 0.2493

    /// The body spans 100–924 px of the 1024 px icon on both axes.
    private static let image: NSImage = {
        let source = NSApp.applicationIconImage ?? NSImage()
        let inset = 100.0 / 1024
        return NSImage(size: NSSize(width: 512, height: 512), flipped: false) { rect in
            let s = source.size
            source.draw(in: rect,
                        from: NSRect(x: s.width * inset, y: s.height * inset,
                                     width: s.width * (1 - 2 * inset), height: s.height * (1 - 2 * inset)),
                        operation: .copy, fraction: 1)
            return true
        }
    }()
}
