import DarkMatterCore
import SwiftUI

// MARK: - User-selectable appearance

enum AppTheme: String, CaseIterable, Identifiable {
    case midnight
    case graphite
    case amoled
    case daylight
    case system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .midnight: return "Midnight"
        case .graphite: return "Graphite"
        case .amoled: return "AMOLED"
        case .daylight: return "Daylight"
        case .system: return "System"
        }
    }

    var subtitle: String {
        switch self {
        case .midnight: return "Deep indigo dark"
        case .graphite: return "Neutral charcoal"
        case .amoled: return "True black OLED"
        case .daylight: return "Crisp light"
        case .system: return "Match macOS"
        }
    }

    var symbolName: String {
        switch self {
        case .midnight: return "moon.stars.fill"
        case .graphite: return "circle.lefthalf.filled"
        case .amoled: return "sun.max.fill"
        case .daylight: return "sun.haze.fill"
        case .system: return "desktopcomputer"
        }
    }
}

enum AccentChoice: String, CaseIterable, Identifiable {
    case indigo
    case violet
    case blue
    case teal
    case pink
    case amber

    var id: String { rawValue }

    var title: String {
        switch self {
        case .indigo: return "Indigo"
        case .violet: return "Violet"
        case .blue: return "Blue"
        case .teal: return "Teal"
        case .pink: return "Pink"
        case .amber: return "Amber"
        }
    }

    /// Accent tuned for dark surfaces.
    var darkColor: Color {
        switch self {
        case .indigo: return Color(dmHex: 0x7B86FF)
        case .violet: return Color(dmHex: 0xA877FF)
        case .blue: return Color(dmHex: 0x4FA3FF)
        case .teal: return Color(dmHex: 0x35D0BE)
        case .pink: return Color(dmHex: 0xFF6FA5)
        case .amber: return Color(dmHex: 0xFFB04D)
        }
    }

    /// Slightly deeper accent tuned for light surfaces.
    var lightColor: Color {
        switch self {
        case .indigo: return Color(dmHex: 0x4B55E8)
        case .violet: return Color(dmHex: 0x7C45D8)
        case .blue: return Color(dmHex: 0x1F6FE0)
        case .teal: return Color(dmHex: 0x0F8F84)
        case .pink: return Color(dmHex: 0xD93B74)
        case .amber: return Color(dmHex: 0xC46A0A)
        }
    }

    func color(isDark: Bool) -> Color { isDark ? darkColor : lightColor }

    func onAccent(isDark: Bool) -> Color {
        guard isDark else { return .white }
        switch self {
        case .teal, .amber: return Color(dmHex: 0x0A1016)
        default: return .white
        }
    }
}

// MARK: - Palette

struct ThemePalette {
    let theme: AppTheme
    let isDark: Bool
    let preferredColorScheme: ColorScheme?

    // Surfaces
    let windowBackground: Color
    let chatBackground: Color
    let sidebarBackground: Color
    let headerBackground: Color
    let threadBackground: Color
    let surface: Color
    let panelBackground: Color
    let hoverFill: Color
    let border: Color
    let separator: Color

    // Accent & semantic
    let accent: Color
    let accentSoft: Color
    let accentBorder: Color
    let onAccent: Color
    let mention: Color
    let replyBackground: Color
    let reactionBackground: Color
    let reactionMineBackground: Color
    let online: Color
    let away: Color
    let dnd: Color
    let scrim: Color
    let shadow: Color

    // Login backdrop
    let loginBackground: [Color]
    let loginTitle: Color
    let loginSubtitle: Color
    let loginLabel: Color
    let loginCard: Color
    let loginCardBorder: Color
    let loginError: Color
    let loginFooter: Color
    let loginGlow: Color

