import DarkMatterCore
import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case profile
    case notifications
    case appearance
    case messaging
    case ai
    case integrations
    case sidebar
    case privacy
    case advanced
    case accessibility
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .profile: return "Profile"
        case .notifications: return "Notifications"
        case .appearance: return "Appearance"
        case .messaging: return "Messaging"
        case .ai: return "AI"
        case .integrations: return "Integrations"
        case .sidebar: return "Sidebar & Navigation"
        case .privacy: return "Privacy & Security"
        case .advanced: return "Advanced"
        case .accessibility: return "Accessibility"
        case .about: return "About"
        }
    }

    var subtitle: String {
        switch self {
        case .profile: return "Your Mattermost profile, presence, and account details."
        case .notifications: return "Desktop alerts, sounds, keywords, and notification behavior."
        case .appearance: return "Themes, appearance mode, accent color, and background animation."
        case .messaging: return "Sending, formatting, and how conversations are displayed."
        case .ai: return "Connect AI assistants and compatible model providers securely."
        case .integrations: return "Manage external services, connections, and permissions."
        case .sidebar: return "Choose what appears in the sidebar and how channels are ordered."
        case .privacy: return "Active sessions, local data, and privacy controls."
        case .advanced: return "Connection diagnostics, cache management, and support tools."
        case .accessibility: return "Contrast, motion, text size, and layout density."
        case .about: return "Version information, updates, licenses, and diagnostics."
        }
    }

    var symbolName: String {
        switch self {
        case .profile: return "person.crop.circle"
        case .notifications: return "bell.badge"
        case .appearance: return "paintpalette"
        case .messaging: return "bubble.left.and.text.bubble.right"
        case .ai: return "sparkles"
        case .integrations: return "puzzlepiece.extension"
        case .sidebar: return "sidebar.left"
        case .privacy: return "lock.shield"
        case .advanced: return "wrench.and.screwdriver"
        case .accessibility: return "accessibility"
        case .about: return "info.circle"
        }
    }
}

struct SettingsView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette
    @State private var selectedTab: SettingsTab = .profile

    var body: some View {
        HStack(spacing: 0) {
            tabSidebar
                .frame(width: 236)
                .background(palette.sidebarBackground)

            Rectangle()
                .fill(palette.separator)
                .frame(width: 1)

            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(selectedTab.title)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(palette.textPrimary)
                    Text(selectedTab.subtitle)
                        .font(.callout)
                        .foregroundStyle(palette.textSecondary)
                }
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 14)

                Rectangle()
                    .fill(palette.separator)
                    .frame(height: 1)

                ScrollView {
                    tabContent
                        .padding(.horizontal, 24)
                        .padding(.vertical, 18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .background(palette.threadBackground)
        }
        .frame(width: 920, height: 680)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .preferredColorScheme(palette.preferredColorScheme)
        .tint(palette.accent)
    }

    private var tabSidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(SettingsTab.allCases) { tab in
                let selected = tab == selectedTab
                Button {
                    withAnimation(.easeOut(duration: 0.14)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: tab.symbolName)
                            .dmFont(size: 13, weight: .semibold)
                            .frame(width: 18)
                        Text(tab.title)
                            .dmFont(size: 12.5, weight: selected ? .semibold : .medium)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(selected ? palette.sidebarSelectionForeground : palette.textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(selected ? palette.sidebarSelectionFill : Color.clear)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(tab.title) settings")
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
            Spacer(minLength: 0)
            HStack(spacing: 7) {
                Image(systemName: "circle.hexagongrid.fill")
                    .foregroundStyle(palette.accent)
                Text("Dark Matter \(AppInfo.version)")
                    .foregroundStyle(palette.textTertiary)
                Spacer(minLength: 0)
            }
            .dmFont(size: 10.5, weight: .medium)
            .padding(.horizontal, 10)
            .padding(.bottom, 8)
        }
        .padding(.horizontal, 10)
        .padding(.top, 16)
    }

    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case .profile:
            ProfileSettingsView()
        case .notifications:
            NotificationsSettingsView()
        case .appearance:
            AppearanceSettingsView()
        case .messaging:
            MessagingSettingsView()
        case .ai:
            AISettingsView()

        case .integrations:
            IntegrationsSettingsView()

        case .sidebar:
            SidebarSettingsView()
        case .privacy:
            PrivacySettingsView()
        case .advanced:
            AdvancedSettingsView()
        case .accessibility:
            AccessibilitySettingsView()
        case .about:
            AboutSettingsView()
        }
    }
}

