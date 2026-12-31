import AppKit
import DarkMatterCore
import SwiftUI

// MARK: - AI Settings

struct AISettingsView: View {
    @EnvironmentObject private var store: AISettingsStore
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsCard(
                title: "AI overview",
                subtitle: "Connect providers, choose a default model, and decide where AI can help."
            ) {
                HStack(alignment: .top, spacing: 12) {
                    ConnectionIcon(symbol: "sparkles", tint: palette.accent)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.hasAnyReadyProvider ? "\(store.readyProviders.count) provider\(store.readyProviders.count == 1 ? "" : "s") connected" : "No providers connected")
                            .dmFont(size: 13, weight: .semibold)
                            .foregroundStyle(palette.textPrimary)
                        Text(store.hasAnyReadyProvider
                             ? "AI writing help, bots, and message actions are available across the app."
                             : "Add an API key or enable a local provider to unlock AI features. Dark Matter stays fully usable without AI.")
                            .dmFont(size: 11.5)
                            .foregroundStyle(palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    StatusPill(
                        text: store.hasAnyReadyProvider ? "Ready" : "Optional",
                        tone: store.hasAnyReadyProvider ? palette.online : palette.textSecondary
                    )
                }

                Divider().overlay(palette.separator)

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Default provider")
                            .dmFont(size: 12, weight: .medium)
                            .foregroundStyle(palette.textPrimary)
                        Text("Used unless a bot or action chooses a specific provider.")
                            .dmFont(size: 11)
                            .foregroundStyle(palette.textSecondary)
                    }
                    Spacer(minLength: 8)
                    Picker("Default provider", selection: $store.defaultProviderID) {
                        ForEach(AIProviderCatalog.all) { provider in
                            Text(provider.name).tag(provider.id)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 220)
                }

                SettingsToggleRow(
                    title: "Allow context sharing",
                    detail: "Let connected providers receive selected message context when you use an AI action or bot. Nothing is sent until you invoke AI.",
                    isOn: $store.allowContextSharing
                )
            }

            SettingsCard(
                title: "AI providers",
                subtitle: "Bring your own key, local server, or router. Credentials are stored in the macOS Keychain."
            ) {
                VStack(spacing: 12) {
                    ForEach(AIProviderCatalog.all) { provider in
                        AIProviderCard(provider: provider)
                    }
                }
            }

            AIAssistantActionsCard()
            AIBotManagementCard()

            SettingsCard(title: "How AI runs", subtitle: "Client-side and optional") {
                SettingsNotice(text: "AI requests go directly from this Mac to the provider you configure. Dark Matter never sends provider credentials to your Mattermost server, and all AI features are optional.")
            }
        }
    }
}

private struct AIProviderCard: View {
    @EnvironmentObject private var store: AISettingsStore
    @Environment(\.palette) private var palette
    let provider: AIProviderDefinition

    @State private var credential = ""
    @State private var credentialMessage: String?
    @State private var testResult: ConnectionTestResult?
    @State private var isTesting = false
    @State private var showKey = false

    private var config: AIProviderConfig { store.config(for: provider) }
    private var isReady: Bool { store.isProviderReady(provider) }
    private var hasKey: Bool { store.hasCredential(for: provider) }
    private var showCredentialField: Bool { provider.authStyle != .none || provider.requiresCredential }

    private var baseURLBinding: Binding<String> {
        Binding(
            get: { config.baseURL },
            set: { newValue in
                var updated = config
                updated.baseURL = newValue
                store.update(updated)
            }
        )
    }

