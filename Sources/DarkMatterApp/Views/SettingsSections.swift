import AppKit
import DarkMatterCore
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

// MARK: - Shared building blocks

struct SettingsCard<Content: View>: View {
    @Environment(\.palette) private var palette
    let title: String
    let subtitle: String?
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .dmFont(size: 14, weight: .semibold)
                    .foregroundStyle(palette.textPrimary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .dmFont(size: 11)
                        .foregroundStyle(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(15)
        .background(
            RoundedRectangle(cornerRadius: palette.cornerRadius, style: .continuous)
                .fill(palette.panelBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: palette.cornerRadius, style: .continuous)
                .strokeBorder(palette.border, lineWidth: 1)
        )
    }
}

struct SettingsNotice: View {
    @Environment(\.palette) private var palette
    let text: String
    var symbol: String = "info.circle.fill"
    var tint: Color?

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol)
                .dmFont(size: 12, weight: .semibold)
                .foregroundStyle(tint ?? palette.accent)
                .padding(.top, 1)
            Text(text)
                .dmFont(size: 11.5)
                .foregroundStyle(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill((tint ?? palette.accent).opacity(palette.isDark ? 0.12 : 0.08))
        )
    }
}

struct SettingsBadge: View {
    @Environment(\.palette) private var palette
    let text: String
    var tint: Color?

    var body: some View {
        Text(text)
            .dmFont(size: 9.5, weight: .semibold)
            .foregroundStyle(tint ?? palette.accentText)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule().fill((tint ?? palette.accent).opacity(palette.isDark ? 0.18 : 0.12))
            )
    }
}

struct SettingsToggleRow: View {
    @Environment(\.palette) private var palette
    let title: String
    let detail: String?
    @Binding var isOn: Bool
    var disabled: Bool = false

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .dmFont(size: 12.5, weight: .medium)
                    .foregroundStyle(palette.textPrimary)
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .dmFont(size: 11)
                        .foregroundStyle(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .tint(palette.accent)
        .disabled(disabled)
        .opacity(disabled ? 0.65 : 1)
    }
}

struct SettingsInfoRow: View {
    @Environment(\.palette) private var palette
    let label: String
    let value: String
    var mono: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .dmFont(size: 12)
                .foregroundStyle(palette.textSecondary)
            Spacer(minLength: 12)
            Text(value)
                .dmFont(size: 12, weight: .medium, design: mono ? .monospaced : .default)
                .foregroundStyle(palette.textPrimary)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }
}

struct SettingsField: View {
    @Environment(\.palette) private var palette
    let label: String
    let placeholder: String
    @Binding var text: String
    var disabled: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .dmFont(size: 11.5, weight: .medium)
                .foregroundStyle(palette.textSecondary)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .dmFont(size: 12.5)
                .foregroundStyle(palette.textPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(palette.border, lineWidth: 1)
                )
                .disabled(disabled)
                .opacity(disabled ? 0.6 : 1)
        }
    }
}

private func errorText(_ error: Error) -> String {
    if let mm = error as? MattermostError {
        return mm.errorDescription ?? error.localizedDescription
    }
    return error.localizedDescription
}

// MARK: - Profile

