import AppKit
import DarkMatterCore
import SwiftUI

// MARK: - AI Settings

struct AISettingsView: View {
    @Environment(\.palette) private var palette
    @StateObject private var store = AISettingsStore()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsCard(
                title: "AI providers",
                subtitle: "Connect the AI assistants and services you want to use from Dark Matter."
            ) {
                SettingsNotice(
                    text: "Provider credentials are stored in the macOS Keychain, never in plain text. These are client-side connections: nothing is sent until you explicitly invoke an AI action, and no credentials are synced to your Mattermost server."
                )
                SettingsToggleRow(
                    title: "Allow context sharing",
                    detail: "Let a connected provider receive selected message context when you run an AI action.",
                    isOn: $store.allowContextSharing
                )
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Default provider")
                            .dmFont(size: 12.5, weight: .medium)
                            .foregroundStyle(palette.textPrimary)
                        Text("Used when an AI action does not specify a provider.")
                            .dmFont(size: 11)
                            .foregroundStyle(palette.textSecondary)
                    }
                    Spacer(minLength: 12)
                    Picker("Default provider", selection: $store.defaultProviderID) {
                        ForEach(AIProviderCatalog.all, id: \.id) { provider in
                            Text(provider.name).tag(provider.id)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 190)
                }
            }

            ForEach(AIProviderCatalog.all, id: \.id) { provider in
                AIProviderCard(store: store, provider: provider)
            }

            SettingsCard(
                title: "Extensible by design",
                subtitle: "More providers can be added without changing the settings experience."
            ) {
                SettingsNotice(
                    text: "Each provider is described by a small definition (endpoint, auth style, default model, test path). Add a definition to the catalog and the same connection card, Keychain storage, and connection test are used automatically."
                )
            }
        }
    }
}

private struct AIProviderCard: View {
    @Environment(\.palette) private var palette
    @ObservedObject var store: AISettingsStore
    let provider: AIProviderDefinition

    @State private var credential = ""
    @State private var credentialMessage: String?
    @State private var testResult: ConnectionTestResult?
    @State private var isTesting = false

    private var config: AIProviderConfig { store.config(for: provider.id) }
    private var hasCredential: Bool { store.hasCredential(for: provider.id) }

    var body: some View {
        SettingsCard(title: provider.name, subtitle: provider.tagline) {
            HStack(spacing: 8) {
                Image(systemName: provider.symbolName)
                    .dmFont(size: 12, weight: .semibold)
                    .foregroundStyle(palette.accentText)
                    .frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.accentSoft))
                SettingsBadge(
                    text: config.enabled ? "Enabled" : "Disabled",
                    tint: config.enabled ? palette.online : palette.textSecondary
                )
                if store.defaultProviderID == provider.id {
                    SettingsBadge(text: "Default", tint: palette.accent)
                }
                if provider.requiresCredential {
                    SettingsBadge(
                        text: hasCredential ? "Keychain saved" : "Credential needed",
                        tint: hasCredential ? palette.online : palette.away
                    )
                } else {
                    SettingsBadge(text: "No credential needed")
                }
                Spacer(minLength: 0)
                if let docsURL = provider.docsURL {
                    Link("Docs ↗", destination: docsURL)
                        .dmFont(size: 11.5, weight: .medium)
                        .foregroundStyle(palette.accentText)
                }
            }

            SettingsToggleRow(
                title: "Enable \(provider.name)",
                detail: "Make this provider available for AI actions and the default provider picker.",
                isOn: Binding(
                    get: { store.config(for: provider.id).enabled },
                    set: { newValue in
                        updateConfig { $0.enabled = newValue }
                    }
                )
            )

            ConnectionField(
                label: "Base URL",
                placeholder: provider.defaultBaseURL,
                text: Binding(
                    get: { store.config(for: provider.id).baseURL },
                    set: { newValue in updateConfig { $0.baseURL = newValue } }
                ),
                disabled: false
            )

