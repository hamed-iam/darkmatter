import DarkMatterCore
import SwiftUI

// MARK: - Appearance & theme choices

enum AppearanceMode: String, CaseIterable, Identifiable {
    case light
    case dark
    case system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: return "Light"
        case .dark: return "Dark"
        case .system: return "System"
        }
    }

    var symbolName: String {
        switch self {
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        case .system: return "circle.lefthalf.filled"
        }
    }

    /// Resolves this mode to a concrete light/dark scheme, following the OS for `.system`.
    func resolvedScheme(systemScheme: ColorScheme) -> ColorScheme {
        switch self {
        case .light: return .light
        case .dark: return .dark
        case .system: return systemScheme == .dark ? .dark : .light
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch self {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil
        }
    }
}

enum AppTheme: String, CaseIterable, Identifiable {
    // Signature themes
    case imessage
    case onePiece
    case demonSlayer
    case soloLeveling
    case sakura
    case gotham
    case matrix
    // Classic themes
    case midnight
    case graphite
    case amoled
    case daylight

    var id: String { rawValue }

    var isSignature: Bool {
        switch self {
        case .imessage, .onePiece, .demonSlayer, .soloLeveling, .sakura, .gotham, .matrix: return true
        default: return false
        }
    }

    var title: String {
        switch self {
        case .imessage: return "iMessage"
        case .onePiece: return "One Piece"
        case .demonSlayer: return "Demon Slayer"
        case .soloLeveling: return "Solo Leveling"
        case .sakura: return "Sakura"
        case .gotham: return "Gotham"
        case .matrix: return "Matrix"
        case .midnight: return "Midnight"
        case .graphite: return "Graphite"
        case .amoled: return "AMOLED"
        case .daylight: return "Daylight"
        }
    }

    var subtitle: String {
        switch self {
        case .imessage: return "Clean bubbles & Apple blue"
        case .onePiece: return "Parchment, gold & open seas"
        case .demonSlayer: return "Washi paper & flame"
        case .soloLeveling: return "Abyss blue & monarch glow"
        case .sakura: return "Soft pink & drifting petals"
        case .gotham: return "Bat-signal noir"
        case .matrix: return "Phosphor green & digital rain"
        case .midnight: return "Deep indigo calm"
        case .graphite: return "Neutral charcoal"
        case .amoled: return "True black OLED"
        case .daylight: return "Crisp sky light"
        }
    }

    var symbolName: String {
        switch self {
        case .imessage: return "bubble.left.and.bubble.right.fill"
        case .onePiece: return "sailboat.fill"
        case .demonSlayer: return "flame.fill"
        case .soloLeveling: return "sparkles"
        case .sakura: return "camera.macro"
        case .gotham: return "moon.stars.fill"
        case .matrix: return "terminal.fill"
        case .midnight: return "moon.fill"
        case .graphite: return "circle.lefthalf.filled"
        case .amoled: return "sun.max.fill"
        case .daylight: return "sun.haze.fill"
        }
    }
}

enum AccentChoice: String, CaseIterable, Identifiable {
    case theme
    case indigo
    case violet
    case blue
    case teal
    case pink
    case amber

    var id: String { rawValue }

    var title: String {
        switch self {
        case .theme: return "Theme"
        case .indigo: return "Indigo"
        case .violet: return "Violet"
        case .blue: return "Blue"
        case .teal: return "Teal"
        case .pink: return "Pink"
        case .amber: return "Amber"
        }
    }

    /// Accent tuned for dark surfaces (nil means the theme's own curated accent).
    var darkColor: Color? {
        switch self {
        case .theme: return nil
        case .indigo: return dmHex(0x7B86FF)
        case .violet: return dmHex(0xA877FF)
        case .blue: return dmHex(0x4FA3FF)
        case .teal: return dmHex(0x35D0BE)
        case .pink: return dmHex(0xFF6FA5)
        case .amber: return dmHex(0xFFB04D)
        }
    }

    /// Deeper accent tuned for light surfaces and tinted sidebars.
    var lightColor: Color? {
        switch self {
        case .theme: return nil
        case .indigo: return dmHex(0x3F49D0)
        case .violet: return dmHex(0x6C37C6)
        case .blue: return dmHex(0x155EC7)
        case .teal: return dmHex(0x0A6F66)
        case .pink: return dmHex(0xB6285D)
        case .amber: return dmHex(0x935106)
        }
    }

    func color(isDark: Bool) -> Color? { isDark ? darkColor : lightColor }

    func onAccent(isDark: Bool) -> Color {
        isDark ? dmHex(0x0A1016) : .white
    }
}

enum MessageStyle {
    case standard
    case bubbles
}

enum ThemeBackdrop: String {
    case none
    case aurora
    case stars
    case waves
    case flames
    case portal
    case sakura
    case gotham
    case matrix
}

enum SidebarSelectionStyle {
    case filled
    case tinted
}

// MARK: - Palette

struct ThemePalette {
    let theme: AppTheme
    let appearance: AppearanceMode
    let isDark: Bool
    let resolvedScheme: ColorScheme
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

    // Text
    let textPrimary: Color
    let textSecondary: Color
    let textTertiary: Color

    // Accent & semantic
    let accent: Color
    let accentText: Color
    let accentSoft: Color
    let accentBorder: Color
    let onAccent: Color
    let mention: Color
    let mentionText: Color
    let replyBackground: Color
    let reactionBackground: Color
    let reactionMineBackground: Color
    let online: Color
    let away: Color
    let dnd: Color
    let scrim: Color
    let shadow: Color

    // Sidebar
    let sidebarSelectionTinted: Bool
    let sidebarSelectionFill: Color
    let sidebarSelectionForeground: Color

    // Message bubbles
    let messageStyle: MessageStyle
    let incomingBubble: Color
    let incomingBubbleText: Color
    let outgoingBubble: Color
    let outgoingBubbleText: Color

    // Theme character
    let backdropKind: ThemeBackdrop
    let backdropTint: Color
    let backdropOpacity: Double
    let fontDesign: Font.Design
    let displayFontDesign: Font.Design
    let cornerRadius: CGFloat
    let inputCornerRadius: CGFloat
    let bubbleCornerRadius: CGFloat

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