struct ProfileSettingsView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.palette) private var palette

    @State private var nickname = ""
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var position = ""
    @State private var username = ""
    @State private var email = ""
    @State private var loadedUserID: String?
    @State private var avatarImage: NSImage?
    @State private var showImporter = false
    @State private var isSaving = false
    @State private var avatarBusy = false
    @State private var savedMessage: String?
    @State private var errorMessage: String?

    private func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var changedFields: [String: String] {
        guard let user = store.currentUser else { return [:] }
        var fields: [String: String] = [:]
        let candidates: [(String, String, String?)] = [
            ("nickname", trimmed(nickname), user.nickname),
            ("first_name", trimmed(firstName), user.firstName),
            ("last_name", trimmed(lastName), user.lastName),
            ("position", trimmed(position), user.position),
            ("username", trimmed(username), user.username),
            ("email", trimmed(email), user.email)
        ]
        for (key, newValue, oldValue) in candidates {
            let old = trimmed(oldValue ?? "")
            if newValue != old {
                if (key == "username" || key == "email"), newValue.isEmpty { continue }
                fields[key] = newValue
            }
        }
        return fields
    }

    private var hasChanges: Bool { !changedFields.isEmpty }

    private var isSSOAccounts: Bool {
        guard let auth = store.currentUser?.authService else { return false }
        return !auth.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsCard(
                title: "Profile",
                subtitle: "Your name, photo, and availability are controlled by your Mattermost server and sync to other clients."
            ) {
                HStack(spacing: 16) {
                    ZStack {
                        if let avatarImage {
                            Image(nsImage: avatarImage)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 72, height: 72)
                                .clipShape(Circle())
                        } else {
                            AvatarView(
                                name: store.currentUser?.bestName ?? "?",
                                seed: store.currentUserID ?? "me",
                                status: store.myStatus,
                                size: 72
                            )
                        }
                    }
                    .frame(width: 72, height: 72)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(store.currentUser?.bestName ?? "Account")
                            .dmFont(size: 15, weight: .semibold)
                            .foregroundStyle(palette.textPrimary)
                        Text(store.currentUser.map { "@\($0.username)" } ?? "—")
                            .dmFont(size: 12)
                            .foregroundStyle(palette.textSecondary)
                        HStack(spacing: 8) {
                            Button(avatarBusy ? "Uploading…" : "Upload Photo") {
                                showImporter = true
                            }
                            .controlSize(.small)
                            .disabled(avatarBusy || store.currentUser == nil)
                            Button("Reset") {
                                Task { await resetAvatar() }
                            }
                            .controlSize(.small)
                            .disabled(avatarBusy || store.currentUser == nil)
                        }
                    }
                    Spacer(minLength: 0)
                }

                Divider().overlay(palette.separator)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], alignment: .leading, spacing: 12) {
                    SettingsField(label: "Display name (nickname)", placeholder: "How teammates see you", text: $nickname)
                    SettingsField(label: "Position / title", placeholder: "e.g. Product Designer", text: $position)
                    SettingsField(label: "First name", placeholder: "First name", text: $firstName)
                    SettingsField(label: "Last name", placeholder: "Last name", text: $lastName)
                    SettingsField(
                        label: "Username",
                        placeholder: "username",
                        text: $username,
                        disabled: isSSOAccounts
                    )
                    SettingsField(
                        label: "Email",
                        placeholder: "you@example.com",
                        text: $email,
                        disabled: isSSOAccounts
                    )
                }

                if isSSOAccounts {
                    SettingsNotice(text: "Username and email are managed by your single sign-on provider.")
                }

                HStack(spacing: 10) {
                    Button(isSaving ? "Saving…" : "Save Profile") {
                        Task { await saveProfile() }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.accent)
                    .foregroundStyle(palette.onAccent)
                    .controlSize(.small)
                    .disabled(!hasChanges || isSaving)

                    if let savedMessage {
                        Label(savedMessage, systemImage: "checkmark.circle.fill")
                            .dmFont(size: 11.5)
                            .foregroundStyle(palette.online)
                    }
                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .dmFont(size: 11.5)
                            .foregroundStyle(palette.dnd)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
            }

            SettingsCard(
                title: "Availability",
                subtitle: "Set how teammates see your presence. This updates your status on the Mattermost server."
            ) {
                HStack(spacing: 6) {
                    ForEach(PresenceStatus.allCases, id: \.self) { status in
                        let selected = store.myStatus == status
                        Button {
                            Task { await store.setStatus(status) }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: status.symbolName)
                                    .dmFont(size: 11, weight: .semibold)
                                Text(status.label)
                                    .dmFont(size: 12, weight: .semibold)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.78)
                            }
                            .foregroundStyle(selected ? palette.onAccent : palette.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 7)
                            .frame(maxWidth: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(selected ? palette.accent : palette.surface)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(selected ? Color.clear : palette.border, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            SettingsCard(
                title: "Account",
                subtitle: "Read-only information reported by your server."
            ) {
                SettingsInfoRow(label: "Server", value: store.serverURL?.absoluteString ?? "—")
                SettingsInfoRow(label: "Server version", value: store.serverVersion ?? "Unknown")
                SettingsInfoRow(label: "Email verified", value: store.currentUser?.emailVerified == true ? "Yes" : "No")
                SettingsInfoRow(label: "Authentication", value: isSSOAccounts ? (store.currentUser?.authService ?? "SSO") : "Mattermost account")
                SettingsInfoRow(label: "Roles", value: (store.currentUser?.roles.isEmpty == false ? store.currentUser?.roles ?? "—" : "—"))
            }
        }
        .task(id: store.currentUser?.id) {
            populateFromStore()
            if let id = store.currentUserID, let data = await store.avatarData(for: id), let image = NSImage(data: data) {
                avatarImage = image
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.png, .jpeg, .heic, .image]) { result in
            switch result {
            case .success(let url):
                Task { await importAvatar(from: url) }
            case .failure(let error):
                errorMessage = error.localizedDescription
            }
        }
    }

    private func populateFromStore() {
        guard let user = store.currentUser else { return }
        loadedUserID = user.id
        nickname = user.nickname ?? ""
        firstName = user.firstName ?? ""
        lastName = user.lastName ?? ""
        position = user.position ?? ""
        username = user.username
        email = user.email ?? ""
    }

    private func saveProfile() async {
        guard !isSaving else { return }
        isSaving = true
        savedMessage = nil
        errorMessage = nil
        defer { isSaving = false }
        do {
            let fields = changedFields
            guard !fields.isEmpty else { return }
            _ = try await store.updateProfile(fields: fields)
            populateFromStore()
            savedMessage = "Profile saved"
        } catch {
            errorMessage = errorText(error)
        }
    }

    private func importAvatar(from url: URL) async {
        avatarBusy = true
        errorMessage = nil
        savedMessage = nil
        defer { avatarBusy = false }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            guard data.count <= 5 * 1024 * 1024 else {
                errorMessage = "Choose an image smaller than 5 MB."
                return
            }
            let ext = url.pathExtension.lowercased()
            let mime: String
            switch ext {
            case "png": mime = "image/png"
            case "heic", "heif": mime = "image/heic"
            default: mime = "image/jpeg"
            }
            try await store.uploadAvatar(data, filename: url.lastPathComponent, mimeType: mime)
            if let image = NSImage(data: data) {
                avatarImage = image
            }
            savedMessage = "Photo updated"
        } catch {
            errorMessage = errorText(error)
        }
    }

    private func resetAvatar() async {
        avatarBusy = true
        errorMessage = nil
        savedMessage = nil
        defer { avatarBusy = false }
        do {
            try await store.resetAvatar()
            avatarImage = nil
            savedMessage = "Photo reset"
        } catch {
            errorMessage = errorText(error)
        }
    }
}