// MARK: - Appearance tab

private struct AppearanceSettingsView: View {
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @AppStorage(AppearanceStorage.themeKey) private var themeRaw = AppTheme.midnight.rawValue
    @AppStorage(AppearanceStorage.appearanceKey) private var appearanceRaw = AppearanceMode.system.rawValue
    @AppStorage(AppearanceStorage.accentKey) private var accentRaw = AccentChoice.theme.rawValue
    @AppStorage(AppearanceStorage.animateKey) private var animateBackgrounds = true
    @AppStorage(SettingsKeys.reduceMotion) private var reduceMotionOverride = false

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .midnight }
    private var appearance: AppearanceMode { AppearanceMode(rawValue: appearanceRaw) ?? .system }
    private var accent: AccentChoice { AccentChoice(rawValue: accentRaw) ?? .theme }
    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsCard(title: "Appearance", subtitle: "Choose a global Light, Dark, or System appearance. System follows macOS automatically.") {
                AppearanceSelector(selection: $appearanceRaw)
                    .padding(.vertical, 2)

                Toggle(isOn: $animateBackgrounds) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Animate backgrounds")
                        Text(systemReduceMotion
                             ? "Paused while macOS Reduce Motion is enabled."
                             : "Subtle, GPU-rendered theme motion behind messages. Turn off for a still backdrop.")
                            .font(.caption)
                            .foregroundStyle(palette.textSecondary)
                    }
                }
                .toggleStyle(.switch)
                .disabled(systemReduceMotion)
                .padding(.top, 4)
            }

            SettingsCard(title: "Signature themes", subtitle: nil) {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(AppTheme.allCases.filter(\.isSignature)) { option in
                        ThemePreviewCard(
                            option: option,
                            appearance: appearance,
                            accent: accent,
                            selected: option == theme,
                            systemScheme: systemScheme
                        ) {
                            withAnimation(.easeOut(duration: 0.16)) { themeRaw = option.rawValue }
                        }
                    }
                }
            }

            SettingsCard(title: "Classic themes", subtitle: nil) {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(AppTheme.allCases.filter { !$0.isSignature }) { option in
                        ThemePreviewCard(
                            option: option,
                            appearance: appearance,
                            accent: accent,
                            selected: option == theme,
                            systemScheme: systemScheme
                        ) {
                            withAnimation(.easeOut(duration: 0.16)) { themeRaw = option.rawValue }
                        }
                    }
                }
            }

            SettingsCard(title: "Accent", subtitle: "Use the theme's curated accent or override it with one of six colors.") {
                HStack(spacing: 10) {
                    Spacer(minLength: 0)
                    ForEach(AccentChoice.allCases) { option in
                        AccentSwatch(
                            option: option,
                            isSelected: option == accent,
                            isDark: palette.isDark,
                            themeAccent: palette.accent,
                            themeOnAccent: palette.onAccent
                        ) {
                            withAnimation(.easeOut(duration: 0.16)) { accentRaw = option.rawValue }
                        }
                    }
                }
            }

            Text("Theme, appearance, accent, and animation preferences are stored on this Mac. If macOS Reduce Motion is enabled, background animation stays off.")
                .font(.caption)
                .foregroundStyle(palette.textSecondary)
        }
    }
}

private struct AppearanceSelector: View {
    @Binding var selection: String
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 6) {
            ForEach(AppearanceMode.allCases) { mode in
                let selected = selection == mode.rawValue
                Button {
                    withAnimation(.easeOut(duration: 0.16)) { selection = mode.rawValue }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mode.symbolName)
                            .dmFont(size: 12, weight: .semibold)
                        Text(mode.title)
                            .dmFont(size: 12.5, weight: .semibold)
                    }
                    .foregroundStyle(selected ? palette.onAccent : palette.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(selected ? palette.accent : palette.surface.opacity(palette.isDark ? 0.55 : 0.75))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(selected ? Color.clear : palette.border, lineWidth: 1)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(mode.title) appearance")
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(palette.hoverFill))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
    }
}