    static func resolve(
        theme: AppTheme,
        appearance: AppearanceMode,
        systemScheme: ColorScheme,
        accent choice: AccentChoice,
        highContrast: Bool = false
    ) -> ThemePalette {
        let scheme = appearance.resolvedScheme(systemScheme: systemScheme)
        let isDark = scheme == .dark
        let spec = ThemeSpec.make(theme: theme, isDark: isDark)
        let border = highContrast ? spec.border.opacity(1.8) : spec.border
        let separator = highContrast ? spec.separator.opacity(1.8) : spec.separator
        let hoverFill = highContrast ? spec.hover.opacity(1.5) : spec.hover

        let override = choice.color(isDark: isDark)
        let accent = override ?? spec.accent
        let onAccent = override != nil ? choice.onAccent(isDark: isDark) : spec.onAccent
        let accentText = override ?? spec.accentText
        let outgoingBubble = override ?? spec.outgoingBubble
        let outgoingBubbleText = override != nil ? onAccent : spec.outgoingBubbleText
        let tinted = spec.sidebarSelection == .tinted

        return ThemePalette(
            theme: theme,
            appearance: appearance,
            isDark: isDark,
            resolvedScheme: scheme,
            preferredColorScheme: appearance.preferredColorScheme,
            windowBackground: spec.window,
            chatBackground: spec.chat,
            sidebarBackground: spec.sidebar,
            headerBackground: spec.header,
            threadBackground: spec.thread,
            surface: spec.surface,
            panelBackground: spec.panel,
            hoverFill: hoverFill,
            border: border,
            separator: separator,
            textPrimary: spec.textPrimary,
            textSecondary: spec.textSecondary,
            textTertiary: spec.textTertiary,
            accent: accent,
            accentText: accentText,
            accentSoft: accent.opacity(isDark ? 0.18 : 0.12),
            accentBorder: accent.opacity(isDark ? 0.5 : 0.42),
            onAccent: onAccent,
            mention: spec.mention,
            mentionText: spec.mentionText,
            replyBackground: accent.opacity(isDark ? 0.14 : 0.10),
            reactionBackground: spec.reactionBackground,
            reactionMineBackground: accent.opacity(isDark ? 0.18 : 0.13),
            online: dmHex(0x3DCB78),
            away: dmHex(0xF2B33D),
            dnd: dmHex(0xE14552),
            scrim: Color.black.opacity(isDark ? 0.46 : 0.22),
            shadow: Color.black.opacity(isDark ? 0.42 : 0.16),
            sidebarSelectionTinted: tinted,
            sidebarSelectionFill: tinted ? accent.opacity(isDark ? 0.24 : 0.13) : accent,
            sidebarSelectionForeground: tinted ? accentText : onAccent,
            messageStyle: spec.style,
            incomingBubble: spec.incomingBubble,
            incomingBubbleText: spec.incomingBubbleText,
            outgoingBubble: outgoingBubble,
            outgoingBubbleText: outgoingBubbleText,
            backdropKind: spec.backdrop,
            backdropTint: override ?? spec.backdropTint,
            backdropOpacity: spec.backdropOpacity,
            fontDesign: spec.font,
            displayFontDesign: spec.displayFont,
            cornerRadius: spec.corner,
            inputCornerRadius: spec.inputCorner,
            bubbleCornerRadius: spec.bubbleCorner,
            loginBackground: [spec.loginBase, spec.loginMid, accent.opacity(spec.loginGlow)],
            loginTitle: spec.loginTitle,
            loginSubtitle: spec.loginSubtitle,
            loginLabel: spec.loginLabel,
            loginCard: spec.loginCard,
            loginCardBorder: spec.loginCardBorder,
            loginError: spec.loginError,
            loginFooter: spec.loginFooter,
            loginGlow: accent.opacity(isDark ? 0.30 : 0.16)
        )
    }
}

// MARK: - Theme specifications

private struct ThemeSpec {
    let window: Color
    let chat: Color
    let sidebar: Color
    let header: Color
    let thread: Color
    let surface: Color
    let panel: Color
    let hover: Color
    let border: Color
    let separator: Color
    let textPrimary: Color
    let textSecondary: Color
    let textTertiary: Color
    let accent: Color
    let accentText: Color
    let onAccent: Color
    let mention: Color
    let mentionText: Color
    let reactionBackground: Color
    let incomingBubble: Color
    let incomingBubbleText: Color
    let outgoingBubble: Color
    let outgoingBubbleText: Color
    let loginBase: Color
    let loginMid: Color
    let loginTitle: Color
    let loginSubtitle: Color
    let loginLabel: Color
    let loginCard: Color
    let loginCardBorder: Color
    let loginError: Color
    let loginFooter: Color
    let loginGlow: Double
    let style: MessageStyle
    let backdrop: ThemeBackdrop
    let backdropTint: Color
    let backdropOpacity: Double
    let font: Font.Design
    let displayFont: Font.Design
    let sidebarSelection: SidebarSelectionStyle
    let corner: CGFloat
    let inputCorner: CGFloat
    let bubbleCorner: CGFloat

