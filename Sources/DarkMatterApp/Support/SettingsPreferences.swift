import SwiftUI

/// UserDefaults keys for client-side settings. Server-backed profile and notification
/// preferences live on the Mattermost account and are marked separately in Settings.
enum SettingsKeys {
    static let fontSize = "dm.fontSize"
    static let density = "dm.density"
    static let highContrast = "dm.accessibility.highContrast"
    static let reduceMotion = "dm.accessibility.reduceMotion"
    static let keyboardHints = "dm.accessibility.keyboardHints"

    static let enterToSend = "dm.messaging.enterToSend"
    static let renderMarkdown = "dm.messaging.renderMarkdown"
    static let expandEmoji = "dm.messaging.expandEmoji"
    static let groupMessages = "dm.messaging.groupMessages"
    static let dateSeparators = "dm.messaging.dateSeparators"
    static let typingIndicators = "dm.messaging.typingIndicators"
    static let searchPreviews = "dm.messaging.searchPreviews"
    static let linkPreviews = "dm.messaging.linkPreviews"
    static let use24Hour = "dm.messaging.use24Hour"

    static let showFavorites = "dm.sidebar.showFavorites"
    static let showChannels = "dm.sidebar.showChannels"
    static let showDirectMessages = "dm.sidebar.showDirects"
    static let showChannelIcons = "dm.sidebar.showIcons"
    static let showUnreadIndicators = "dm.sidebar.showUnread"
    static let channelSort = "dm.sidebar.sort"

    static let sendTyping = "dm.privacy.sendTyping"
}

enum FontSizeOption: String, CaseIterable, Identifiable {
    case small
    case medium
    case large
    case extraLarge

    var id: String { rawValue }

    var title: String {
        switch self {
        case .small: return "Small"
        case .medium: return "Medium"
        case .large: return "Large"
        case .extraLarge: return "Extra Large"
        }
    }

    var scale: CGFloat {
        switch self {
        case .small: return 0.9
        case .medium: return 1
        case .large: return 1.12
        case .extraLarge: return 1.24
        }
    }
}

enum DensityOption: String, CaseIterable, Identifiable {
    case comfortable
    case compact

    var id: String { rawValue }

    var title: String {
        switch self {
        case .comfortable: return "Comfortable"
        case .compact: return "Compact"
        }
    }

    var sidebarRowPadding: CGFloat { self == .compact ? 4.5 : 6.5 }
    var messageRowPadding: CGFloat { self == .compact ? 1.5 : 3.5 }
}

enum ChannelSortOption: String, CaseIterable, Identifiable {
    case alphabetical
    case unreadFirst
    case recentActivity

    var id: String { rawValue }

    var title: String {
        switch self {
        case .alphabetical: return "Alphabetical"
        case .unreadFirst: return "Unread first"
        case .recentActivity: return "Recent activity"
        }
    }
}

// MARK: - Environment values

private struct DMFontScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

private struct DMDensityKey: EnvironmentKey {
    static let defaultValue: DensityOption = .comfortable
}

private struct DMHighContrastKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

extension EnvironmentValues {
    var dmFontScale: CGFloat {
        get { self[DMFontScaleKey.self] }
        set { self[DMFontScaleKey.self] = newValue }
    }

    var dmDensity: DensityOption {
        get { self[DMDensityKey.self] }
        set { self[DMDensityKey.self] = newValue }
    }

    var dmHighContrast: Bool {
        get { self[DMHighContrastKey.self] }
        set { self[DMHighContrastKey.self] = newValue }
    }
}

// MARK: - Scaled font modifier

private struct DMFontModifier: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight?
    let design: Font.Design?
    @Environment(\.dmFontScale) private var scale

    func body(content: Content) -> some View {
        content.font(.system(size: size * scale, weight: weight ?? .regular, design: design ?? .default))
    }
}

extension View {
    /// Applies the app's preferred text size. Replaces fixed-size `.font(.system(size:))`
    /// calls where the user's font-size setting should take effect.
    func dmFont(size: CGFloat, weight: Font.Weight? = nil, design: Font.Design? = nil) -> some View {
        modifier(DMFontModifier(size: size, weight: weight, design: design))
    }
}