private struct ThemePreviewCard: View {
    let option: AppTheme
    let appearance: AppearanceMode
    let accent: AccentChoice
    let selected: Bool
    let systemScheme: ColorScheme
    let action: () -> Void
    @Environment(\.palette) private var palette
    @State private var hovering = false

    var body: some View {
        let preview = ThemePalette.resolve(
            theme: option,
            appearance: appearance,
            systemScheme: systemScheme,
            accent: accent
        )
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                miniature(preview)
                    .frame(height: 62)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(selected ? preview.accent : preview.border, lineWidth: selected ? 2 : 1)
                    )

                HStack(spacing: 5) {
                    Image(systemName: option.symbolName)
                        .dmFont(size: 10.5, weight: .semibold)
                        .foregroundStyle(preview.accent)
                        .frame(width: 14)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(option.title)
                            .dmFont(size: 12, weight: .semibold)
                            .foregroundStyle(palette.textPrimary)
                            .lineLimit(1)
                        Text(option.subtitle)
                            .dmFont(size: 9.5)
                            .foregroundStyle(palette.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .dmFont(size: 13)
                            .foregroundStyle(preview.accent)
                    }
                }
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(hovering ? palette.hoverFill : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(selected ? preview.accent.opacity(0.55) : Color.clear, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.14), value: hovering)
        .accessibilityLabel("\(option.title) theme, \(option.subtitle), \(appearance.title) appearance\(selected ? ", selected" : "")")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    @ViewBuilder
    private func miniature(_ preview: ThemePalette) -> some View {
        ZStack(alignment: .topLeading) {
            preview.chatBackground
            ThemePreviewBackdrop(kind: preview.backdropKind, tint: preview.backdropTint, opacity: preview.backdropOpacity, isDark: preview.isDark)

            HStack(spacing: 0) {
                Rectangle()
                    .fill(preview.sidebarBackground)
                    .frame(width: 30)
                    .overlay(alignment: .top) {
                        Circle().fill(preview.accent).frame(width: 9, height: 9).padding(.top, 8)
                    }
                    .overlay(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(preview.textTertiary.opacity(0.45))
                            .frame(width: 16, height: 3)
                            .padding(.bottom, 8)
                    }

                VStack(alignment: .leading, spacing: 5) {
                    RoundedRectangle(cornerRadius: 2.5).fill(preview.accent).frame(width: 30, height: 6)
                    if preview.messageStyle == .bubbles {
                        HStack {
                            RoundedRectangle(cornerRadius: 5, style: .continuous).fill(preview.incomingBubble).frame(width: 34, height: 10)
                            Spacer(minLength: 2)
                        }
                        HStack {
                            Spacer(minLength: 2)
                            RoundedRectangle(cornerRadius: 5, style: .continuous).fill(preview.outgoingBubble).frame(width: 32, height: 10)
                        }
                    } else {
                        RoundedRectangle(cornerRadius: 2.5).fill(preview.border).frame(width: 44, height: 4)
                        RoundedRectangle(cornerRadius: 2.5).fill(preview.border).frame(width: 36, height: 4)
                    }
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: 4).fill(preview.surface).frame(height: 11)
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(preview.border, lineWidth: 1))
                }
                .padding(7)
            }
        }
    }
}

private struct AccentSwatch: View {
    let option: AccentChoice
    let isSelected: Bool
    let isDark: Bool
    let themeAccent: Color
    let themeOnAccent: Color
    let action: () -> Void

    private var swatchColor: Color {
        option.color(isDark: isDark) ?? themeAccent
    }

    private var checkColor: Color {
        option == .theme ? themeOnAccent : option.onAccent(isDark: isDark)
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                if option == .theme {
                    Circle()
                        .fill(AngularGradient(
                            colors: [themeAccent, themeAccent.opacity(0.55), themeAccent, themeAccent.opacity(0.8), themeAccent],
                            center: .center
                        ))
                        .frame(width: 20, height: 20)
                } else {
                    Circle().fill(swatchColor).frame(width: 20, height: 20)
                }
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(checkColor)
                }
            }
            .frame(width: 26, height: 26)
            .overlay(
                Circle()
                    .strokeBorder(swatchColor.opacity(isSelected ? 0.9 : 0), lineWidth: 1.5)
                    .padding(1)
            )
        }
        .buttonStyle(.plain)
        .help(option.title)
        .accessibilityLabel("\(option.title) accent\(isSelected ? ", selected" : "")")
    }
}