            ConnectionField(
                label: "Model",
                placeholder: provider.defaultModel,
                text: Binding(
                    get: { store.config(for: provider.id).model },
                    set: { newValue in updateConfig { $0.model = newValue } }
                ),
                disabled: false
            )

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(provider.requiresCredential ? provider.credentialLabel : "Optional credential")
                        .dmFont(size: 11.5, weight: .medium)
                        .foregroundStyle(palette.textSecondary)
                    Spacer(minLength: 0)
                    Text(hasCredential ? "Stored in Keychain" : (provider.requiresCredential ? "Not set" : "Not required"))
                        .dmFont(size: 11)
                        .foregroundStyle(hasCredential ? palette.online : palette.textTertiary)
                }
                HStack(spacing: 8) {
                    SecureField(provider.requiresCredential ? "Enter \(provider.credentialLabel)" : "Optional token or key", text: $credential)
                        .textFieldStyle(.plain)
                        .dmFont(size: 12)
                        .foregroundStyle(palette.textPrimary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.surface))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                    Button("Save") {
                        saveCredential()
                    }
                    .controlSize(.small)
                    .disabled(credential.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if hasCredential {
                        Button("Remove") {
                            clearCredential()
                        }
                        .controlSize(.small)
                    }
                }
                if let credentialMessage {
                    Text(credentialMessage)
                        .dmFont(size: 11)
                        .foregroundStyle(palette.textSecondary)
                }
            }

            HStack(spacing: 8) {
                Button {
                    testConnection()
                } label: {
                    HStack(spacing: 5) {
                        if isTesting {
                            ProgressView().controlSize(.small)
                        }
                        Text(isTesting ? "Testing…" : "Test Connection")
                    }
                }
                .controlSize(.small)
                .disabled(isTesting)

                if let testResult {
                    Text(testResult.message)
                        .dmFont(size: 11.5, weight: .medium)
                        .foregroundStyle(testResult.success ? palette.online : palette.mention)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func updateConfig(_ mutate: (inout AIProviderConfig) -> Void) {
        var next = store.config(for: provider.id)
        mutate(&next)
        store.update(next)
    }

    private func saveCredential() {
        do {
            try store.saveCredential(credential, for: provider.id)
            credential = ""
            credentialMessage = "Saved to macOS Keychain."
            testResult = nil
        } catch {
            credentialMessage = "Couldn’t save credential: \(error.localizedDescription)"
        }
    }

    private func clearCredential() {
        do {
            try store.clearCredential(for: provider.id)
            credential = ""
            credentialMessage = "Removed from Keychain."
            testResult = nil
        } catch {
            credentialMessage = "Couldn’t remove credential: \(error.localizedDescription)"
        }
    }

    private func testConnection() {
        testResult = nil
        isTesting = true
        Task {
            let result = await store.testConnection(for: provider)
            testResult = result
            isTesting = false
        }
    }
}

// MARK: - Integrations Settings

struct IntegrationsSettingsView: View {
    @Environment(\.palette) private var palette
    @StateObject private var store = IntegrationsStore()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsCard(
                title: "Client integrations",
                subtitle: "External services connected directly from this Mac."
            ) {
                SettingsNotice(
                    text: "Client integrations are separate from Mattermost server plugins and apps. They store credentials in the macOS Keychain and make authenticated requests directly from Dark Matter — never in plain text and never through a third-party proxy."
                )
            }

            ForEach(IntegrationCatalog.all, id: \.id) { definition in
                IntegrationCard(store: store, definition: definition)
            }

            SettingsCard(
                title: "Mattermost server integrations",
                subtitle: "Managed by your Mattermost workspace or server administrator."
            ) {
                SettingsNotice(
                    text: "Plugins and apps such as GitHub, GitLab, Jira, and Mattermost Apps are installed and configured on the Mattermost server. Dark Matter can display their messages, but their credentials and permissions are controlled server-side, not by this app."
                )
                VStack(spacing: 8) {
                    ForEach(IntegrationCatalog.serverManagedExamples, id: \.self) { example in
                        HStack(spacing: 8) {
                            Image(systemName: "server.rack")
                                .dmFont(size: 11, weight: .semibold)
                                .foregroundStyle(palette.textSecondary)
                            Text(example)
                                .dmFont(size: 12.5)
                                .foregroundStyle(palette.textPrimary)
                            Spacer(minLength: 0)
                            SettingsBadge(text: "Server-managed", tint: palette.textSecondary)
                        }
                    }
                }
            }
        }
    }
}

private struct IntegrationCard: View {
    @Environment(\.palette) private var palette
    @ObservedObject var store: IntegrationsStore
    let definition: IntegrationDefinition

    @State private var credential = ""
    @State private var credentialMessage: String?
    @State private var testResult: IntegrationTestResult?
    @State private var isTesting = false

    private var config: IntegrationConfig { store.config(for: definition.id) }
    private var hasCredential: Bool { store.hasCredential(for: definition.id) }