    static func make(theme: AppTheme, isDark: Bool) -> ThemeSpec {
        let white = Color.white
        switch (theme, isDark) {
        // MARK: iMessage
        case (.imessage, false):
            return ThemeSpec(
                window: dmHex(0xFFFFFF), chat: dmHex(0xFFFFFF), sidebar: dmHex(0xF5F5F8), header: dmHex(0xFBFBFD),
                thread: dmHex(0xFFFFFF), surface: dmHex(0xF2F2F7), panel: dmHex(0xFFFFFF),
                hover: Color.black.opacity(0.05), border: Color.black.opacity(0.09), separator: Color.black.opacity(0.075),
                textPrimary: dmHex(0x111114), textSecondary: dmHex(0x5E5E66), textTertiary: dmHex(0x6F6F78),
                accent: dmHex(0x0066CC), accentText: dmHex(0x0056B8), onAccent: white, mention: dmHex(0xD92D20), mentionText: white,
                reactionBackground: Color.black.opacity(0.055),
                incomingBubble: dmHex(0xE9E9EB), incomingBubbleText: dmHex(0x111114),
                outgoingBubble: dmHex(0x0066CC), outgoingBubbleText: white,
                loginBase: dmHex(0xEEF4FF), loginMid: dmHex(0xFFFFFF), loginTitle: dmHex(0x111114),
                loginSubtitle: dmHex(0x5E5E66), loginLabel: dmHex(0x4A4A52), loginCard: white.opacity(0.86),
                loginCardBorder: Color.black.opacity(0.08), loginError: dmHex(0xC22B3C), loginFooter: dmHex(0x606773), loginGlow: 0.16,
                style: .bubbles, backdrop: .aurora, backdropTint: dmHex(0x4C8DFF), backdropOpacity: 0.10,
                font: .default, displayFont: .default, sidebarSelection: .tinted, corner: 16, inputCorner: 20, bubbleCorner: 19
            )
        case (.imessage, true):
            return ThemeSpec(
                window: dmHex(0x000000), chat: dmHex(0x000000), sidebar: dmHex(0x111114), header: dmHex(0x0D0D10),
                thread: dmHex(0x050507), surface: dmHex(0x1C1C1E), panel: dmHex(0x1C1C1E),
                hover: white.opacity(0.07), border: white.opacity(0.12), separator: white.opacity(0.10),
                textPrimary: dmHex(0xF5F5F7), textSecondary: dmHex(0xA1A1AA), textTertiary: dmHex(0x8A8A93),
                accent: dmHex(0x0A6FD8), accentText: dmHex(0x5AC8FA), onAccent: white, mention: dmHex(0xFF453A), mentionText: dmHex(0x260806),
                reactionBackground: white.opacity(0.09),
                incomingBubble: dmHex(0x26252A), incomingBubbleText: dmHex(0xF5F5F7),
                outgoingBubble: dmHex(0x0A6FD8), outgoingBubbleText: white,
                loginBase: dmHex(0x000000), loginMid: dmHex(0x0B1220), loginTitle: white,
                loginSubtitle: white.opacity(0.62), loginLabel: white.opacity(0.74), loginCard: white.opacity(0.065),
                loginCardBorder: white.opacity(0.12), loginError: dmHex(0xFF8F8F), loginFooter: white.opacity(0.42), loginGlow: 0.22,
                style: .bubbles, backdrop: .aurora, backdropTint: dmHex(0x5AA7FF), backdropOpacity: 0.14,
                font: .default, displayFont: .default, sidebarSelection: .tinted, corner: 16, inputCorner: 20, bubbleCorner: 19
            )

        // MARK: One Piece
        case (.onePiece, false):
            return ThemeSpec(
                window: dmHex(0xF4E9D2), chat: dmHex(0xFBF4E3), sidebar: dmHex(0xEFE0BF), header: dmHex(0xFBF4E3),
                thread: dmHex(0xF7EEDB), surface: dmHex(0xFFFAEF), panel: dmHex(0xFFFAEF),
                hover: dmHex(0x7A4A12, 0.085), border: dmHex(0xA88A52, 0.42), separator: dmHex(0xA88A52, 0.34),
                textPrimary: dmHex(0x1B2A3A), textSecondary: dmHex(0x4A5B68), textTertiary: dmHex(0x655A45),
                accent: dmHex(0xC7263D), accentText: dmHex(0xB31F34), onAccent: white, mention: dmHex(0xB3232F), mentionText: white,
                reactionBackground: dmHex(0x7A4A12, 0.08),
                incomingBubble: dmHex(0xF0E3C6), incomingBubbleText: dmHex(0x1B2A3A),
                outgoingBubble: dmHex(0xC7263D), outgoingBubbleText: white,
                loginBase: dmHex(0xF1DFB8), loginMid: dmHex(0xFBF3E0), loginTitle: dmHex(0x152536),
                loginSubtitle: dmHex(0x4A5B68), loginLabel: dmHex(0x3C4B58), loginCard: white.opacity(0.72),
                loginCardBorder: dmHex(0xA88A52, 0.38), loginError: dmHex(0xA81E2C), loginFooter: dmHex(0x675D49), loginGlow: 0.18,
                style: .standard, backdrop: .waves, backdropTint: dmHex(0x1F5F8B), backdropOpacity: 0.11,
                font: .serif, displayFont: .serif, sidebarSelection: .filled, corner: 12, inputCorner: 11, bubbleCorner: 14
            )
        case (.onePiece, true):
            return ThemeSpec(
                window: dmHex(0x061624), chat: dmHex(0x092033), sidebar: dmHex(0x051320), header: dmHex(0x0B2438),
                thread: dmHex(0x081C2E), surface: dmHex(0x102D44), panel: dmHex(0x0D2639),
                hover: white.opacity(0.065), border: dmHex(0x7FB4D8, 0.24), separator: dmHex(0x7FB4D8, 0.18),
                textPrimary: dmHex(0xF6ECD6), textSecondary: dmHex(0xBAC9D6), textTertiary: dmHex(0x8199AD),
                accent: dmHex(0xF2B84B), accentText: dmHex(0xF7C96A), onAccent: dmHex(0x1A1206), mention: dmHex(0xFF6B6B), mentionText: dmHex(0x240808),
                reactionBackground: white.opacity(0.075),
                incomingBubble: dmHex(0x123249), incomingBubbleText: dmHex(0xF6ECD6),
                outgoingBubble: dmHex(0xF2B84B), outgoingBubbleText: dmHex(0x1A1206),
                loginBase: dmHex(0x03101B), loginMid: dmHex(0x0C2438), loginTitle: dmHex(0xF9F0DC),
                loginSubtitle: dmHex(0xBAC9D6), loginLabel: dmHex(0xC9D6E1), loginCard: white.opacity(0.065),
                loginCardBorder: dmHex(0x7FB4D8, 0.24), loginError: dmHex(0xFF9C9C), loginFooter: dmHex(0x8BA3B6), loginGlow: 0.28,
                style: .standard, backdrop: .waves, backdropTint: dmHex(0x59C7EE), backdropOpacity: 0.14,
                font: .serif, displayFont: .serif, sidebarSelection: .filled, corner: 12, inputCorner: 11, bubbleCorner: 14
            )

        // MARK: Demon Slayer
        case (.demonSlayer, false):
            return ThemeSpec(
                window: dmHex(0xF1EBDD), chat: dmHex(0xFAF6EE), sidebar: dmHex(0xEDE5D4), header: dmHex(0xFAF6EE),
                thread: dmHex(0xF6F1E6), surface: dmHex(0xFFFFFF), panel: dmHex(0xFFFDF8),
                hover: dmHex(0x2B2B2B, 0.055), border: dmHex(0x3A342B, 0.16), separator: dmHex(0x3A342B, 0.12),
                textPrimary: dmHex(0x1D1B17), textSecondary: dmHex(0x575047), textTertiary: dmHex(0x625C50),
                accent: dmHex(0x1E7A50), accentText: dmHex(0x176642), onAccent: white, mention: dmHex(0xC8202F), mentionText: white,
                reactionBackground: dmHex(0x2B2B2B, 0.06),
                incomingBubble: dmHex(0xEDE6D8), incomingBubbleText: dmHex(0x1D1B17),
                outgoingBubble: dmHex(0x1E7A50), outgoingBubbleText: white,
                loginBase: dmHex(0xECE5D6), loginMid: dmHex(0xFAF6EE), loginTitle: dmHex(0x1D1B17),
                loginSubtitle: dmHex(0x575047), loginLabel: dmHex(0x4B453C), loginCard: white.opacity(0.82),
                loginCardBorder: dmHex(0x3A342B, 0.14), loginError: dmHex(0xB01F2C), loginFooter: dmHex(0x6E6659), loginGlow: 0.16,
                style: .standard, backdrop: .flames, backdropTint: dmHex(0x1E7A50), backdropOpacity: 0.10,
                font: .default, displayFont: .serif, sidebarSelection: .filled, corner: 10, inputCorner: 10, bubbleCorner: 14
            )
        case (.demonSlayer, true):
            return ThemeSpec(
                window: dmHex(0x080B10), chat: dmHex(0x0D1219), sidebar: dmHex(0x07090D), header: dmHex(0x111823),
                thread: dmHex(0x0B1017), surface: dmHex(0x17202D), panel: dmHex(0x121A26),
                hover: white.opacity(0.065), border: white.opacity(0.105), separator: white.opacity(0.085),
                textPrimary: dmHex(0xF3F1EA), textSecondary: dmHex(0xADB4C0), textTertiary: dmHex(0x929BAA),
                accent: dmHex(0xFF6B4A), accentText: dmHex(0xFF8A6E), onAccent: dmHex(0x1E0A05), mention: dmHex(0xFF4D5E), mentionText: dmHex(0x24060A),
                reactionBackground: white.opacity(0.07),
                incomingBubble: dmHex(0x182130), incomingBubbleText: dmHex(0xF3F1EA),
                outgoingBubble: dmHex(0xFF6B4A), outgoingBubbleText: dmHex(0x1E0A05),
                loginBase: dmHex(0x05070B), loginMid: dmHex(0x111824), loginTitle: dmHex(0xF6F2E9),
                loginSubtitle: dmHex(0xADB4C0), loginLabel: dmHex(0xC2C8D2), loginCard: white.opacity(0.065),
                loginCardBorder: white.opacity(0.12), loginError: dmHex(0xFF9A9A), loginFooter: dmHex(0x8B93A3), loginGlow: 0.30,
                style: .standard, backdrop: .flames, backdropTint: dmHex(0xFF6B4A), backdropOpacity: 0.16,
                font: .default, displayFont: .serif, sidebarSelection: .filled, corner: 10, inputCorner: 10, bubbleCorner: 14
            )

        // MARK: Solo Leveling
        case (.soloLeveling, false):
            return ThemeSpec(
                window: dmHex(0xE9EEF8), chat: dmHex(0xF7F9FD), sidebar: dmHex(0xE1E8F4), header: dmHex(0xFFFFFF),
                thread: dmHex(0xF2F5FB), surface: dmHex(0xFFFFFF), panel: dmHex(0xFFFFFF),
                hover: dmHex(0x152A55, 0.06), border: dmHex(0x1B2A4A, 0.14), separator: dmHex(0x1B2A4A, 0.10),
                textPrimary: dmHex(0x0B1630), textSecondary: dmHex(0x46567A), textTertiary: dmHex(0x505D7A),
                accent: dmHex(0x3F49E0), accentText: dmHex(0x333CC2), onAccent: white, mention: dmHex(0xC7245E), mentionText: white,
                reactionBackground: dmHex(0x152A55, 0.06),
                incomingBubble: dmHex(0xE8EDF9), incomingBubbleText: dmHex(0x0B1630),
                outgoingBubble: dmHex(0x3F49E0), outgoingBubbleText: white,
                loginBase: dmHex(0xE3E9F8), loginMid: dmHex(0xF8FAFF), loginTitle: dmHex(0x0B1630),
                loginSubtitle: dmHex(0x46567A), loginLabel: dmHex(0x34456A), loginCard: white.opacity(0.84),
                loginCardBorder: dmHex(0x1B2A4A, 0.14), loginError: dmHex(0xB01E48), loginFooter: dmHex(0x56637F), loginGlow: 0.20,
                style: .standard, backdrop: .portal, backdropTint: dmHex(0x3F49E0), backdropOpacity: 0.10,
                font: .default, displayFont: .rounded, sidebarSelection: .filled, corner: 7, inputCorner: 8, bubbleCorner: 12
            )
        case (.soloLeveling, true):
            return ThemeSpec(
                window: dmHex(0x04060C), chat: dmHex(0x070A12), sidebar: dmHex(0x03050A), header: dmHex(0x0A0F1B),
                thread: dmHex(0x060912), surface: dmHex(0x0E1526), panel: dmHex(0x0B1120),
                hover: white.opacity(0.065), border: dmHex(0x6C8CFF, 0.22), separator: dmHex(0x6C8CFF, 0.14),
                textPrimary: dmHex(0xE8EEFF), textSecondary: dmHex(0x98A8CB), textTertiary: dmHex(0x8191B8),
                accent: dmHex(0x4D8DFF), accentText: dmHex(0x7FB0FF), onAccent: dmHex(0x04101F), mention: dmHex(0xFF4D7D), mentionText: dmHex(0x260612),
                reactionBackground: white.opacity(0.07),
                incomingBubble: dmHex(0x121C33), incomingBubbleText: dmHex(0xE8EEFF),
                outgoingBubble: dmHex(0x4D8DFF), outgoingBubbleText: dmHex(0x04101F),
                loginBase: dmHex(0x02040A), loginMid: dmHex(0x0B1226), loginTitle: dmHex(0xEAF0FF),
                loginSubtitle: dmHex(0x98A8CB), loginLabel: dmHex(0xB4C1DE), loginCard: white.opacity(0.06),
                loginCardBorder: dmHex(0x6C8CFF, 0.24), loginError: dmHex(0xFF9AAE), loginFooter: dmHex(0x7F8EB0), loginGlow: 0.34,
                style: .standard, backdrop: .portal, backdropTint: dmHex(0x4D8DFF), backdropOpacity: 0.19,
                font: .default, displayFont: .rounded, sidebarSelection: .filled, corner: 7, inputCorner: 8, bubbleCorner: 12
            )

        // MARK: Sakura
        case (.sakura, false):
            return ThemeSpec(
                window: dmHex(0xFFF2F7), chat: dmHex(0xFFF8FB), sidebar: dmHex(0xFFE8F2), header: dmHex(0xFFF5F9),
                thread: dmHex(0xFFF2F8), surface: dmHex(0xFFFFFF), panel: dmHex(0xFFFFFF),
                hover: dmHex(0xC2477C, 0.075), border: dmHex(0xC2477C, 0.17), separator: dmHex(0xC2477C, 0.12),
                textPrimary: dmHex(0x3A1B2E), textSecondary: dmHex(0x7A4B65), textTertiary: dmHex(0x85566F),
                accent: dmHex(0xC92E70), accentText: dmHex(0xAD1F5A), onAccent: white, mention: dmHex(0xCC2864), mentionText: white,
                reactionBackground: dmHex(0xC2477C, 0.075),
                incomingBubble: dmHex(0xFFE3EF), incomingBubbleText: dmHex(0x3A1B2E),
                outgoingBubble: dmHex(0xC92E70), outgoingBubbleText: white,
                loginBase: dmHex(0xFFE3EF), loginMid: dmHex(0xFFF8FC), loginTitle: dmHex(0x3A1B2E),
                loginSubtitle: dmHex(0x7A4B65), loginLabel: dmHex(0x6B3D56), loginCard: white.opacity(0.80),
                loginCardBorder: dmHex(0xC2477C, 0.18), loginError: dmHex(0xB01E58), loginFooter: dmHex(0x7E5269), loginGlow: 0.34,
                style: .bubbles, backdrop: .sakura, backdropTint: dmHex(0xFF8FBE), backdropOpacity: 0.26,
                font: .rounded, displayFont: .rounded, sidebarSelection: .tinted, corner: 16, inputCorner: 16, bubbleCorner: 18
            )
        case (.sakura, true):
            return ThemeSpec(
                window: dmHex(0x1B1022), chat: dmHex(0x211528), sidebar: dmHex(0x160D1C), header: dmHex(0x271931),
                thread: dmHex(0x1B1122), surface: dmHex(0x2D1E37), panel: dmHex(0x281A32),
                hover: dmHex(0xFF9CC9, 0.08), border: dmHex(0xFF9CC9, 0.18), separator: dmHex(0xFF9CC9, 0.13),
                textPrimary: dmHex(0xFFF0F7), textSecondary: dmHex(0xD5B0C8), textTertiary: dmHex(0xBD9BB0),
                accent: dmHex(0xFF8DBE), accentText: dmHex(0xFFA9CE), onAccent: dmHex(0x2A0A18), mention: dmHex(0xFF5C95), mentionText: dmHex(0x2A0A18),
                reactionBackground: white.opacity(0.07),
                incomingBubble: dmHex(0x34213F), incomingBubbleText: dmHex(0xFFEAF4),
                outgoingBubble: dmHex(0xFF7FB4), outgoingBubbleText: dmHex(0x2A0A18),
                loginBase: dmHex(0x150C1B), loginMid: dmHex(0x281833), loginTitle: dmHex(0xFFF0F7),
                loginSubtitle: dmHex(0xD5B0C8), loginLabel: dmHex(0xE6C6DA), loginCard: white.opacity(0.07),
                loginCardBorder: dmHex(0xFF9CC9, 0.20), loginError: dmHex(0xFFA3C2), loginFooter: dmHex(0xC49BB4), loginGlow: 0.34,
                style: .bubbles, backdrop: .sakura, backdropTint: dmHex(0xFF9CC9), backdropOpacity: 0.28,
                font: .rounded, displayFont: .rounded, sidebarSelection: .tinted, corner: 16, inputCorner: 16, bubbleCorner: 18
            )

        // MARK: Gotham
        case (.gotham, false):
            return ThemeSpec(
                window: dmHex(0xE4E8EF), chat: dmHex(0xF3F5F9), sidebar: dmHex(0xD9DFE9), header: dmHex(0xF8FAFC),
                thread: dmHex(0xEEF1F6), surface: dmHex(0xFFFFFF), panel: dmHex(0xFFFFFF),
                hover: dmHex(0x0B1220, 0.06), border: dmHex(0x0B1220, 0.15), separator: dmHex(0x0B1220, 0.11),
                textPrimary: dmHex(0x0B1220), textSecondary: dmHex(0x44516A), textTertiary: dmHex(0x4E5A6E),
                accent: dmHex(0x8A6508), accentText: dmHex(0x715205), onAccent: white, mention: dmHex(0xB3261E), mentionText: white,
                reactionBackground: dmHex(0x0B1220, 0.06),
                incomingBubble: dmHex(0xE2E7F0), incomingBubbleText: dmHex(0x0B1220),
                outgoingBubble: dmHex(0x8A6508), outgoingBubbleText: white,
                loginBase: dmHex(0xDDE3EC), loginMid: dmHex(0xF6F8FB), loginTitle: dmHex(0x0B1220),
                loginSubtitle: dmHex(0x44516A), loginLabel: dmHex(0x303C52), loginCard: white.opacity(0.86),
                loginCardBorder: dmHex(0x0B1220, 0.13), loginError: dmHex(0xA61F18), loginFooter: dmHex(0x505D71), loginGlow: 0.12,
                style: .standard, backdrop: .gotham, backdropTint: dmHex(0x1B2A44), backdropOpacity: 0.13,
                font: .default, displayFont: .serif, sidebarSelection: .filled, corner: 5, inputCorner: 6, bubbleCorner: 8
            )
        case (.gotham, true):
            return ThemeSpec(
                window: dmHex(0x05070A), chat: dmHex(0x080B11), sidebar: dmHex(0x040609), header: dmHex(0x0B0F16),
                thread: dmHex(0x070A0F), surface: dmHex(0x121924), panel: dmHex(0x0D131C),
                hover: dmHex(0xF2C230, 0.07), border: white.opacity(0.11), separator: white.opacity(0.085),
                textPrimary: dmHex(0xEAEEF5), textSecondary: dmHex(0x95A2B8), textTertiary: dmHex(0x7E8CA3),
                accent: dmHex(0xF2C230), accentText: dmHex(0xF7CF5E), onAccent: dmHex(0x14110A), mention: dmHex(0xE5484D), mentionText: dmHex(0x1C0707),
                reactionBackground: white.opacity(0.07),
                incomingBubble: dmHex(0x141C29), incomingBubbleText: dmHex(0xEAEEF5),
                outgoingBubble: dmHex(0xF2C230), outgoingBubbleText: dmHex(0x14110A),
                loginBase: dmHex(0x000000), loginMid: dmHex(0x0B0F16), loginTitle: dmHex(0xF2F4F8),
                loginSubtitle: dmHex(0x95A2B8), loginLabel: dmHex(0xB5C0D2), loginCard: white.opacity(0.06),
                loginCardBorder: white.opacity(0.12), loginError: dmHex(0xFF9A9A), loginFooter: dmHex(0x7F8CA1), loginGlow: 0.18,
                style: .standard, backdrop: .gotham, backdropTint: dmHex(0xF2C230), backdropOpacity: 0.14,
                font: .default, displayFont: .serif, sidebarSelection: .filled, corner: 5, inputCorner: 6, bubbleCorner: 8
            )

        // MARK: Matrix
        case (.matrix, false):
            return ThemeSpec(
                window: dmHex(0xF1F7F3), chat: dmHex(0xF8FCF9), sidebar: dmHex(0xE8F1EB), header: dmHex(0xF3F9F5),
                thread: dmHex(0xF2F8F4), surface: dmHex(0xFFFFFF), panel: dmHex(0xFFFFFF),
                hover: dmHex(0x0B5A2A, 0.06), border: dmHex(0x0B3D1E, 0.15), separator: dmHex(0x0B3D1E, 0.11),
                textPrimary: dmHex(0x06170D), textSecondary: dmHex(0x315A43), textTertiary: dmHex(0x486A56),
                accent: dmHex(0x0B7A36), accentText: dmHex(0x08652C), onAccent: white, mention: dmHex(0xC7243A), mentionText: white,
                reactionBackground: dmHex(0x0B5A2A, 0.065),
                incomingBubble: dmHex(0xE3EFE7), incomingBubbleText: dmHex(0x06170D),
                outgoingBubble: dmHex(0x0B7A36), outgoingBubbleText: white,
                loginBase: dmHex(0xE0F0E5), loginMid: dmHex(0xF9FCF9), loginTitle: dmHex(0x06170D),
                loginSubtitle: dmHex(0x315A43), loginLabel: dmHex(0x274A36), loginCard: white.opacity(0.86),
                loginCardBorder: dmHex(0x0B3D1E, 0.16), loginError: dmHex(0xB22032), loginFooter: dmHex(0x4A6654), loginGlow: 0.16,
                style: .standard, backdrop: .matrix, backdropTint: dmHex(0x0B8A3D), backdropOpacity: 0.13,
                font: .monospaced, displayFont: .monospaced, sidebarSelection: .filled, corner: 4, inputCorner: 5, bubbleCorner: 8
            )
        case (.matrix, true):
            return ThemeSpec(
                window: dmHex(0x000000), chat: dmHex(0x000000), sidebar: dmHex(0x020403), header: dmHex(0x040806),
                thread: dmHex(0x000000), surface: dmHex(0x0A120D), panel: dmHex(0x070D09),
                hover: dmHex(0x00FF41, 0.08), border: dmHex(0x00FF41, 0.20), separator: dmHex(0x00FF41, 0.13),
                textPrimary: dmHex(0xB9FFCB), textSecondary: dmHex(0x8CE0A2), textTertiary: dmHex(0x6DBB83),
                accent: dmHex(0x00E63C), accentText: dmHex(0x42FF71), onAccent: dmHex(0x001A08), mention: dmHex(0xFF4D67), mentionText: dmHex(0x26060A),
                reactionBackground: dmHex(0x00FF41, 0.075),
                incomingBubble: dmHex(0x07140B), incomingBubbleText: dmHex(0xB9FFCB),
                outgoingBubble: dmHex(0x00E63C), outgoingBubbleText: dmHex(0x001A08),
                loginBase: dmHex(0x000000), loginMid: dmHex(0x031008), loginTitle: dmHex(0xC8FFDA),
                loginSubtitle: dmHex(0x8CE0A2), loginLabel: dmHex(0xB4F5C3), loginCard: white.opacity(0.05),
                loginCardBorder: dmHex(0x00FF41, 0.20), loginError: dmHex(0xFF8F9F), loginFooter: dmHex(0x6DBB83), loginGlow: 0.28,
                style: .standard, backdrop: .matrix, backdropTint: dmHex(0x00FF41), backdropOpacity: 0.20,
                font: .monospaced, displayFont: .monospaced, sidebarSelection: .filled, corner: 4, inputCorner: 5, bubbleCorner: 8
            )

        // MARK: Midnight
        case (.midnight, false):
            return ThemeSpec(
                window: dmHex(0xEFF1FC), chat: dmHex(0xF8F9FE), sidebar: dmHex(0xE9ECF9), header: dmHex(0xFFFFFF),
                thread: dmHex(0xF3F5FC), surface: dmHex(0xFFFFFF), panel: dmHex(0xFFFFFF),
                hover: dmHex(0x1E2550, 0.055), border: dmHex(0x1E2550, 0.12), separator: dmHex(0x1E2550, 0.085),
                textPrimary: dmHex(0x151A30), textSecondary: dmHex(0x4E5775), textTertiary: dmHex(0x606987),
                accent: dmHex(0x4B55E8), accentText: dmHex(0x3F49D4), onAccent: white, mention: dmHex(0xD92D48), mentionText: white,
                reactionBackground: dmHex(0x1E2550, 0.055),
                incomingBubble: dmHex(0xE7EAF8), incomingBubbleText: dmHex(0x151A30),
                outgoingBubble: dmHex(0x4B55E8), outgoingBubbleText: white,
                loginBase: dmHex(0xE8EBFF), loginMid: dmHex(0xFFFFFF), loginTitle: dmHex(0x151A30),
                loginSubtitle: dmHex(0x4E5775), loginLabel: dmHex(0x3D4664), loginCard: white.opacity(0.84),
                loginCardBorder: dmHex(0x1E2550, 0.11), loginError: dmHex(0xB8243B), loginFooter: dmHex(0x56607F), loginGlow: 0.22,
                style: .standard, backdrop: .stars, backdropTint: dmHex(0x4B55E8), backdropOpacity: 0.08,
                font: .default, displayFont: .rounded, sidebarSelection: .filled, corner: 12, inputCorner: 11, bubbleCorner: 14
            )
        case (.midnight, true):
            return ThemeSpec(
                window: dmHex(0x0D0F17), chat: dmHex(0x0F1219), sidebar: dmHex(0x0A0C13), header: dmHex(0x11141D),
                thread: dmHex(0x0D1018), surface: dmHex(0x191D2A), panel: dmHex(0x181C28),
                hover: white.opacity(0.055), border: white.opacity(0.085), separator: white.opacity(0.07),
                textPrimary: dmHex(0xF2F4FA), textSecondary: dmHex(0xA7AEC2), textTertiary: dmHex(0x8C95AD),
                accent: dmHex(0x7B86FF), accentText: dmHex(0x9AA3FF), onAccent: dmHex(0x0B0E2A), mention: dmHex(0xE63E57), mentionText: dmHex(0x26070B),
                reactionBackground: white.opacity(0.065),
                incomingBubble: dmHex(0x1C2132), incomingBubbleText: dmHex(0xF2F4FA),
                outgoingBubble: dmHex(0x7B86FF), outgoingBubbleText: dmHex(0x0B0E2A),
                loginBase: dmHex(0x060812), loginMid: dmHex(0x111735), loginTitle: white,
                loginSubtitle: white.opacity(0.65), loginLabel: white.opacity(0.76), loginCard: white.opacity(0.055),
                loginCardBorder: white.opacity(0.11), loginError: dmHex(0xFF8F8F), loginFooter: white.opacity(0.44), loginGlow: 0.42,
                style: .standard, backdrop: .stars, backdropTint: dmHex(0x8E97FF), backdropOpacity: 0.12,
                font: .default, displayFont: .rounded, sidebarSelection: .filled, corner: 12, inputCorner: 11, bubbleCorner: 14
            )

        // MARK: Graphite
        case (.graphite, false):
            return ThemeSpec(
                window: dmHex(0xECEEF2), chat: dmHex(0xF7F8FA), sidebar: dmHex(0xE4E7EC), header: dmHex(0xFFFFFF),
                thread: dmHex(0xF1F3F6), surface: dmHex(0xFFFFFF), panel: dmHex(0xFFFFFF),
                hover: Color.black.opacity(0.05), border: Color.black.opacity(0.12), separator: Color.black.opacity(0.085),
                textPrimary: dmHex(0x17181C), textSecondary: dmHex(0x52555E), textTertiary: dmHex(0x626670),
                accent: dmHex(0x2F6FDE), accentText: dmHex(0x2359BD), onAccent: white, mention: dmHex(0xC92C38), mentionText: white,
                reactionBackground: Color.black.opacity(0.055),
                incomingBubble: dmHex(0xE4E7EE), incomingBubbleText: dmHex(0x17181C),
                outgoingBubble: dmHex(0x2F6FDE), outgoingBubbleText: white,
                loginBase: dmHex(0xE6E8ED), loginMid: dmHex(0xFFFFFF), loginTitle: dmHex(0x17181C),
                loginSubtitle: dmHex(0x52555E), loginLabel: dmHex(0x41444C), loginCard: white.opacity(0.86),
                loginCardBorder: Color.black.opacity(0.10), loginError: dmHex(0xB32731), loginFooter: dmHex(0x60646E), loginGlow: 0.12,
                style: .standard, backdrop: .aurora, backdropTint: dmHex(0x64748B), backdropOpacity: 0.06,
                font: .default, displayFont: .default, sidebarSelection: .filled, corner: 10, inputCorner: 10, bubbleCorner: 14
            )
        case (.graphite, true):
            return ThemeSpec(
                window: dmHex(0x18181B), chat: dmHex(0x1B1B1F), sidebar: dmHex(0x121215), header: dmHex(0x1E1E23),
                thread: dmHex(0x16161A), surface: dmHex(0x27272D), panel: dmHex(0x232329),
                hover: white.opacity(0.065), border: white.opacity(0.095), separator: white.opacity(0.075),
                textPrimary: dmHex(0xF1F2F4), textSecondary: dmHex(0xA7AAB2), textTertiary: dmHex(0x9296A0),
                accent: dmHex(0x5B93FF), accentText: dmHex(0x86AEFF), onAccent: dmHex(0x0A1630), mention: dmHex(0xE5484D), mentionText: dmHex(0x26070A),
                reactionBackground: white.opacity(0.065),
                incomingBubble: dmHex(0x2A2A31), incomingBubbleText: dmHex(0xF1F2F4),
                outgoingBubble: dmHex(0x5B93FF), outgoingBubbleText: dmHex(0x0A1630),
                loginBase: dmHex(0x0C0C0F), loginMid: dmHex(0x26262E), loginTitle: white,
                loginSubtitle: white.opacity(0.64), loginLabel: white.opacity(0.76), loginCard: white.opacity(0.06),
                loginCardBorder: white.opacity(0.11), loginError: dmHex(0xFF8F8F), loginFooter: white.opacity(0.44), loginGlow: 0.22,
                style: .standard, backdrop: .aurora, backdropTint: dmHex(0x9AA4B8), backdropOpacity: 0.08,
                font: .default, displayFont: .default, sidebarSelection: .filled, corner: 10, inputCorner: 10, bubbleCorner: 14
            )

        // MARK: AMOLED
        case (.amoled, false):
            return ThemeSpec(
                window: dmHex(0xFFFFFF), chat: dmHex(0xFFFFFF), sidebar: dmHex(0xF2F4F7), header: dmHex(0xFFFFFF),
                thread: dmHex(0xFAFBFC), surface: dmHex(0xFFFFFF), panel: dmHex(0xFFFFFF),
                hover: Color.black.opacity(0.055), border: Color.black.opacity(0.14), separator: Color.black.opacity(0.10),
                textPrimary: dmHex(0x000000), textSecondary: dmHex(0x434750), textTertiary: dmHex(0x6B707B),
                accent: dmHex(0x0B63CE), accentText: dmHex(0x0852AE), onAccent: white, mention: dmHex(0xC81E2B), mentionText: white,
                reactionBackground: Color.black.opacity(0.055),
                incomingBubble: dmHex(0xECEFF3), incomingBubbleText: dmHex(0x000000),
                outgoingBubble: dmHex(0x0B63CE), outgoingBubbleText: white,
                loginBase: dmHex(0xF5F7FA), loginMid: dmHex(0xFFFFFF), loginTitle: dmHex(0x000000),
                loginSubtitle: dmHex(0x434750), loginLabel: dmHex(0x33363D), loginCard: white.opacity(0.92),
                loginCardBorder: Color.black.opacity(0.12), loginError: dmHex(0xA91925), loginFooter: dmHex(0x5F646E), loginGlow: 0.10,
                style: .standard, backdrop: .none, backdropTint: dmHex(0x0B63CE), backdropOpacity: 0,
                font: .default, displayFont: .default, sidebarSelection: .filled, corner: 10, inputCorner: 10, bubbleCorner: 14
            )
        case (.amoled, true):
            return ThemeSpec(
                window: dmHex(0x000000), chat: dmHex(0x000000), sidebar: dmHex(0x000000), header: dmHex(0x08080A),
                thread: dmHex(0x050506), surface: dmHex(0x101013), panel: dmHex(0x0C0C0F),
                hover: white.opacity(0.085), border: white.opacity(0.13), separator: white.opacity(0.11),
                textPrimary: dmHex(0xFFFFFF), textSecondary: dmHex(0xB4B8C2), textTertiary: dmHex(0x828792),
                accent: dmHex(0x4CC2FF), accentText: dmHex(0x7AD4FF), onAccent: dmHex(0x041018), mention: dmHex(0xFF3B55), mentionText: dmHex(0x26060A),
                reactionBackground: white.opacity(0.085),
                incomingBubble: dmHex(0x1A1A1F), incomingBubbleText: dmHex(0xFFFFFF),
                outgoingBubble: dmHex(0x4CC2FF), outgoingBubbleText: dmHex(0x041018),
                loginBase: dmHex(0x000000), loginMid: dmHex(0x08080C), loginTitle: white,
                loginSubtitle: white.opacity(0.65), loginLabel: white.opacity(0.78), loginCard: white.opacity(0.07),
                loginCardBorder: white.opacity(0.14), loginError: dmHex(0xFF8F8F), loginFooter: white.opacity(0.46), loginGlow: 0.16,
                style: .standard, backdrop: .stars, backdropTint: dmHex(0x4CC2FF), backdropOpacity: 0.07,
                font: .default, displayFont: .default, sidebarSelection: .filled, corner: 10, inputCorner: 10, bubbleCorner: 14
            )

        // MARK: Daylight
        case (.daylight, false):
            return ThemeSpec(
                window: dmHex(0xDDEAF7), chat: dmHex(0xF7FAFE), sidebar: dmHex(0xE3EEF9), header: dmHex(0xFFFFFF),
                thread: dmHex(0xF1F7FE), surface: dmHex(0xFFFFFF), panel: dmHex(0xFFFFFF),
                hover: dmHex(0x0B3A66, 0.055), border: dmHex(0x0B3A66, 0.13), separator: dmHex(0x0B3A66, 0.09),
                textPrimary: dmHex(0x0D2238), textSecondary: dmHex(0x405C78), textTertiary: dmHex(0x4B6580),
                accent: dmHex(0x1F6FD8), accentText: dmHex(0x1659B8), onAccent: white, mention: dmHex(0xD92D48), mentionText: white,
                reactionBackground: dmHex(0x0B3A66, 0.055),
                incomingBubble: dmHex(0xE3EEF9), incomingBubbleText: dmHex(0x0D2238),
                outgoingBubble: dmHex(0x1F6FD8), outgoingBubbleText: white,
                loginBase: dmHex(0xDCEBFF), loginMid: dmHex(0xFFFFFF), loginTitle: dmHex(0x0D2238),
                loginSubtitle: dmHex(0x405C78), loginLabel: dmHex(0x2C4763), loginCard: white.opacity(0.84),
                loginCardBorder: dmHex(0x0B3A66, 0.12), loginError: dmHex(0xB8243B), loginFooter: dmHex(0x4E6A86), loginGlow: 0.22,
                style: .standard, backdrop: .waves, backdropTint: dmHex(0x4C9EEB), backdropOpacity: 0.09,
                font: .default, displayFont: .rounded, sidebarSelection: .filled, corner: 12, inputCorner: 11, bubbleCorner: 14
            )
        case (.daylight, true):
            return ThemeSpec(
                window: dmHex(0x0D1622), chat: dmHex(0x111D2C), sidebar: dmHex(0x0A121C), header: dmHex(0x152436),
                thread: dmHex(0x0E1826), surface: dmHex(0x1A2B40), panel: dmHex(0x162638),
                hover: white.opacity(0.06), border: dmHex(0x88BCEB, 0.18), separator: dmHex(0x88BCEB, 0.13),
                textPrimary: dmHex(0xEAF3FD), textSecondary: dmHex(0xA8BED6), textTertiary: dmHex(0x7791AD),
                accent: dmHex(0x6FB4FF), accentText: dmHex(0x93C7FF), onAccent: dmHex(0x05192E), mention: dmHex(0xFF5C72), mentionText: dmHex(0x26070B),
                reactionBackground: white.opacity(0.065),
                incomingBubble: dmHex(0x1B2E44), incomingBubbleText: dmHex(0xEAF3FD),
                outgoingBubble: dmHex(0x6FB4FF), outgoingBubbleText: dmHex(0x05192E),
                loginBase: dmHex(0x08111C), loginMid: dmHex(0x14263A), loginTitle: dmHex(0xEFF6FF),
                loginSubtitle: dmHex(0xA8BED6), loginLabel: dmHex(0xC0D2E5), loginCard: white.opacity(0.06),
                loginCardBorder: dmHex(0x88BCEB, 0.20), loginError: dmHex(0xFF9C9C), loginFooter: dmHex(0x8AA3BC), loginGlow: 0.28,
                style: .standard, backdrop: .stars, backdropTint: dmHex(0x6FB4FF), backdropOpacity: 0.11,
                font: .default, displayFont: .rounded, sidebarSelection: .filled, corner: 12, inputCorner: 11, bubbleCorner: 14
            )
        }
    }
}

