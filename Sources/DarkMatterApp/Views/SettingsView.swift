import DarkMatterCore
import SwiftUI

struct SettingsView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var systemScheme
    @AppStorage(AppearanceStorage.themeKey) private var themeRaw = AppTheme.midnight.rawValue
    @AppStorage(AppearanceStorage.accentKey) private var accentRaw = AccentChoice.indigo.rawValue

    private var theme: AppTheme { AppTheme(rawValue: themeRaw) ?? .midnight }
    private var accent: AccentChoice { AccentChoice(rawValue: accentRaw) ?? .indigo }

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(AppTheme.allCases) { option in
                        ThemePreviewCard(
                            option: option,
                            accent: accent,
                            selected: option == theme,
                            systemScheme: systemScheme
                        ) {
                            themeRaw = option.rawValue
                        }
                    }
                }
                .padding(.vertical, 4)

                HStack(spacing: 8) {
                    Text("Accent")
                        .font(.callout.weight(.medium))
                    Spacer()
                    ForEach(AccentChoice.allCases) { option in
                        AccentSwatch(option: option, isSelected: option == accent, isDark: palette.isDark) {
                            accentRaw = option.rawValue
                        }
                    }
                }
                .padding(.vertical, 2)
            } header: {
                Text("Appearance")
            } footer: {
                Text("Pick a theme and accent colour. “System” follows your macOS light or dark appearance automatically.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Notifications") {
                Picker("Notify me about", selection: $store.notificationMode) {
                    ForEach(NotificationMode.allCases, id: \.self) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                Text("Notifications are suppressed for the channel you are actively viewing, muted channels, and while your status is Do Not Disturb.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
        .frame(width: 580, height: 690)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
        .preferredColorScheme(palette.preferredColorScheme)
        .tint(palette.accent)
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

private struct ThemePreviewCard: View {
    let option: AppTheme
    let accent: AccentChoice
    let selected: Bool
    let systemScheme: ColorScheme
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let preview = ThemePalette.resolve(theme: option, systemScheme: systemScheme, accent: accent)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(preview.chatBackground)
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
                        VStack(alignment: .leading, spacing: 5) {
                            RoundedRectangle(cornerRadius: 2.5).fill(preview.accent).frame(width: 30, height: 6)
                            RoundedRectangle(cornerRadius: 2.5).fill(preview.border).frame(width: 44, height: 4)
                            RoundedRectangle(cornerRadius: 2.5).fill(preview.border).frame(width: 36, height: 4)
                            Spacer(minLength: 0)
                            RoundedRectangle(cornerRadius: 4).fill(preview.surface).frame(height: 12)
                                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(preview.border, lineWidth: 1))
                        }
                        .padding(7)
                    }
                }
                .frame(height: 62)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(selected ? preview.accent : preview.border, lineWidth: selected ? 2 : 1)
                )

                HStack(spacing: 5) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(option.title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.primary)
                        Text(option.subtitle)
                            .font(.system(size: 9.5))
                            .foregroundStyle(.secondary)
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
                    .fill(hovering ? Color.primary.opacity(0.055) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel("\(option.title) theme, \(option.subtitle)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct AccentSwatch: View {
    let option: AccentChoice
    let isSelected: Bool
    let isDark: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(option.color(isDark: isDark))
                    .frame(width: 20, height: 20)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(option.onAccent(isDark: isDark))
                }
            }
            .frame(width: 26, height: 26)
            .overlay(
                Circle()
                    .strokeBorder(option.color(isDark: isDark).opacity(isSelected ? 0.9 : 0), lineWidth: 1.5)
                    .padding(1)
            )
        }
        .buttonStyle(.plain)
        .help(option.title)
        .accessibilityLabel("\(option.title) accent\(isSelected ? ", selected" : "")")
    }
}
