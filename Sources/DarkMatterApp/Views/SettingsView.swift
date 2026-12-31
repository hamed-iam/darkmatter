import DarkMatterCore
import SwiftUI

struct SettingsView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(AppearanceStorage.themeKey) private var themeRaw = AppTheme.midnight.rawValue
    @AppStorage(AppearanceStorage.appearanceKey) private var appearanceRaw = AppearanceMode.system.rawValue
    @AppStorage(AppearanceStorage.accentKey) private var accentRaw = AccentChoice.theme.rawValue
    @AppStorage(AppearanceStorage.animateKey) private var animateBackgrounds = true

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .midnight }
    private var appearance: AppearanceMode { AppearanceMode(rawValue: appearanceRaw) ?? .system }
    private var accent: AccentChoice { AccentChoice(rawValue: accentRaw) ?? .theme }

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                AppearanceSelector(selection: $appearanceRaw)
                    .padding(.vertical, 2)

                Toggle(isOn: $animateBackgrounds) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Animate backgrounds")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(palette.textPrimary)
                        Text(reduceMotion
                             ? "Paused because Reduce Motion is enabled in macOS."
                             : "Subtle theme-matched motion behind chat. Pauses when Dark Matter is inactive.")
                            .font(.caption)
                            .foregroundStyle(palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(.switch)
                .tint(palette.accent)
                .padding(.vertical, 2)

                themeGroupTitle("Signature themes")
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(AppTheme.allCases.filter(\.isSignature)) { option in
                        ThemePreviewCard(
                            option: option,
                            appearance: appearance,
                            accent: accent,
                            selected: option == theme,
                            systemScheme: systemScheme
                        ) {
                            withAnimation(.easeOut(duration: 0.16)) {
                                themeRaw = option.rawValue
                            }
                        }
                    }
                }

                themeGroupTitle("Classic themes")
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(AppTheme.allCases.filter { !$0.isSignature }) { option in
                        ThemePreviewCard(
                            option: option,
                            appearance: appearance,
                            accent: accent,
                            selected: option == theme,
                            systemScheme: systemScheme
                        ) {
                            withAnimation(.easeOut(duration: 0.16)) {
                                themeRaw = option.rawValue
                            }
                        }
                    }
                }

                HStack(spacing: 8) {
                    Text("Accent")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(palette.textPrimary)
                    Spacer()
                    ForEach(AccentChoice.allCases) { option in
                        AccentSwatch(
                            option: option,
                            isSelected: option == accent,
                            isDark: palette.isDark,
                            themeAccent: palette.accent,
                            themeOnAccent: palette.onAccent
                        ) {
                            withAnimation(.easeOut(duration: 0.16)) {
                                accentRaw = option.rawValue
                            }
                        }
                    }
                }
                .padding(.vertical, 2)

            } header: {
                Text("Appearance")
            } footer: {
                Text("Pick a theme, then choose Light, Dark, or System appearance. System follows your macOS light or dark setting automatically and reacts when it changes. Animations are off automatically when Reduce Motion is enabled.")
                    .font(.caption)
                    .foregroundStyle(palette.textSecondary)
            }

            Section("Notifications") {
                Picker("Notify me about", selection: $store.notificationMode) {
                    ForEach(NotificationMode.allCases, id: \.self) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                Text("Notifications are suppressed for the channel you are actively viewing, muted channels, and while your status is Do Not Disturb.")
                    .font(.caption)
                    .foregroundStyle(palette.textSecondary)
            }

            Section("Account") {
                LabeledContent("Name", value: store.currentUser?.bestName ?? "—")
                LabeledContent("Username", value: store.currentUser.map { "@\($0.username)" } ?? "—")
                LabeledContent("Server", value: store.serverURL?.absoluteString ?? "—")
                LabeledContent("Status", value: store.myStatus.label)
                LabeledContent("Server version", value: store.serverVersion ?? "Unknown")
                LabeledContent("Connection", value: connectionLabel)
            }

            Section {
                HStack {
                    Button("Refresh Now") {
                        Task { await store.refreshAll(initial: false) }
                    }
                    Button("Mark All as Read") {
                        Task { await store.markAllRead() }
                    }
                    Spacer()
                    Button("Sign Out", role: .destructive) {
                        dismiss()
                        Task { await store.signOut() }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(palette.threadBackground)
        .frame(width: 600, height: 760)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
        .preferredColorScheme(palette.preferredColorScheme)
        .tint(palette.accent)
    }

    private func themeGroupTitle(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 10.5, weight: .bold))
            .tracking(0.7)
            .foregroundStyle(palette.textTertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
    }

    private var connectionLabel: String {
        switch store.connectionState {
        case .connected: return "Connected"
        case .connecting: return "Connecting…"
        case .reconnecting(let attempt): return "Reconnecting (attempt \(attempt))"
        case .disconnected: return "Offline"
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
                    withAnimation(.easeOut(duration: 0.16)) {
                        selection = mode.rawValue
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mode.symbolName)
                            .font(.system(size: 12, weight: .semibold))
                        Text(mode.title)
                            .font(.system(size: 12.5, weight: .semibold))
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
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(palette.hoverFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        )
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
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(preview.accent)
                        .frame(width: 14)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(option.title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.textPrimary)
                            .lineLimit(1)
                        Text(option.subtitle)
                            .font(.system(size: 9.5))
                            .foregroundStyle(palette.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(preview.accent)
                    }
                }
            }
            .padding(6)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(hovering ? palette.hoverFill : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(selected ? preview.accent.opacity(0.55) : Color.clear, lineWidth: 1)
            )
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
            ThemePreviewBackdrop(
                kind: preview.backdropKind,
                tint: preview.backdropTint,
                opacity: preview.backdropOpacity,
                isDark: preview.isDark
            )

            HStack(spacing: 0) {
                Rectangle()
                    .fill(preview.sidebarBackground)
                    .frame(width: 30)
                    .overlay(alignment: .top) {
                        Circle()
                            .fill(preview.accent)
                            .frame(width: 9, height: 9)
                            .padding(.top, 8)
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
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(preview.incomingBubble)
                                .frame(width: 34, height: 10)
                            Spacer(minLength: 2)
                        }
                        HStack {
                            Spacer(minLength: 2)
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(preview.outgoingBubble)
                                .frame(width: 32, height: 10)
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
                        .fill(
                            AngularGradient(
                                colors: [themeAccent, themeAccent.opacity(0.55), themeAccent, themeAccent.opacity(0.8), themeAccent],
                                center: .center
                            )
                        )
                        .frame(width: 20, height: 20)
                } else {
                    Circle()
                        .fill(swatchColor)
                        .frame(width: 20, height: 20)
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