// MARK: - Environment

private struct PaletteKey: EnvironmentKey {
    static let defaultValue = ThemePalette.resolve(theme: .midnight, appearance: .dark, systemScheme: .dark, accent: .theme)
}

extension EnvironmentValues {
    var palette: ThemePalette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

/// Wraps content with the stored theme, appearance mode and accent, injecting the resolved
/// palette and preferred color scheme. Use at the root of every window/scene.
struct ThemeScope<Content: View>: View {
    @AppStorage(AppearanceStorage.themeKey) private var themeRaw = AppTheme.midnight.rawValue
    @AppStorage(AppearanceStorage.appearanceKey) private var appearanceRaw = AppearanceMode.system.rawValue
    @AppStorage(AppearanceStorage.accentKey) private var accentRaw = AccentChoice.theme.rawValue
    @AppStorage(SettingsKeys.fontSize) private var fontSizeRaw = FontSizeOption.medium.rawValue
    @AppStorage(SettingsKeys.density) private var densityRaw = DensityOption.comfortable.rawValue
    @AppStorage(SettingsKeys.highContrast) private var highContrastEnabled = false
    @Environment(\.colorScheme) private var systemScheme
    @ViewBuilder var content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        AppearanceStorage.migrateIfNeeded()
        self.content = content
    }