    static func resolve(theme: AppTheme, systemScheme: ColorScheme, accent choice: AccentChoice) -> ThemePalette {
        let concrete: AppTheme
        if theme == .system {
            concrete = systemScheme == .dark ? .midnight : .daylight
        } else {
            concrete = theme
        }
        let isDark = concrete != .daylight
        let accent = choice.color(isDark: isDark)
        let onAccent = choice.onAccent(isDark: isDark)
        var preferred: ColorScheme? {
            switch theme {
            case .system: return nil
            case .daylight: return .light
            default: return .dark
            }
        }

        switch concrete {
        case .midnight, .system:
            return base(
                theme: theme,
                preferred: preferred,
                isDark: true,
                accent: accent,
                onAccent: onAccent,
                window: Color(dmHex: 0x0D0F17),
                chat: Color(dmHex: 0x0F1219),
                sidebar: Color(dmHex: 0x0A0C13),
                header: Color(dmHex: 0x11141D),
                thread: Color(dmHex: 0x0D1018),
                surface: Color(dmHex: 0x191D2A),
                panel: Color(dmHex: 0x181C28),
                hover: Color.white.opacity(0.055),
                border: Color.white.opacity(0.085),
                separator: Color.white.opacity(0.07),
                mention: Color(dmHex: 0xE63E57),
                loginBase: Color(dmHex: 0x060812),
                loginMid: Color(dmHex: 0x111735),
                loginGlowBase: 0.42
            )
        case .graphite:
            return base(
                theme: theme,
                preferred: preferred,
                isDark: true,
                accent: accent,
                onAccent: onAccent,
                window: Color(dmHex: 0x18181B),
                chat: Color(dmHex: 0x1B1B1F),
                sidebar: Color(dmHex: 0x121215),
                header: Color(dmHex: 0x1E1E23),
                thread: Color(dmHex: 0x16161A),
                surface: Color(dmHex: 0x27272D),
                panel: Color(dmHex: 0x232329),
                hover: Color.white.opacity(0.065),
                border: Color.white.opacity(0.095),
                separator: Color.white.opacity(0.075),
                mention: Color(dmHex: 0xE5484D),
                loginBase: Color(dmHex: 0x0C0C0F),
                loginMid: Color(dmHex: 0x26262E),
                loginGlowBase: 0.22
            )
        case .amoled:
            return base(
                theme: theme,
                preferred: preferred,
                isDark: true,
                accent: accent,
                onAccent: onAccent,
                window: Color(dmHex: 0x000000),
                chat: Color(dmHex: 0x000000),
                sidebar: Color(dmHex: 0x000000),
                header: Color(dmHex: 0x08080A),
                thread: Color(dmHex: 0x050506),
                surface: Color(dmHex: 0x101013),
                panel: Color(dmHex: 0x0C0C0F),
                hover: Color.white.opacity(0.085),
                border: Color.white.opacity(0.13),
                separator: Color.white.opacity(0.11),
                mention: Color(dmHex: 0xFF3B55),
                loginBase: Color(dmHex: 0x000000),
                loginMid: Color(dmHex: 0x08080C),
                loginGlowBase: 0.16
            )
        case .daylight:
            return base(
                theme: theme,
                preferred: preferred,
                isDark: false,
                accent: accent,
                onAccent: onAccent,
                window: Color(dmHex: 0xF4F5F9),
                chat: Color(dmHex: 0xFFFFFF),
                sidebar: Color(dmHex: 0xEDEFF5),
                header: Color(dmHex: 0xFFFFFF),
                thread: Color(dmHex: 0xF8F9FC),
                surface: Color(dmHex: 0xFFFFFF),
                panel: Color(dmHex: 0xFFFFFF),
                hover: Color.black.opacity(0.045),
                border: Color.black.opacity(0.09),
                separator: Color.black.opacity(0.075),
                mention: Color(dmHex: 0xE0354F),
                loginBase: Color(dmHex: 0xEDF0FF),
                loginMid: Color(dmHex: 0xFFFFFF),
                loginGlowBase: 0.20
            )
        }
    }