// MARK: - Notifications

struct NotificationsSettingsView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.palette) private var palette

    @State private var newKeyword = ""
    @State private var permissionStatus: UNAuthorizationStatus?
    @State private var permissionBusy = false

    var body: some View {
        @Bindable var store = store
        VStack(alignment: .leading, spacing: 14) {
            SettingsCard(
                title: "Desktop notifications",
                subtitle: "These preferences apply to Dark Matter on this Mac. They don’t change channel notification settings stored on the Mattermost server."
            ) {
                SettingsToggleRow(
                    title: "Deliver desktop notifications",
                    detail: "Show alerts for new messages that matter to you.",
                    isOn: $store.notificationDesktopEnabled
                )
                SettingsToggleRow(
                    title: "Play notification sound",
                    detail: "Play the system notification sound with desktop alerts.",
                    isOn: $store.notificationSoundEnabled
                )
                SettingsToggleRow(
                    title: "Show message previews",
                    detail: "Include message text in notification banners. Turn off to show a generic body.",
                    isOn: $store.notificationShowPreview
                )

                Divider().overlay(palette.separator)

                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("When should Dark Matter notify you?")
                            .dmFont(size: 12.5, weight: .medium)
                            .foregroundStyle(palette.textPrimary)
                        Text("Notifications are suppressed for the open channel while Dark Matter is active, muted channels, and Do Not Disturb (except direct mentions).")
                            .dmFont(size: 11)
                            .foregroundStyle(palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    Picker("Notify me about", selection: $store.notificationMode) {
                        ForEach(NotificationMode.allCases, id: \.self) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 210)
                }
            }

            SettingsCard(
                title: "Notification keywords",
                subtitle: "Notify me when a channel message contains one of these words. Matching is case-insensitive and happens on this device."
            ) {
                HStack(spacing: 8) {
                    TextField("Add a keyword, e.g. release", text: $newKeyword)
                        .textFieldStyle(.plain)
                        .dmFont(size: 12.5)
                        .foregroundStyle(palette.textPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                        .onSubmit { addKeyword() }
                    Button("Add") { addKeyword() }
                        .controlSize(.small)
                        .disabled(newKeyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if store.notificationKeywords.isEmpty {
                    Text("No keywords yet.")
                        .dmFont(size: 11.5)
                        .foregroundStyle(palette.textTertiary)
                } else {
                    FlowLayout(spacing: 6) {
                        ForEach(store.notificationKeywords, id: \.self) { keyword in
                            HStack(spacing: 5) {
                                Text(keyword)
                                    .dmFont(size: 11.5, weight: .medium)
                                    .foregroundStyle(palette.textPrimary)
                                Button {
                                    store.notificationKeywords.removeAll { $0.lowercased() == keyword.lowercased() }
                                } label: {
                                    Image(systemName: "xmark")
                                        .dmFont(size: 8.5, weight: .bold)
                                        .foregroundStyle(palette.textSecondary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Remove keyword \(keyword)")
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(palette.surface))
                            .overlay(Capsule().strokeBorder(palette.border, lineWidth: 1))
                        }
                    }
                }
            }

            SettingsCard(
                title: "System permission",
                subtitle: "macOS controls whether Dark Matter may show notifications."
            ) {
                if !MacNotificationService.shared.isAvailable {
                    SettingsNotice(text: "System notifications are available when Dark Matter is launched as the packaged app bundle.")
                } else {
                    HStack(spacing: 10) {
                        Image(systemName: permissionSymbol)
                            .foregroundStyle(permissionColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(permissionTitle)
                                .dmFont(size: 12.5, weight: .medium)
                                .foregroundStyle(palette.textPrimary)
                            Text("Managed in System Settings → Notifications → Dark Matter.")
                                .dmFont(size: 11)
                                .foregroundStyle(palette.textSecondary)
                        }
                        Spacer(minLength: 8)
                        if permissionStatus == .notDetermined {
                            Button(permissionBusy ? "Requesting…" : "Allow Notifications") {
                                Task { await requestPermission() }
                            }
                            .controlSize(.small)
                            .disabled(permissionBusy)
                        } else if permissionStatus == .denied {
                            Button("Open System Settings") {
                                openNotificationSettings()
                            }
                            .controlSize(.small)
                        }
                    }
                }
            }
        }
        .task {
            if MacNotificationService.shared.isAvailable {
                permissionStatus = await MacNotificationService.shared.permissionStatus()
            }
        }
    }

    private var permissionTitle: String {
        switch permissionStatus {
        case .authorized: return "Notifications allowed"
        case .provisional: return "Quiet notifications allowed"
        case .denied: return "Notifications blocked"
        case .notDetermined: return "Permission not requested yet"
        default: return "Checking permission…"
        }
    }

    private var permissionSymbol: String {
        switch permissionStatus {
        case .authorized, .provisional: return "checkmark.circle.fill"
        case .denied: return "xmark.octagon.fill"
        default: return "bell.badge.fill"
        }
    }

    private var permissionColor: Color {
        switch permissionStatus {
        case .authorized, .provisional: return palette.online
        case .denied: return palette.dnd
        default: return palette.away
        }
    }

    private func addKeyword() {
        let value = newKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        if !store.notificationKeywords.contains(where: { $0.lowercased() == value.lowercased() }) {
            store.notificationKeywords.append(value)
        }
        newKeyword = ""
    }

    private func requestPermission() async {
        permissionBusy = true
        defer { permissionBusy = false }
        _ = await MacNotificationService.shared.requestPermission()
        permissionStatus = await MacNotificationService.shared.permissionStatus()
    }

    private func openNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - Messaging

struct MessagingSettingsView: View {
    @Environment(\.palette) private var palette
    @AppStorage(SettingsKeys.enterToSend) private var enterToSend = true
    @AppStorage(SettingsKeys.renderMarkdown) private var renderMarkdown = true
    @AppStorage(SettingsKeys.expandEmoji) private var expandEmoji = true
    @AppStorage(SettingsKeys.groupMessages) private var groupMessages = true
    @AppStorage(SettingsKeys.dateSeparators) private var dateSeparators = true
    @AppStorage(SettingsKeys.typingIndicators) private var typingIndicators = true
    @AppStorage(SettingsKeys.searchPreviews) private var searchPreviews = true
    @AppStorage(SettingsKeys.linkPreviews) private var linkPreviews = true
    @AppStorage(SettingsKeys.use24Hour) private var use24Hour = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsCard(
                title: "Composing",
                subtitle: "Client-side preferences applied on this Mac immediately."
            ) {
                SettingsToggleRow(
                    title: "Press Return to send",
                    detail: "When off, Return adds a new line and ⌘↩ sends the message.",
                    isOn: $enterToSend
                )
                SettingsToggleRow(
                    title: "Show typing indicators",
                    detail: "Display when other people are typing in the current channel.",
                    isOn: $typingIndicators
                )
            }

            SettingsCard(
                title: "Message display",
                subtitle: "Choose how messages are rendered in timelines and threads."
            ) {
                SettingsToggleRow(
                    title: "Render Markdown",
                    detail: "Format bold, italics, code, quotes, and lists.",
                    isOn: $renderMarkdown
                )
                SettingsToggleRow(
                    title: "Expand emoji shortcodes",
                    detail: "Turn :tada: into 🎉 as you read.",
                    isOn: $expandEmoji
                )
                SettingsToggleRow(
                    title: "Group consecutive messages",
                    detail: "Collapse repeated author headers for messages from the same person.",
                    isOn: $groupMessages
                )
                SettingsToggleRow(
                    title: "Show date separators",
                    detail: "Insert Today, Yesterday, and date markers between days.",
                    isOn: $dateSeparators
                )
            }

            SettingsCard(
                title: "Previews & time",
                subtitle: "Control previews in search and link cards, and how timestamps are shown."
            ) {
                SettingsToggleRow(
                    title: "Show search result previews",
                    detail: "Display a snippet of each matching message in search results.",
                    isOn: $searchPreviews
                )
                SettingsToggleRow(
                    title: "Show link previews",
                    detail: "Display a compact preview card for the first link in a message.",
                    isOn: $linkPreviews
                )
                SettingsToggleRow(
                    title: "Use 24-hour time",
                    detail: "Show timestamps like 18:42 instead of 6:42 PM.",
                    isOn: $use24Hour
                )
            }
        }
    }
}

// MARK: - Sidebar & Navigation

struct SidebarSettingsView: View {
    @Environment(\.palette) private var palette
    @AppStorage(SettingsKeys.showFavorites) private var showFavorites = true
    @AppStorage(SettingsKeys.showChannels) private var showChannels = true
    @AppStorage(SettingsKeys.showDirectMessages) private var showDirectMessages = true
    @AppStorage(SettingsKeys.showChannelIcons) private var showChannelIcons = true
    @AppStorage(SettingsKeys.showUnreadIndicators) private var showUnreadIndicators = true
    @AppStorage(SettingsKeys.channelSort) private var channelSortRaw = ChannelSortOption.alphabetical.rawValue

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsCard(
                title: "Sidebar sections",
                subtitle: "Choose which groups appear in the channel sidebar. Changes apply immediately."
            ) {
                SettingsToggleRow(title: "Favorites", detail: "Show channels you starred.", isOn: $showFavorites)
                SettingsToggleRow(title: "Channels", detail: "Show public and private team channels.", isOn: $showChannels)
                SettingsToggleRow(title: "Direct Messages", detail: "Show direct and group conversations.", isOn: $showDirectMessages)
            }

            SettingsCard(
                title: "Channel rows",
                subtitle: "Tune how much information each sidebar row shows."
            ) {
                SettingsToggleRow(title: "Show channel icons", detail: "Show avatars for DMs and symbols for channels.", isOn: $showChannelIcons)
                SettingsToggleRow(title: "Show unread indicators", detail: "Show unread dots and mention badges.", isOn: $showUnreadIndicators)
            }

            SettingsCard(
                title: "Sorting",
                subtitle: "Order channels and conversations within each sidebar section."
            ) {
                Picker("Channel sorting", selection: $channelSortRaw) {
                    ForEach(ChannelSortOption.allCases, id: \.self) { option in
                        Text(option.title).tag(option.rawValue)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
    }
}

// MARK: - Privacy & Security

struct PrivacySettingsView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.palette) private var palette

    @AppStorage(SettingsKeys.sendTyping) private var sendTyping = true
    @State private var sessions: [UserSession] = []
    @State private var isLoadingSessions = false
    @State private var sessionError: String?
    @State private var revokingID: String?
    @State private var showRevokeAll = false
    @State private var showSignOut = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsCard(
                title: "Privacy",
                subtitle: "Local controls that affect what Dark Matter shares and displays."
            ) {
                SettingsToggleRow(
                    title: "Send typing indicators",
                    detail: "Let teammates see when you are typing. This is shared with the Mattermost server.",
                    isOn: $sendTyping
                )
                SettingsNotice(
                    text: "Your session token is stored only on this Mac in Application Support with owner-only file permissions. Message previews in notifications can be hidden in Notifications settings.",
                    symbol: "lock.shield.fill"
                )
            }

            SettingsCard(
                title: "Active sessions",
                subtitle: "Sessions are managed by your Mattermost server. Revoke a session to sign that device out."
            ) {
                if isLoadingSessions {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Loading sessions…").dmFont(size: 12).foregroundStyle(palette.textSecondary)
                    }
                } else if let sessionError {
                    SettingsNotice(text: sessionError, symbol: "exclamationmark.triangle.fill", tint: palette.dnd)
                } else if sessions.isEmpty {
                    Text("No active sessions were reported by the server.")
                        .dmFont(size: 12)
                        .foregroundStyle(palette.textSecondary)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(sessions) { session in
                            HStack(alignment: .center, spacing: 10) {
                                Image(systemName: sessionSymbol(session))
                                    .dmFont(size: 12, weight: .semibold)
                                    .foregroundStyle(palette.accent)
                                    .frame(width: 26, height: 26)
                                    .background(Circle().fill(palette.accentSoft))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(session.deviceDescription)
                                        .dmFont(size: 12.5, weight: .medium)
                                        .foregroundStyle(palette.textPrimary)
                                        .lineLimit(2)
                                    Text("Last active \(DMTime.relative(session.lastActivityAt)) · Created \(DMTime.day(session.createAt))")
                                        .dmFont(size: 10.5)
                                        .foregroundStyle(palette.textSecondary)
                                }
                                Spacer(minLength: 8)
                                Button(revokingID == session.id ? "Revoking…" : "Revoke") {
                                    Task { await revoke(session) }
                                }
                                .controlSize(.small)
                                .disabled(revokingID != nil)
                            }
                            .padding(9)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                        }
                    }
                }

                HStack(spacing: 8) {
                    Button("Refresh Sessions") {
                        Task { await loadSessions() }
                    }
                    .controlSize(.small)
                    .disabled(isLoadingSessions)

                    Button("Revoke All Sessions", role: .destructive) {
                        showRevokeAll = true
                    }
                    .controlSize(.small)
                    .disabled(isLoadingSessions || sessions.isEmpty)
                    Spacer(minLength: 0)
                }
            }

            SettingsCard(
                title: "Account security",
                subtitle: "Account settings such as password, MFA, and email verification are controlled by your Mattermost server."
            ) {
                SettingsInfoRow(label: "Email verified", value: store.currentUser?.emailVerified == true ? "Yes" : "No")
                SettingsInfoRow(label: "Authentication", value: (store.currentUser?.authService.isEmpty == false ? store.currentUser?.authService ?? "SSO" : "Mattermost account"))
                SettingsInfoRow(label: "Connection", value: store.serverURL?.scheme?.uppercased() == "HTTPS" ? "Encrypted (HTTPS)" : "Unencrypted (HTTP)")
                Divider().overlay(palette.separator)
                Button("Sign Out of This Mac", role: .destructive) {
                    showSignOut = true
                }
                .controlSize(.small)
            }
        }
        .task { await loadSessions() }
        .confirmationDialog("Revoke all sessions?", isPresented: $showRevokeAll, titleVisibility: .visible) {
            Button("Revoke All & Sign Out", role: .destructive) {
                Task { await revokeAll() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This signs out every device using your account, including Dark Matter.")
        }
        .confirmationDialog("Sign out of Dark Matter?", isPresented: $showSignOut, titleVisibility: .visible) {
            Button("Sign Out", role: .destructive) {
                Task { await store.signOut() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your cached workspace will be removed from this Mac. The session on the server remains active unless you revoke it above.")
        }
    }

    private func sessionSymbol(_ session: UserSession) -> String {
        let desc = session.deviceDescription.lowercased()
        if desc.contains("ios") || desc.contains("iphone") || desc.contains("android") {
            return "iphone"
        }
        if desc.contains("linux") || desc.contains("windows") || desc.contains("mac") {
            return "desktopcomputer"
        }
        return "rectangle.connected.to.line.below"
    }

    private func loadSessions() async {
        isLoadingSessions = true
        sessionError = nil
        defer { isLoadingSessions = false }
        do {
            sessions = try await store.loadSessions()
        } catch {
            sessionError = errorText(error)
            sessions = []
        }
    }

    private func revoke(_ session: UserSession) async {
        revokingID = session.id
        sessionError = nil
        defer { revokingID = nil }
        do {
            try await store.revokeSession(session.id)
            sessions.removeAll { $0.id == session.id }
            if session.id == session.id {
                // The current session may have been revoked; refresh list from server.
                await loadSessions()
            }
        } catch {
            sessionError = errorText(error)
        }
    }

    private func revokeAll() async {
        do {
            try await store.revokeAllSessions()
            await store.signOut()
        } catch {
            sessionError = errorText(error)
        }
    }
}

// MARK: - Advanced

struct AdvancedSettingsView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.palette) private var palette
    @State private var cacheBytes: Int64 = 0
    @State private var cacheFiles = 0
    @State private var clearing = false
    @State private var statusNote: String?

    private var cacheDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DarkMatter", isDirectory: true)
            .appendingPathComponent("cache", isDirectory: true)
    }

    private var diagnosticsText: String {
        var lines: [String] = []
        lines.append("Dark Matter \(AppInfo.version) (build \(AppInfo.build))")
        lines.append("Platform: \(AppInfo.platformName)")
        lines.append("macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)")
        lines.append("Server: \(store.serverURL?.absoluteString ?? "—")")
        lines.append("Server version: \(store.serverVersion ?? "Unknown")")
        lines.append("Connection: \(connectionLabel)")
        if let error = store.lastServerError { lines.append("Last error: \(error)") }
        lines.append("Local cache: \(ByteCountFormatter.string(fromByteCount: cacheBytes, countStyle: .file)) (\(cacheFiles) files)")
        return lines.joined(separator: "\n")
    }

    private var connectionLabel: String {
        switch store.connectionState {
        case .connected: return "Connected"
        case .connecting: return "Connecting…"
        case .reconnecting(let attempt): return "Reconnecting (attempt \(attempt))"
        case .disconnected: return "Offline"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsCard(
                title: "Cache & storage",
                subtitle: "Dark Matter caches your last workspace locally so it can open instantly and work offline-ish."
            ) {
                SettingsInfoRow(label: "Cache size", value: ByteCountFormatter.string(fromByteCount: cacheBytes, countStyle: .file))
                SettingsInfoRow(label: "Cached files", value: "\(cacheFiles)")
                SettingsInfoRow(label: "Location", value: cacheDirectory.path, mono: true)
                HStack(spacing: 8) {
                    Button(clearing ? "Clearing…" : "Clear Cache") {
                        Task { await clearCache() }
                    }
                    .controlSize(.small)
                    .disabled(clearing)
                    Button("Open Cache Folder") {
                        ensureCacheDirectory()
                        NSWorkspace.shared.open(cacheDirectory)
                    }
                    .controlSize(.small)
                    Spacer(minLength: 0)
                }
                if let statusNote {
                    Label(statusNote, systemImage: "checkmark.circle.fill")
                        .dmFont(size: 11.5)
                        .foregroundStyle(palette.online)
                }
            }

            SettingsCard(
                title: "Connection & network",
                subtitle: "Current connection details reported by the client."
            ) {
                SettingsInfoRow(label: "Server URL", value: store.serverURL?.absoluteString ?? "—")
                SettingsInfoRow(label: "Connection state", value: connectionLabel)
                SettingsInfoRow(label: "Server version", value: store.serverVersion ?? "Unknown")
                if let error = store.lastServerError {
                    SettingsInfoRow(label: "Last error", value: error)
                }
                Button("Refresh Connection") {
                    Task { await store.refreshAll(initial: false) }
                }
                .controlSize(.small)
            }

            SettingsCard(
                title: "Diagnostics",
                subtitle: "Useful information to include when reporting a problem."
            ) {
                Text(diagnosticsText)
                    .dmFont(size: 11, design: .monospaced)
                    .foregroundStyle(palette.textSecondary)
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                Button("Copy Diagnostics") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(diagnosticsText, forType: .string)
                }
                .controlSize(.small)
            }
        }
        .task { refreshCacheStats() }
    }

    private func ensureCacheDirectory() {
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
    }

    private func refreshCacheStats() {
        ensureCacheDirectory()
        var bytes: Int64 = 0
        var files = 0
        if let enumerator = FileManager.default.enumerator(at: cacheDirectory, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) {
            for case let url as URL in enumerator {
                let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                if values?.isRegularFile == true {
                    bytes += Int64(values?.fileSize ?? 0)
                    files += 1
                }
            }
        }
        cacheBytes = bytes
        cacheFiles = files
    }

    private func clearCache() async {
        clearing = true
        statusNote = nil
        defer { clearing = false }
        await store.clearAllCachedData()
        statusNote = "Local cache cleared"
        refreshCacheStats()
    }
}