    var body: some View {
        let fontScale = (FontSizeOption(rawValue: fontSizeRaw) ?? .medium).scale
        let density = DensityOption(rawValue: densityRaw) ?? .comfortable
        let palette = ThemePalette.resolve(
            theme: AppTheme(rawValue: themeRaw) ?? .midnight,
            appearance: AppearanceMode(rawValue: appearanceRaw) ?? .system,
            systemScheme: systemScheme,
            accent: AccentChoice(rawValue: accentRaw) ?? .theme,
            highContrast: highContrastEnabled
        )
        content()
            .environment(\.palette, palette)
            .environment(\.dmFontScale, fontScale)
            .environment(\.dmDensity, density)
            .environment(\.dmHighContrast, highContrastEnabled)
            .preferredColorScheme(palette.preferredColorScheme)
            .tint(palette.accent)
            .fontDesign(palette.fontDesign)
            .animation(.easeInOut(duration: 0.2), value: themeRaw)
            .animation(.easeInOut(duration: 0.2), value: appearanceRaw)
            .animation(.easeInOut(duration: 0.16), value: fontSizeRaw)
            .animation(.easeInOut(duration: 0.16), value: highContrastEnabled)
    }
}

enum AppearanceStorage {
    static let themeKey = "dm.theme"
    static let appearanceKey = "dm.appearance"
    static let accentKey = "dm.accent"
    static let animateKey = "dm.animateBackgrounds"
    private static let migrationKey = "dm.appearance.migrated"