    private var modelBinding: Binding<String> {
        Binding(
            get: { config.model },
            set: { newValue in
                var updated = config
                updated.model = newValue
                store.update(updated)
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 11) {
                ConnectionIcon(symbol: provider.symbolName, tint: isReady ? palette.online : palette.accent)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        Text(provider.name)
                            .dmFont(size: 13.5, weight: .semibold)
                            .foregroundStyle(palette.textPrimary)
                        StatusPill(text: statusText, tone: statusTone)
                        if store.defaultProviderID == provider.id {
                            SettingsBadge(text: "Default", tint: palette.accent)
                        }
                    }
                    Text(provider.tagline)
                        .dmFont(size: 11.5)
                        .foregroundStyle(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Toggle("Enable \(provider.name)", isOn: Binding(
                    get: { config.enabled },
                    set: { newValue in
                        var updated = config
                        updated.enabled = newValue
                        store.update(updated)
                        if newValue && provider.requiresCredential && !hasKey {
                            credentialMessage = "Add a \(provider.credentialLabel) to finish connecting."
                        }
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(palette.accent)
            }

            CapabilityGrid(capabilities: provider.capabilities)

            Divider().overlay(palette.separator)

            VStack(alignment: .leading, spacing: 9) {
                ConnectionField(label: "Base URL", placeholder: provider.defaultBaseURL, text: baseURLBinding)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text("Model")
                            .dmFont(size: 11.5, weight: .medium)
                            .foregroundStyle(palette.textSecondary)
                        Spacer()
                        Text("\(provider.apiKind == .openAI ? "OpenAI-compatible" : provider.apiKind == .anthropic ? "Messages API" : "Ollama API") · GET \(provider.testPath)")
                            .dmFont(size: 10)
                            .foregroundStyle(palette.textTertiary)
                            .lineLimit(1)
                    }
                    HStack(spacing: 6) {
                        TextField(provider.defaultModel.isEmpty ? "Model name" : provider.defaultModel, text: modelBinding)
                            .textFieldStyle(.plain)
                            .foregroundStyle(palette.textPrimary)
                            .dmFont(size: 12)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.border, lineWidth: 1))

                        if !provider.suggestedModels.isEmpty {
                            Menu {
                                ForEach(provider.suggestedModels, id: \.self) { model in
                                    Button(model) {
                                        var updated = config
                                        updated.model = model
                                        store.update(updated)
                                    }
                                }
                            } label: {
                                Image(systemName: "chevron.up.chevron.down")
                                    .dmFont(size: 11, weight: .semibold)
                                    .foregroundStyle(palette.textSecondary)
                                    .frame(width: 28, height: 28)
                                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()
                            .help("Choose a suggested model")
                        }
                    }
                    if !provider.suggestedModels.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 5) {
                                ForEach(provider.suggestedModels, id: \.self) { model in
                                    let selected = (config.model.isEmpty ? provider.defaultModel : config.model) == model
                                    Button(model) {
                                        var updated = config
                                        updated.model = model
                                        store.update(updated)
                                    }
                                    .buttonStyle(.plain)
                                    .dmFont(size: 10, weight: .medium, design: .monospaced)
                                    .foregroundStyle(selected ? palette.accentText : palette.textSecondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(selected ? palette.accentSoft : palette.hoverFill))
                                    .overlay(Capsule().strokeBorder(selected ? palette.accent.opacity(0.45) : palette.border, lineWidth: 1))
                                }
                            }
                        }
                    }
                }
            }

            if showCredentialField {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(provider.credentialLabel)
                            .dmFont(size: 11.5, weight: .medium)
                            .foregroundStyle(palette.textSecondary)
                        Spacer()
                        Text(hasKey ? "Stored in Keychain" : (provider.requiresCredential ? "Not set" : "Not required"))
                            .dmFont(size: 10.5, weight: .medium)
                            .foregroundStyle(hasKey ? palette.online : palette.textTertiary)
                    }
                    HStack(spacing: 6) {
                        Group {
                            if showKey {
                                TextField("Enter \(provider.credentialLabel)", text: $credential)
                            } else {
                                SecureField("Enter \(provider.credentialLabel)", text: $credential)
                            }
                        }
                        .textFieldStyle(.plain)
                        .foregroundStyle(palette.textPrimary)
                        .dmFont(size: 12, design: .monospaced)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.border, lineWidth: 1))

                        Button(showKey ? "Hide" : "Show") { showKey.toggle() }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                    HStack(spacing: 8) {
                        Button(hasKey ? "Update Key" : "Save & Connect") { saveCredential() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .tint(palette.accent)
                            .foregroundStyle(palette.onAccent)
                            .disabled(credential.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        if hasKey {
                            Button("Remove Key", role: .destructive) {
                                do {
                                    try store.clearCredential(for: provider)
                                    credential = ""
                                    credentialMessage = "Key removed from Keychain."
                                    testResult = nil
                                    var updated = config
                                    if provider.requiresCredential {
                                        updated.enabled = false
                                    }
                                    store.update(updated)
                                } catch {
                                    credentialMessage = error.localizedDescription
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }

                        if let credentialMessage {
                            Text(credentialMessage)
                                .dmFont(size: 10.5)
                                .foregroundStyle(credentialMessage.lowercased().contains("error") ? palette.mention : palette.textSecondary)
                                .lineLimit(2)
                        }
                    }
                }
            }

            Divider().overlay(palette.separator)

            HStack(alignment: .center, spacing: 8) {
                Button {
                    Task {
                        isTesting = true
                        testResult = await store.testConnection(for: provider)
                        isTesting = false
                    }
                } label: {
                    HStack(spacing: 5) {
                        if isTesting {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "bolt.horizontal.circle")
                        }
                        Text("Test Connection")
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(isTesting || (provider.requiresCredential && !hasKey))

                if let testResult {
                    HStack(spacing: 4) {
                        Image(systemName: testResult.success ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        Text(testResult.message).lineLimit(2)
                    }
                    .dmFont(size: 10.5)
                    .foregroundStyle(testResult.success ? palette.online : palette.mention)
                }

                Spacer(minLength: 8)

                if let docsURL = provider.docsURL {
                    Link(destination: docsURL) {
                        Label("Docs", systemImage: "arrow.up.right.square")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if config.enabled || hasKey {
                    Button("Disconnect", role: .destructive) {
                        store.disconnect(provider)
                        credential = ""
                        testResult = nil
                        credentialMessage = "Provider disconnected."
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.surface.opacity(palette.isDark ? 0.48 : 0.62))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isReady ? palette.accent.opacity(0.38) : palette.border, lineWidth: 1)
        )
    }

    private var statusText: String {
        if isReady { return "Connected" }
        if config.enabled && provider.requiresCredential && !hasKey { return "Needs \(provider.credentialLabel)" }
        if config.enabled { return "Enabled" }
        return "Not connected"
    }

    private var statusTone: Color {
        if isReady { return palette.online }
        if config.enabled { return palette.away }
        return palette.textSecondary
    }

    private func saveCredential() {
        let trimmed = credential.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            try store.saveCredential(trimmed, for: provider)
            var updated = config
            updated.enabled = true
            store.update(updated)
            credential = ""
            credentialMessage = "Saved to Keychain and connected."
            if store.defaultProviderID.isEmpty {
                store.defaultProviderID = provider.id
            }
        } catch {
            credentialMessage = error.localizedDescription
        }
    }
}

private struct AIAssistantActionsCard: View {
    @EnvironmentObject private var store: AISettingsStore
    @Environment(\.palette) private var palette

    var body: some View {
        SettingsCard(
            title: "Assistant actions",
            subtitle: "Choose where AI appears and which actions are available."
        ) {
            SettingsToggleRow(
                title: "Composer writing assistant",
                detail: "Show the sparkles button in the message composer. Suggestions always require your confirmation before they replace the draft.",
                isOn: $store.composerAssistantEnabled
            )
            if store.composerAssistantEnabled {
                actionGrid(
                    title: "Writing actions",
                    actions: AIWritingAction.allCases.map { ($0.rawValue, $0.title, $0.symbolName) },
                    isEnabled: store.isWritingActionEnabled,
                    toggle: store.toggleWritingAction
                )
            }

            Divider().overlay(palette.separator)

            SettingsToggleRow(
                title: "Message actions",
                detail: "Show AI actions and bot sharing in each message's action menu and hover toolbar.",
                isOn: $store.messageActionsEnabled
            )
            if store.messageActionsEnabled {
                actionGrid(
                    title: "Message actions",
                    actions: AIMessageAction.allCases.map { ($0.rawValue, $0.title, $0.symbolName) },
                    isEnabled: store.isMessageActionEnabled,
                    toggle: store.toggleMessageAction
                )
            }
        }
    }

    private func actionGrid(
        title: String,
        actions: [(String, String, String)],
        isEnabled: @escaping (AIWritingAction) -> Bool,
        toggle: @escaping (AIWritingAction) -> Void
    ) -> some View {
        actionChipGrid(title: title, actions: actions) { rawValue in
            guard let action = AIWritingAction(rawValue: rawValue) else { return false }
            return isEnabled(action)
        } onToggle: { rawValue in
            guard let action = AIWritingAction(rawValue: rawValue) else { return }
            toggle(action)
        }
    }

    private func actionGrid(
        title: String,
        actions: [(String, String, String)],
        isEnabled: @escaping (AIMessageAction) -> Bool,
        toggle: @escaping (AIMessageAction) -> Void
    ) -> some View {
        actionChipGrid(title: title, actions: actions) { rawValue in
            guard let action = AIMessageAction(rawValue: rawValue) else { return false }
            return isEnabled(action)
        } onToggle: { rawValue in
            guard let action = AIMessageAction(rawValue: rawValue) else { return }
            toggle(action)
        }
    }

    private func actionChipGrid(
        title: String,
        actions: [(String, String, String)],
        isEnabled: @escaping (String) -> Bool,
        onToggle: @escaping (String) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .dmFont(size: 11.5, weight: .medium)
                .foregroundStyle(palette.textSecondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 6)], alignment: .leading, spacing: 6) {
                ForEach(actions, id: \.0) { rawValue, title, symbol in
                    let enabled = isEnabled(rawValue)
                    Button { onToggle(rawValue) } label: {
                        HStack(spacing: 6) {
                            Image(systemName: enabled ? "checkmark.circle.fill" : "circle")
                                .dmFont(size: 11, weight: .medium)
                                .foregroundStyle(enabled ? palette.accent : palette.textTertiary)
                            Image(systemName: symbol)
                                .dmFont(size: 10.5)
                                .foregroundStyle(enabled ? palette.textPrimary : palette.textTertiary)
                                .frame(width: 14)
                            Text(title)
                                .dmFont(size: 11, weight: .medium)
                                .foregroundStyle(enabled ? palette.textPrimary : palette.textSecondary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(enabled ? palette.accentSoft.opacity(0.65) : palette.hoverFill.opacity(0.6))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(enabled ? palette.accent.opacity(0.32) : palette.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .help(enabled ? "Disable \(title)" : "Enable \(title)")
                }
            }
        }
        .padding(.top, 2)
    }
}

// MARK: - Integrations Settings

struct IntegrationsSettingsView: View {
    @EnvironmentObject private var store: IntegrationsStore
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsCard(
                title: "External connections",
                subtitle: "Connect services directly from this Mac. Credentials stay in the Keychain."
            ) {
                HStack(alignment: .top, spacing: 12) {
                    ConnectionIcon(symbol: "puzzlepiece.extension", tint: palette.accent)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.connectedCount == 0 ? "No client integrations connected" : "\(store.connectedCount) client integration\(store.connectedCount == 1 ? "" : "s") connected")
                            .dmFont(size: 13, weight: .semibold)
                            .foregroundStyle(palette.textPrimary)
                        Text("Client integrations make authenticated requests from this Mac and are separate from plugins and apps installed on your Mattermost server.")
                            .dmFont(size: 11.5)
                            .foregroundStyle(palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    StatusPill(
                        text: store.connectedCount == 0 ? "Optional" : "Active",
                        tone: store.connectedCount == 0 ? palette.textSecondary : palette.online
                    )
                }
                SettingsNotice(text: "Credentials are stored in the macOS Keychain, never in plain text or app preferences. Nothing is sent to Mattermost.")
            }

            SettingsCard(
                title: "Client integrations",
                subtitle: "Connect GitHub, GitLab, Jira, or a custom service with your own credentials."
            ) {
                VStack(spacing: 12) {
                    ForEach(IntegrationCatalog.all) { definition in
                        IntegrationCard(definition: definition)
                    }
                }
            }

            SettingsCard(
                title: "Mattermost server integrations",
                subtitle: "Managed by your Mattermost server administrator — not by this app."
            ) {
                SettingsNotice(text: "These integrations run inside Mattermost and are configured by your server admin. Client credentials in Dark Matter are not used for them.")
                VStack(spacing: 0) {
                    ForEach(IntegrationCatalog.serverManagedExamples) { example in
                        HStack(spacing: 10) {
                            Image(systemName: "server.rack")
                                .dmFont(size: 12, weight: .semibold)
                                .foregroundStyle(palette.accent)
                                .frame(width: 26, height: 26)
                                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.accentSoft))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(example.name)
                                    .dmFont(size: 12.5, weight: .medium)
                                    .foregroundStyle(palette.textPrimary)
                                Text(example.tagline)
                                    .dmFont(size: 10.5)
                                    .foregroundStyle(palette.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            SettingsBadge(text: "Server-managed")
                        }
                        .padding(.vertical, 8)
                        if example.id != IntegrationCatalog.serverManagedExamples.last?.id {
                            Divider().overlay(palette.separator)
                        }
                    }
                }
            }
        }
    }
}

private struct IntegrationCard: View {
    @EnvironmentObject private var store: IntegrationsStore
    @Environment(\.palette) private var palette
    let definition: IntegrationDefinition

    @State private var credential = ""
    @State private var credentialMessage: String?
    @State private var testResult: IntegrationTestResult?
    @State private var isTesting = false
    @State private var showKey = false

    private var config: IntegrationConfig { store.config(for: definition) }
    private var connected: Bool { store.isConnected(definition) }
    private var hasKey: Bool { store.hasCredential(for: definition) }
    private var showCredentialField: Bool { definition.authStyle != .none || definition.requiresCredential }

    private var baseURLBinding: Binding<String> {
        Binding(
            get: { config.baseURL },
            set: { newValue in
                var updated = config
                updated.baseURL = newValue
                store.update(updated)
            }
        )
    }

    private var accountBinding: Binding<String> {
        Binding(
            get: { config.account },
            set: { newValue in
                var updated = config
                updated.account = newValue
                store.update(updated)
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 11) {
                ConnectionIcon(symbol: definition.symbolName, tint: connected ? palette.online : palette.accent)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        Text(definition.name)
                            .dmFont(size: 13.5, weight: .semibold)
                            .foregroundStyle(palette.textPrimary)
                        StatusPill(text: statusText, tone: statusTone)
                        SettingsBadge(text: definition.scope.label, tint: palette.textSecondary)
                    }
                    Text(definition.tagline)
                        .dmFont(size: 11.5)
                        .foregroundStyle(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Toggle("Enable \(definition.name)", isOn: Binding(
                    get: { config.enabled },
                    set: { newValue in
                        var updated = config
                        updated.enabled = newValue
                        store.update(updated)
                        if newValue && definition.requiresCredential && !hasKey {
                            credentialMessage = "Add a \(definition.credentialLabel) to finish connecting."
                        }
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(palette.accent)
            }

            CapabilityGrid(capabilities: definition.capabilities)

            Divider().overlay(palette.separator)

            VStack(alignment: .leading, spacing: 9) {
                ConnectionField(label: "Base URL", placeholder: definition.defaultBaseURL, text: baseURLBinding)

                if let accountLabel = definition.accountLabel {
                    ConnectionField(
                        label: accountLabel,
                        placeholder: definition.accountPlaceholder ?? "",
                        text: accountBinding
                    )
                }
            }

            if showCredentialField {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(definition.credentialLabel)
                            .dmFont(size: 11.5, weight: .medium)
                            .foregroundStyle(palette.textSecondary)
                        Spacer()
                        Text(hasKey ? "Stored in Keychain" : (definition.requiresCredential ? "Not set" : "Not required"))
                            .dmFont(size: 10.5, weight: .medium)
                            .foregroundStyle(hasKey ? palette.online : palette.textTertiary)
                    }
                    HStack(spacing: 6) {
                        Group {
                            if showKey {
                                TextField("Enter \(definition.credentialLabel)", text: $credential)
                            } else {
                                SecureField("Enter \(definition.credentialLabel)", text: $credential)
                            }
                        }
                        .textFieldStyle(.plain)
                        .foregroundStyle(palette.textPrimary)
                        .dmFont(size: 12, design: .monospaced)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.border, lineWidth: 1))

                        Button(showKey ? "Hide" : "Show") { showKey.toggle() }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                    HStack(spacing: 8) {
                        Button(hasKey ? "Update Credential" : "Save & Connect") { saveCredential() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .tint(palette.accent)
                            .foregroundStyle(palette.onAccent)
                            .disabled(credential.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        if hasKey {
                            Button("Remove Credential", role: .destructive) {
                                do {
                                    try store.clearCredential(for: definition)
                                    credential = ""
                                    credentialMessage = "Credential removed from Keychain."
                                    testResult = nil
                                    var updated = config
                                    if definition.requiresCredential {
                                        updated.enabled = false
                                    }
                                    store.update(updated)
                                } catch {
                                    credentialMessage = error.localizedDescription
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }

                        if let credentialMessage {
                            Text(credentialMessage)
                                .dmFont(size: 10.5)
                                .foregroundStyle(palette.textSecondary)
                                .lineLimit(2)
                        }
                    }
                }
            }

            Divider().overlay(palette.separator)

            HStack(alignment: .center, spacing: 8) {
                Button {
                    Task {
                        isTesting = true
                        testResult = await store.testConnection(for: definition)
                        isTesting = false
                    }
                } label: {
                    HStack(spacing: 5) {
                        if isTesting {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "bolt.horizontal.circle")
                        }
                        Text("Test Connection")
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(isTesting || (definition.requiresCredential && !hasKey))

                if let testResult {
                    HStack(spacing: 4) {
                        Image(systemName: testResult.success ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        Text(testResult.message).lineLimit(2)
                    }
                    .dmFont(size: 10.5)
                    .foregroundStyle(testResult.success ? palette.online : palette.mention)
                }

                Spacer(minLength: 8)

                if let docsURL = definition.docsURL {
                    Link(destination: docsURL) {
                        Label("Docs", systemImage: "arrow.up.right.square")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if config.enabled || hasKey {
                    Button("Disconnect", role: .destructive) {
                        store.disconnect(definition)
                        credential = ""
                        testResult = nil
                        credentialMessage = "Integration disconnected."
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.surface.opacity(palette.isDark ? 0.48 : 0.62))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(connected ? palette.accent.opacity(0.38) : palette.border, lineWidth: 1)
        )
    }

    private var statusText: String {
        if connected { return "Connected" }
        if config.enabled && definition.requiresCredential && !hasKey { return "Needs \(definition.credentialLabel)" }
        if config.enabled { return "Enabled" }
        return "Not connected"
    }

    private var statusTone: Color {
        if connected { return palette.online }
        if config.enabled { return palette.away }
        return palette.textSecondary
    }

    private func saveCredential() {
        let trimmed = credential.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if definition.accountLabel != nil && config.account.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            credentialMessage = "Enter \(definition.accountLabel ?? "account") first."
            return
        }
        do {
            try store.saveCredential(trimmed, for: definition)
            var updated = config
            updated.enabled = true
            store.update(updated)
            credential = ""
            credentialMessage = "Saved to Keychain and connected."
        } catch {
            credentialMessage = error.localizedDescription
        }
    }
}

// MARK: - Shared Controls

private struct ConnectionIcon: View {
    @Environment(\.palette) private var palette
    let symbol: String
    let tint: Color

    var body: some View {
        Image(systemName: symbol)
            .dmFont(size: 13, weight: .semibold)
            .foregroundStyle(tint)
            .frame(width: 32, height: 32)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(tint.opacity(palette.isDark ? 0.18 : 0.12)))
    }
}

private struct StatusPill: View {
    @Environment(\.palette) private var palette
    let text: String
    let tone: Color

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(tone).frame(width: 5, height: 5)
            Text(text)
                .dmFont(size: 9.5, weight: .semibold)
                .foregroundStyle(tone)
                .lineLimit(1)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(tone.opacity(palette.isDark ? 0.14 : 0.10)))
    }
}

private struct ConnectionField: View {
    @Environment(\.palette) private var palette
    let label: String
    let placeholder: String
    @Binding var text: String
    var disabled: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .dmFont(size: 11.5, weight: .medium)
                .foregroundStyle(palette.textSecondary)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .foregroundStyle(palette.textPrimary)
                .dmFont(size: 12)
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                .disabled(disabled)
                .opacity(disabled ? 0.65 : 1)
        }
    }
}

private struct CapabilityGrid: View {
    @Environment(\.palette) private var palette
    let capabilities: [String]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 6)], alignment: .leading, spacing: 5) {
            ForEach(capabilities, id: \.self) { capability in
                HStack(alignment: .top, spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .dmFont(size: 9)
                        .foregroundStyle(palette.accent)
                        .padding(.top, 1)
                    Text(capability)
                        .dmFont(size: 10)
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(palette.hoverFill.opacity(0.65)))
            }
        }
    }
}