// MARK: - Accessibility

struct AccessibilitySettingsView: View {
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    @AppStorage(SettingsKeys.fontSize) private var fontSizeRaw = FontSizeOption.medium.rawValue
    @AppStorage(SettingsKeys.density) private var densityRaw = DensityOption.comfortable.rawValue
    @AppStorage(SettingsKeys.highContrast) private var highContrast = false
    @AppStorage(SettingsKeys.reduceMotion) private var reduceMotion = false
    @AppStorage(SettingsKeys.keyboardHints) private var keyboardHints = true

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsCard(
                title: "Display",
                subtitle: "Make text and the interface easier to read. Changes apply immediately across Dark Matter."
            ) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Text size")
                        .dmFont(size: 12.5, weight: .medium)
                        .foregroundStyle(palette.textPrimary)
                    Picker("Text size", selection: $fontSizeRaw) {
                        ForEach(FontSizeOption.allCases, id: \.self) { option in
                            Text(option.title).tag(option.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Density")
                        .dmFont(size: 12.5, weight: .medium)
                        .foregroundStyle(palette.textPrimary)
                    Picker("Density", selection: $densityRaw) {
                        ForEach(DensityOption.allCases, id: \.self) { option in
                            Text(option.title).tag(option.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                SettingsToggleRow(
                    title: "Increase contrast",
                    detail: "Strengthen borders, separators, and hover states for clearer boundaries.",
                    isOn: $highContrast
                )
            }

            SettingsCard(
                title: "Motion",
                subtitle: "Background animations can be turned off independently of your selected theme."
            ) {
                SettingsToggleRow(
                    title: "Reduce motion",
                    detail: "Pause animated theme backgrounds and keep static artwork instead.",
                    isOn: $reduceMotion,
                    disabled: systemReduceMotion
                )
                if systemReduceMotion {
                    SettingsNotice(text: "Your Mac’s Reduce Motion setting is on, so animations are already paused.", symbol: "accessibility")
                }
            }

            SettingsCard(
                title: "Keyboard & navigation",
                subtitle: "Shortcuts work throughout Dark Matter, including Quick Switcher (⌘K)."
            ) {
                SettingsToggleRow(
                    title: "Show keyboard shortcut hints",
                    detail: "Display shortcut key badges on buttons and navigation controls where space allows.",
                    isOn: $keyboardHints
                )
            }
        }
    }
}

// MARK: - About

struct AboutSettingsView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.palette) private var palette
    @EnvironmentObject private var updates: UpdateManager

    @State private var showLicense = false
    @State private var copiedDiagnostics = false

    private let releasesURL = URL(string: "https://github.com/hamed-iam/darkmatter/releases/latest")!
    private let licenseURL = URL(string: "https://github.com/hamed-iam/darkmatter/blob/main/LICENSE")!

    private var licenseText: String {
        """
        MIT License

        Copyright © 2026 Dark Matter contributors

        Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

        The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
        """
    }

    private var diagnostics: String {
        var lines = [
            "Dark Matter \(AppInfo.version) (build \(AppInfo.build))",
            "Platform: \(AppInfo.platformName)",
            "macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)",
            "Server: \(store.serverURL?.absoluteString ?? "—")",
            "Server version: \(store.serverVersion ?? "Unknown")",
            "Connection: \(connectionLabel)"
        ]
        if let error = store.lastServerError { lines.append("Last error: \(error)") }
        return lines.joined(separator: "\n")
    }

    private var connectionLabel: String {
        switch store.connectionState {
        case .connected: return "Connected"
        case .connecting: return "Connecting…"
        case .reconnecting(let attempt): return "Reconnecting (attempt \(attempt))"
        case .disconnected: return "Offline"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsCard(
                title: "Dark Matter",
                subtitle: "A fast, beautiful, native Mattermost desktop client for macOS."
            ) {
                HStack(spacing: 14) {
                    Image(systemName: "circle.hexagongrid.fill")
                        .dmFont(size: 34, weight: .medium)
                        .foregroundStyle(palette.accent)
                        .frame(width: 64, height: 64)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(palette.accentSoft))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Dark Matter")
                            .dmFont(size: 20, weight: .bold, design: palette.displayFontDesign)
                            .foregroundStyle(palette.textPrimary)
                        Text("Version \(AppInfo.version) · Build \(AppInfo.build)")
                            .dmFont(size: 12)
                            .foregroundStyle(palette.textSecondary)
                        Text("MIT licensed · Native SwiftUI")
                            .dmFont(size: 11)
                            .foregroundStyle(palette.textTertiary)
                    }
                    Spacer(minLength: 0)
                }
            }

            SettingsCard(
                title: "Updates",
                subtitle: "Dark Matter is distributed through GitHub Releases."
            ) {
                HStack(spacing: 8) {
                    Button(updates.isBusy ? "Checking…" : "Check for Updates") {
                        Task { await updates.checkForUpdates(manual: true) }
                    }
                    .controlSize(.small)
                    .disabled(updates.isBusy)
                    if updates.lastChangelog != nil {
                        Button("What's New") {
                            updates.showChangelog()
                        }
                        .controlSize(.small)
                    }
                    SettingsBadge(text: "Current: v\(AppInfo.version)")
                    if updates.isHomebrewManaged {
                        SettingsBadge(text: "Homebrew")
                    }
                    Spacer(minLength: 0)
                }
                if let release = updates.availableRelease {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text("Version \(release.version) is available")
                                .dmFont(size: 12.5, weight: .medium)
                                .foregroundStyle(palette.textPrimary)
                            SettingsBadge(text: release.version)
                        }
                        Text(release.summary)
                            .dmFont(size: 11.5)
                            .foregroundStyle(palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            switch updates.phase {
                            case .downloading:
                                ProgressView(value: updates.downloadProgress)
                                    .frame(maxWidth: 180)
                                Text("\(Int(updates.downloadProgress * 100))%")
                                    .dmFont(size: 11)
                                    .foregroundStyle(palette.textSecondary)
                            case .verifying, .installing:
                                ProgressView().controlSize(.small)
                                Text(updates.statusText)
                                    .dmFont(size: 11.5)
                                    .foregroundStyle(palette.textSecondary)
                            case .failed(let message):
                                Text(message)
                                    .dmFont(size: 11.5)
                                    .foregroundStyle(palette.mention)
                                    .fixedSize(horizontal: false, vertical: true)
                                Button("Retry") { updates.retry() }
                                    .controlSize(.small)
                            default:
                                if updates.isHomebrewManaged {
                                    HStack(spacing: 6) {
                                        Text(updates.homebrewUpgradeCommand)
                                            .dmFont(size: 11, weight: .medium, design: .monospaced)
                                            .foregroundStyle(palette.textPrimary)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(palette.surface))
                                            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                                            .textSelection(.enabled)
                                        Button(updates.copiedHomebrewCommand ? "Copied" : "Copy Command") { updates.copyHomebrewUpgradeCommand() }
                                            .controlSize(.small)
                                    }
                                    Button("Skip") { updates.skipCurrentVersion() }
                                        .controlSize(.mini)
                                } else {
                                    Button("Download & Install") { updates.downloadButtonTapped() }
                                            .controlSize(.small)
                                            .disabled(!updates.canDownload)
                                    Button("Skip") { updates.skipCurrentVersion() }
                                            .controlSize(.mini)
                                }
                            }
                        }
                    }
                    .padding(.top, 2)
                } else if case .checking = updates.phase {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("Checking for updates…")
                            .dmFont(size: 11.5)
                            .foregroundStyle(palette.textSecondary)
                    }
                } else if case .failed(let message) = updates.phase {
                    SettingsNotice(text: message)
                } else if case .upToDate = updates.phase {
                    SettingsNotice(text: "You're running the latest version of Dark Matter.")
                }
                if updates.isHomebrewManaged {
                    SettingsNotice(text: "This copy is managed by Homebrew. Run brew upgrade --cask dark-matter in Terminal, then restart Dark Matter. The What's New changelog opens automatically.")
                } else {
                    SettingsNotice(text: "Dark Matter checks GitHub Releases periodically. Updates download and install in-app; after restart, the What's New changelog opens automatically.")
                }
            }

            SettingsCard(
                title: "Diagnostics",
                subtitle: "Information about this build and your current connection."
            ) {
                SettingsInfoRow(label: "App version", value: "\(AppInfo.version) (\(AppInfo.build))")
                SettingsInfoRow(label: "Platform", value: AppInfo.platformName)
                SettingsInfoRow(label: "macOS", value: ProcessInfo.processInfo.operatingSystemVersionString)
                SettingsInfoRow(label: "Server", value: store.serverURL?.absoluteString ?? "—")
                SettingsInfoRow(label: "Server version", value: store.serverVersion ?? "Unknown")
                SettingsInfoRow(label: "Connection", value: connectionLabel)
                if let error = store.lastServerError {
                    SettingsInfoRow(label: "Last error", value: error)
                }
                Button(copiedDiagnostics ? "Copied!" : "Copy Diagnostics") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(diagnostics, forType: .string)
                    copiedDiagnostics = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        copiedDiagnostics = false
                    }
                }
                .controlSize(.small)
            }

            SettingsCard(
                title: "Licenses & acknowledgements",
                subtitle: "Dark Matter is open source under the MIT License."
            ) {
                HStack(spacing: 8) {
                    Button("View License") { showLicense = true }
                        .controlSize(.small)
                    Button("Open on GitHub") { NSWorkspace.shared.open(licenseURL) }
                        .controlSize(.small)
                    Spacer(minLength: 0)
                }
                SettingsNotice(text: "Built with SwiftUI, AppKit, and QuartzCore. No third-party packages are bundled. Theme artwork is original vector artwork drawn in code; Mattermost is a trademark of Mattermost, Inc.")
            }
        }
        .sheet(isPresented: $showLicense) {
            VStack(alignment: .leading, spacing: 12) {
                Text("MIT License")
                    .dmFont(size: 16, weight: .bold)
                    .foregroundStyle(palette.textPrimary)
                ScrollView {
                    Text(licenseText)
                        .dmFont(size: 11.5, design: .monospaced)
                        .foregroundStyle(palette.textSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack {
                    Spacer()
                    Button("Done") { showLicense = false }
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(20)
            .frame(width: 520, height: 420)
            .background(palette.threadBackground)
            .preferredColorScheme(palette.preferredColorScheme)
        }
    }
}