    /// One-time migration from the pre-appearance-mode build where themes 2–4 were fixed to a
    /// single scheme and "System" was a theme. Preserves the user's previous look.
    static func migrateIfNeeded(defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: migrationKey) else { return }
        defaults.set(true, forKey: migrationKey)
        if defaults.object(forKey: appearanceKey) == nil {
            switch defaults.string(forKey: themeKey) {
            case "daylight":
                defaults.set(AppearanceMode.light.rawValue, forKey: appearanceKey)
            case "system":
                defaults.set(AppTheme.midnight.rawValue, forKey: themeKey)
                defaults.set(AppearanceMode.system.rawValue, forKey: appearanceKey)
            case "midnight", "graphite", "amoled":
                defaults.set(AppearanceMode.dark.rawValue, forKey: appearanceKey)
            default:
                break
            }
        }
        if defaults.object(forKey: accentKey) == nil {
            defaults.set(AccentChoice.theme.rawValue, forKey: accentKey)
        }
    }
}

// MARK: - Helpers

/// Short color helper scoped to the appearance definitions.
private func dmHex(_ hex: UInt32, _ opacity: Double = 1) -> Color {
    Color(dmHex: hex, opacity: opacity)
}

extension Color {
    init(dmHex hex: UInt32, opacity: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}