    var body: some View {
        SettingsCard(title: definition.name, subtitle: definition.tagline) {
            HStack(spacing: 8) {
                Image(systemName: definition.symbolName)
                    .dmFont(size: 12, weight: .semibold)
                    .foregroundStyle(palette.accentText)
                    .frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.accentSoft))
                SettingsBadge(
                    text: config.enabled ? "Enabled" : "Disabled",
                    tint: config.enabled ? palette.online : palette.textSecondary
                )
                SettingsBadge(text: definition.scope.label, tint: palette.accent)
                if definition.requiresCredential {
                    SettingsBadge(
                        text: hasCredential ? "Keychain saved" : "Credential needed",
                        tint: hasCredential ? palette.online : palette.away
                    )
                }
                Spacer(minLength: 0)
                if let docsURL = definition.docsURL {
                    Link("Docs ↗", destination: docsURL)
                        .dmFont(size: 11.5, weight: .medium)
                        .foregroundStyle(palette.accentText)
                }
            }

            SettingsToggleRow(
                title: "Enable \(definition.name)",
                detail: "Allow this client to use the saved connection for integration actions.",
                isOn: Binding(
                    get: { store.config(for: definition.id).enabled },
                    set: { newValue in updateConfig { $0.enabled = newValue } }
                )
            )

            ConnectionField(
                label: "Base URL",
                placeholder: definition.defaultBaseURL,
                text: Binding(
                    get: { store.config(for: definition.id).baseURL },
                    set: { newValue in updateConfig { $0.baseURL = newValue } }
                ),
                disabled: false
            )

            if let accountLabel = definition.accountLabel {
                ConnectionField(
                    label: accountLabel,
                    placeholder: definition.accountPlaceholder ?? "",
                    text: Binding(
                        get: { store.config(for: definition.id).account },
                        set: { newValue in updateConfig { $0.account = newValue } }
                    ),
                    disabled: false
                )
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(definition.requiresCredential ? definition.credentialLabel : "Optional credential")
                        .dmFont(size: 11.5, weight: .medium)
                        .foregroundStyle(palette.textSecondary)
                    Spacer(minLength: 0)
                    Text(hasCredential ? "Stored in Keychain" : (definition.requiresCredential ? "Not set" : "Not required"))
                        .dmFont(size: 11)
                        .foregroundStyle(hasCredential ? palette.online : palette.textTertiary)
                }
                HStack(spacing: 8) {
                    SecureField(definition.requiresCredential ? "Enter \(definition.credentialLabel)" : "Optional token", text: $credential)
                        .textFieldStyle(.plain)
                        .dmFont(size: 12)
                        .foregroundStyle(palette.textPrimary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.surface))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                    Button("Save") {
                        saveCredential()
                    }
                    .controlSize(.small)
                    .disabled(credential.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if hasCredential {
                        Button("Remove") {
                            clearCredential()
                        }
                        .controlSize(.small)
                    }
                }
                if let credentialMessage {
                    Text(credentialMessage)
                        .dmFont(size: 11)
                        .foregroundStyle(palette.textSecondary)
                }
            }

            HStack(spacing: 8) {
                Button {
                    testConnection()
                } label: {
                    HStack(spacing: 5) {
                        if isTesting {
                            ProgressView().controlSize(.small)
                        }
                        Text(isTesting ? "Testing…" : "Test Connection")
                    }
                }
                .controlSize(.small)
                .disabled(isTesting)

                if let testResult {
                    Text(testResult.message)
                        .dmFont(size: 11.5, weight: .medium)
                        .foregroundStyle(testResult.success ? palette.online : palette.mention)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func updateConfig(_ mutate: (inout IntegrationConfig) -> Void) {
        var next = store.config(for: definition.id)
        mutate(&next)
        store.update(next)
    }

    private func saveCredential() {
        do {
            try store.saveCredential(credential, for: definition.id)
            credential = ""
            credentialMessage = "Saved to macOS Keychain."
            testResult = nil
        } catch {
            credentialMessage = "Couldn’t save credential: \(error.localizedDescription)"
        }
    }

    private func clearCredential() {
        do {
            try store.clearCredential(for: definition.id)
            credential = ""
            credentialMessage = "Removed from Keychain."
            testResult = nil
        } catch {
            credentialMessage = "Couldn’t remove credential: \(error.localizedDescription)"
        }
    }

    private func testConnection() {
        testResult = nil
        isTesting = true
        Task {
            let result = await store.testConnection(for: definition)
            testResult = result
            isTesting = false
        }
    }
}

// MARK: - Shared connection field

private struct ConnectionField: View {
    @Environment(\.palette) private var palette
    let label: String
    let placeholder: String
    @Binding var text: String
    let disabled: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .dmFont(size: 11.5, weight: .medium)
                .foregroundStyle(palette.textSecondary)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .dmFont(size: 12)
                .foregroundStyle(palette.textPrimary)
                .disabled(disabled)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.surface))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                .opacity(disabled ? 0.65 : 1)
        }
    }
}