    private static func base(
        theme: AppTheme,
        preferred: ColorScheme?,
        isDark: Bool,
        accent: Color,
        onAccent: Color,
        window: Color,
        chat: Color,
        sidebar: Color,
        header: Color,
        thread: Color,
        surface: Color,
        panel: Color,
        hover: Color,
        border: Color,
        separator: Color,
        mention: Color,
        loginBase: Color,
        loginMid: Color,
        loginGlowBase: Double
    ) -> ThemePalette {
        ThemePalette(
            theme: theme,
            isDark: isDark,
            preferredColorScheme: preferred,
            windowBackground: window,
            chatBackground: chat,
            sidebarBackground: sidebar,
            headerBackground: header,
            threadBackground: thread,
            surface: surface,
            panelBackground: panel,
            hoverFill: hover,
            border: border,
            separator: separator,
            accent: accent,
            accentSoft: accent.opacity(isDark ? 0.17 : 0.12),
            accentBorder: accent.opacity(isDark ? 0.5 : 0.45),
            onAccent: onAccent,
            mention: mention,
            replyBackground: accent.opacity(isDark ? 0.13 : 0.10),
            reactionBackground: isDark ? Color.white.opacity(0.065) : Color.black.opacity(0.05),
            reactionMineBackground: accent.opacity(isDark ? 0.17 : 0.12),
            online: Color(dmHex: 0x3DCB78),
            away: Color(dmHex: 0xF2B33D),
            dnd: Color(dmHex: 0xE14552),
            scrim: Color.black.opacity(isDark ? 0.45 : 0.22),
            shadow: Color.black.opacity(isDark ? 0.40 : 0.16),
            loginBackground: [loginBase, loginMid, accent.opacity(loginGlowBase)],
            loginTitle: isDark ? .white : Color(dmHex: 0x111321),
            loginSubtitle: isDark ? Color.white.opacity(0.65) : Color(dmHex: 0x3C4157),
            loginLabel: isDark ? Color.white.opacity(0.76) : Color(dmHex: 0x3C4157),
            loginCard: isDark ? Color.white.opacity(0.055) : Color.white.opacity(0.82),
            loginCardBorder: isDark ? Color.white.opacity(0.11) : Color.black.opacity(0.08),
            loginError: isDark ? Color(dmHex: 0xFF8F8F) : Color(dmHex: 0xC22B3C),
            loginFooter: isDark ? Color.white.opacity(0.44) : Color(dmHex: 0x5A6076),
            loginGlow: accent.opacity(isDark ? 0.30 : 0.16)
        )
    }

    /// Preview palette for the theme picker (uses the current system scheme for "System").
    static func preview(for theme: AppTheme, systemScheme: ColorScheme, accent: AccentChoice) -> ThemePalette {
        resolve(theme: theme, systemScheme: systemScheme, accent: accent)
    }
}

// MARK: - Environment

private struct PaletteKey: EnvironmentKey {
    static let defaultValue = ThemePalette.resolve(theme: .midnight, systemScheme: .dark, accent: .indigo)
}

extension EnvironmentValues {
    var palette: ThemePalette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

/// Wraps content with the stored theme and accent, injecting the resolved palette and
/// preferred color scheme. Use at the root of every window/scene.
struct ThemeScope<Content: View>: View {
    @AppStorage(AppearanceStorage.themeKey) private var themeRaw = AppTheme.midnight.rawValue
    @AppStorage(AppearanceStorage.accentKey) private var accentRaw = AccentChoice.indigo.rawValue
    @Environment(\.colorScheme) private var systemScheme
    @ViewBuilder var content: () -> Content

    var body: some View {
        let palette = ThemePalette.resolve(
            theme: AppTheme(rawValue: themeRaw) ?? .midnight,
            systemScheme: systemScheme,
            accent: AccentChoice(rawValue: accentRaw) ?? .indigo
        )
        content()
            .environment(\.palette, palette)
            .preferredColorScheme(palette.preferredColorScheme)
            .tint(palette.accent)
    }
}

enum AppearanceStorage {
    static let themeKey = "dm.theme"
    static let accentKey = "dm.accent"
}

extension Color {
    init(dmHex hex: UInt32, opacity: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}
