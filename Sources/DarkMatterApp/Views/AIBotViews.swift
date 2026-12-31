import AppKit
import DarkMatterCore
import SwiftUI

// MARK: - Avatar

struct BotAvatarView: View {
    @Environment(\.palette) private var palette
    let bot: AIBot
    var size: CGFloat = 36
    var isAvailable: Bool = true

    private var colors: [Color] {
        let seed = (bot.avatar + bot.name).unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
        let choices: [[Color]] = [
            [palette.accent, palette.accent.opacity(0.55)],
            [palette.away, palette.mention],
            [palette.online, palette.accent],
            [palette.mention, palette.accentText]
        ]
        return choices[abs(seed) % choices.count]
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Circle()
                .fill(
                    LinearGradient(
                        colors: colors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size, height: size)
                .overlay(
                    Circle().strokeBorder(Color.white.opacity(palette.isDark ? 0.18 : 0.35), lineWidth: 1)
                )
                .overlay(
                    Text(bot.avatar.isEmpty ? "🤖" : bot.avatar)
                        .font(.system(size: size * 0.5))
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                )
                .shadow(color: palette.shadow.opacity(0.35), radius: 3, y: 1)

            Circle()
                .fill(isAvailable ? palette.online : palette.textTertiary)
                .frame(width: max(8, size * 0.26), height: max(8, size * 0.26))
                .overlay(Circle().strokeBorder(palette.sidebarBackground, lineWidth: 1.5))
        }
        .frame(width: size, height: size)
        .accessibilityLabel("\(bot.displayName), \(isAvailable ? "available" : "unavailable")")
    }
}

// MARK: - Conversation

struct AIBotConversationView: View {
    @EnvironmentObject private var aiBots: AIBotStore
    @EnvironmentObject private var aiSettings: AISettingsStore
    @Environment(\.palette) private var palette
    let botID: String

    @State private var draft = ""
    @FocusState private var focused: Bool
    @State private var focusToken = 0

    private var bot: AIBot? { aiBots.bot(id: botID) }
    private var messages: [AIBotChatMessage] { aiBots.conversation(for: botID) }
    private var isSending: Bool { aiBots.sendingBotIDs.contains(botID) }

    var body: some View {
        if let bot {
            VStack(spacing: 0) {
                header(bot)
                Rectangle().fill(palette.separator).frame(height: 1)
                conversation(bot)
                Rectangle().fill(palette.separator).frame(height: 1)
                composer(bot)
            }
            .background(palette.chatBackground)
        } else {
            VStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.system(size: 34))
                    .foregroundStyle(palette.accent)
                Text("Bot unavailable")
                    .dmFont(size: 16, weight: .semibold)
                    .foregroundStyle(palette.textPrimary)
                Text("This bot was removed. Pick another assistant or create a new one.")
                    .dmFont(size: 12.5)
                    .foregroundStyle(palette.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.chatBackground)
        }
    }

    private func header(_ bot: AIBot) -> some View {
        HStack(spacing: 10) {
            BotAvatarView(bot: bot, size: 34, isAvailable: aiBots.isAvailable(bot, settings: aiSettings))
            VStack(alignment: .leading, spacing: 1) {
                Text(bot.name)
                    .dmFont(size: 16, weight: .bold)
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(1)
                Text(providerLine(for: bot))
                    .dmFont(size: 11)
                    .foregroundStyle(palette.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            if !messages.isEmpty {
                Button {
                    aiBots.clearConversation(for: botID)
                } label: {
                    Image(systemName: "trash")
                        .dmFont(size: 12, weight: .medium)
                        .foregroundStyle(palette.textSecondary)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(palette.hoverFill))
                }
                .buttonStyle(.plain)
                .help("Clear conversation")
                .accessibilityLabel("Clear conversation")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(palette.headerBackground)
    }

    private func providerLine(for bot: AIBot) -> String {
        let provider = aiBots.effectiveProviderName(for: bot, settings: aiSettings)
        let model = aiBots.effectiveModel(for: bot, settings: aiSettings)
        if model.isEmpty { return provider }
        return "\(provider) · \(model)"
    }

    @ViewBuilder
    private func conversation(_ bot: AIBot) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if messages.isEmpty {
                        emptyState(bot)
                    } else {
                        ForEach(messages) { message in
                            bubble(message, bot: bot)
                        }
                    }
                    if isSending {
                        typingBubble(bot)
                            .id("typing-\(botID)")
                    }
                    if let error = aiBots.errors[botID], !error.isEmpty {
                        errorBanner(error)
                    }
                    Color.clear.frame(height: 4).id("bottom-\(botID)")
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }
            .onChange(of: messages.count) { _, _ in
                withAnimation(.easeOut(duration: 0.18)) {
                    proxy.scrollTo("bottom-\(botID)", anchor: .bottom)
                }
            }
            .onChange(of: isSending) { _, sending in
                if sending {
                    withAnimation(.easeOut(duration: 0.18)) {
                        proxy.scrollTo("bottom-\(botID)", anchor: .bottom)
                    }
                }
            }
            .onAppear {
                proxy.scrollTo("bottom-\(botID)", anchor: .bottom)
            }
        }
    }

    private func emptyState(_ bot: AIBot) -> some View {
        VStack(spacing: 14) {
            BotAvatarView(bot: bot, size: 58, isAvailable: aiBots.isAvailable(bot, settings: aiSettings))
            VStack(spacing: 4) {
                Text("Chat with \(bot.name)")
                    .dmFont(size: 18, weight: .bold)
                    .foregroundStyle(palette.textPrimary)
                Text(bot.personality.isEmpty ? "Your AI assistant is ready." : bot.personality)
                    .dmFont(size: 12.5)
                    .foregroundStyle(palette.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }
            if aiSettings.hasAnyReadyProvider {
                HStack(spacing: 8) {
                    ForEach(suggestions, id: \.self) { suggestion in
                        Button {
                            send(suggestion)
                        } label: {
                            Text(suggestion)
                                .dmFont(size: 11.5, weight: .medium)
                                .foregroundStyle(palette.textPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(palette.surface)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(palette.border, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                SettingsNotice(text: "Connect and enable an AI provider in Settings → AI to start chatting with bots.")
                    .frame(maxWidth: 430)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.top, 44)
        .padding(.bottom, 24)
    }

    private let suggestions = ["Help me brainstorm", "Summarize a thread", "Extract action items"]

    private func bubble(_ message: AIBotChatMessage, bot: AIBot) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            if message.isUser { Spacer(minLength: 64) }
            if !message.isUser {
                BotAvatarView(bot: bot, size: 26, isAvailable: aiBots.isAvailable(bot, settings: aiSettings))
            }
            VStack(alignment: .leading, spacing: 3) {
                Group {
                    if message.isUser {
                        Text(message.content)
                            .dmFont(size: 13.5)
                            .foregroundStyle(palette.onAccent)
                            .textSelection(.enabled)
                    } else {
                        RichMarkdownView(text: message.content, fillWidth: false)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(message.isUser ? palette.accent : palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(message.isUser ? Color.clear : palette.border, lineWidth: 1)
                )

                if let usage = message.usage, !usage.isEmpty {
                    Text(usage)
                        .dmFont(size: 9.5)
                        .foregroundStyle(palette.textTertiary)
                        .padding(.leading, 3)
                }
            }
            if !message.isUser { Spacer(minLength: 64) }
        }
    }

    private func typingBubble(_ bot: AIBot) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            BotAvatarView(bot: bot, size: 26, isAvailable: true)
            HStack(spacing: 7) {
                ProgressView().controlSize(.mini)
                Text("\(bot.name) is thinking…")
                    .dmFont(size: 12)
                    .foregroundStyle(palette.textSecondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
            Spacer(minLength: 64)
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .dmFont(size: 11)
                .foregroundStyle(palette.mention)
            Text(message)
                .dmFont(size: 11.5)
                .foregroundStyle(palette.mention)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.mention.opacity(palette.isDark ? 0.14 : 0.09)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.mention.opacity(0.28), lineWidth: 1))
    }

    private func composer(_ bot: AIBot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if !aiSettings.hasAnyReadyProvider {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill")
                        .dmFont(size: 11)
                        .foregroundStyle(palette.accentText)
                    Text("Connect an AI provider in Settings → AI to message \(bot.name).")
                        .dmFont(size: 11.5)
                        .foregroundStyle(palette.textSecondary)
                }
            }
            HStack(alignment: .bottom, spacing: 8) {
                ZStack(alignment: .topLeading) {
                    if draft.isEmpty {
                        Text("Message \(bot.name)…")
                            .dmFont(size: 13.5)
                            .foregroundStyle(palette.textTertiary)
                            .padding(.top, 2)
                            .allowsHitTesting(false)
                    }
                    RichTextEditor(
                        text: $draft,
                        selection: .constant(NSRange(location: draft.utf16.count, length: 0)),
                        palette: palette,
                        fontSize: 13.5,
                        placeholder: "",
                        focusToken: focusToken,
                        enterToSend: true,
                        onSubmit: { send() }
                    )
                    .frame(height: 34)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: palette.inputCornerRadius, style: .continuous).fill(palette.surface))
                .overlay(
                    RoundedRectangle(cornerRadius: palette.inputCornerRadius, style: .continuous)
                        .strokeBorder(palette.border, lineWidth: 1)
                )

                Button {
                    send()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 27))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(canSend ? palette.accent : palette.textTertiary.opacity(0.55))
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .help("Send message (↩)")
                .accessibilityLabel("Send message")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(palette.chatBackground)
    }

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSending && aiSettings.hasAnyReadyProvider
    }

    private func send(_ override: String? = nil) {
        let raw = (override ?? draft).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, !isSending, aiSettings.hasAnyReadyProvider else { return }
        if override == nil {
            draft = ""
        }
        Task { @MainActor in
            _ = await aiBots.sendMessage(raw, to: botID, settings: aiSettings)
            focusToken += 1
        }
    }
}

// MARK: - Bot editor

struct BotEditorView: View {
    @EnvironmentObject private var aiBots: AIBotStore
    @EnvironmentObject private var aiSettings: AISettingsStore
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    let botID: String?
    @State private var name: String
    @State private var avatar: String
    @State private var personality: String
    @State private var instructions: String
    @State private var providerID: String
    @State private var model: String
    @State private var enabled: Bool
    @State private var errorMessage: String?

    init(bot: AIBot? = nil) {
        self.botID = bot?.id
        _name = State(initialValue: bot?.name ?? "")
        _avatar = State(initialValue: bot?.avatar ?? "🤖")
        _personality = State(initialValue: bot?.personality ?? "")
        _instructions = State(initialValue: bot?.instructions ?? "")
        _providerID = State(initialValue: bot?.providerID ?? "")
        _model = State(initialValue: bot?.model ?? "")
        _enabled = State(initialValue: bot?.enabled ?? true)
    }

    private var previewBot: AIBot {
        AIBot(
            id: botID ?? "preview",
            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "New Bot" : name,
            avatar: avatar.isEmpty ? "🤖" : avatar
        )
    }

    private var providerSelection: Binding<String> {
        Binding(
            get: { providerID },
            set: { newValue in
                providerID = newValue
                if newValue.isEmpty {
                    model = ""
                } else if model.isEmpty, let def = aiSettings.definition(for: newValue) {
                    model = def.defaultModel
                }
            }
        )
    }

    private var selectedDefinition: AIProviderDefinition? {
        let id = providerID.isEmpty ? aiSettings.defaultProviderID : providerID
        return aiSettings.definition(for: id)
    }

    private var effectiveProviderName: String {
        if providerID.isEmpty { return "Default provider" }
        return aiSettings.definition(for: providerID)?.name ?? providerID
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                BotAvatarView(bot: previewBot, size: 44, isAvailable: enabled)
                VStack(alignment: .leading, spacing: 2) {
                    Text(botID == nil ? "New AI Bot" : "Edit AI Bot")
                        .dmFont(size: 18, weight: .bold)
                        .foregroundStyle(palette.textPrimary)
                    Text("Give your assistant a distinct identity, voice, and model.")
                        .dmFont(size: 12)
                        .foregroundStyle(palette.textSecondary)
                }
                Spacer()
            }
            .padding(20)
            Rectangle().fill(palette.separator).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SettingsCard(
                        title: "Identity",
                        subtitle: "How this bot appears and behaves in conversations."
                    ) {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Avatar")
                                    .dmFont(size: 11, weight: .medium)
                                    .foregroundStyle(palette.textSecondary)
                                TextField("🤖", text: $avatar)
                                    .textFieldStyle(.plain)
                                    .dmFont(size: 20)
                                    .multilineTextAlignment(.center)
                                    .frame(width: 58, height: 38)
                                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Name")
                                    .dmFont(size: 11, weight: .medium)
                                    .foregroundStyle(palette.textSecondary)
                                TextField("e.g. Nova", text: $name)
                                    .textFieldStyle(.plain)
                                    .dmFont(size: 13, weight: .medium)
                                    .foregroundStyle(palette.textPrimary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                            }
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Personality")
                                .dmFont(size: 11, weight: .medium)
                                .foregroundStyle(palette.textSecondary)
                            TextField("Warm, sharp, and concise", text: $personality)
                                .textFieldStyle(.plain)
                                .dmFont(size: 13)
                                .foregroundStyle(palette.textPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Instructions")
                                .dmFont(size: 11, weight: .medium)
                                .foregroundStyle(palette.textSecondary)
                            TextField("Describe how this assistant should respond…", text: $instructions, axis: .vertical)
                                .textFieldStyle(.plain)
                                .dmFont(size: 13)
                                .foregroundStyle(palette.textPrimary)
                                .lineLimit(3...7)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                        }
                    }

                    SettingsCard(
                        title: "Model & provider",
                        subtitle: "Use the shared default provider or pin this bot to a specific provider and model."
                    ) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Provider")
                                .dmFont(size: 11, weight: .medium)
                                .foregroundStyle(palette.textSecondary)
                            Picker("Provider", selection: providerSelection) {
                                Text("Default provider (\(aiSettings.definition(for: aiSettings.defaultProviderID)?.name ?? "None"))").tag("")
                                ForEach(AIProviderCatalog.all) { provider in
                                    Text(provider.name).tag(provider.id)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            SettingsText("Current: \(effectiveProviderName)")
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Model")
                                .dmFont(size: 11, weight: .medium)
                                .foregroundStyle(palette.textSecondary)
                            HStack(spacing: 8) {
                                TextField(modelPlaceholder, text: $model)
                                    .textFieldStyle(.plain)
                                    .dmFont(size: 13)
                                    .foregroundStyle(palette.textPrimary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                                if let def = selectedDefinition {
                                    ForEach(def.suggestedModels.prefix(4), id: \.self) { suggestion in
                                        Button(suggestion) {
                                            model = suggestion
                                        }
                                        .buttonStyle(.plain)
                                        .dmFont(size: 10.5, weight: .medium)
                                        .foregroundStyle(palette.accentText)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 4)
                                        .background(Capsule().fill(palette.accentSoft))
                                    }
                                }
                            }
                        }

                        SettingsToggleRow(
                            title: "Enabled",
                            detail: "Show this bot in the sidebar when its provider is ready.",
                            isOn: $enabled
                        )
                    }
                }
                .padding(20)
            }
            Rectangle().fill(palette.separator).frame(height: 1)
            HStack(spacing: 10) {
                if let botID, aiBots.bot(id: botID) != nil {
                    Button("Delete Bot", role: .destructive) {
                        aiBots.deleteBot(id: botID)
                        dismiss()
                    }
                    .controlSize(.small)
                }
                if let errorMessage {
                    Text(errorMessage)
                        .dmFont(size: 11.5)
                        .foregroundStyle(palette.mention)
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .controlSize(.small)
                Button("Save Bot") { save() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .tint(palette.accent)
                    .foregroundStyle(palette.onAccent)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .frame(width: 580, height: 640)
        .background(palette.threadBackground)
        .preferredColorScheme(palette.preferredColorScheme)
        .tint(palette.accent)
    }

    private var modelPlaceholder: String {
        let def = selectedDefinition
        return def?.defaultModel.isEmpty == false ? def!.defaultModel : "Use provider default"
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            errorMessage = "Give your bot a name."
            return
        }
        let avatarValue = avatar.trimmingCharacters(in: .whitespacesAndNewlines)
        let personalityValue = personality.trimmingCharacters(in: .whitespacesAndNewlines)
        let instructionsValue = instructions.trimmingCharacters(in: .whitespacesAndNewlines)
        if let botID, var existing = aiBots.bot(id: botID) {
            existing.name = trimmedName
            existing.avatar = avatarValue.isEmpty ? "🤖" : avatarValue
            existing.personality = personalityValue
            existing.instructions = instructionsValue
            existing.providerID = providerID
            existing.model = model.trimmingCharacters(in: .whitespacesAndNewlines)
            existing.enabled = enabled
            aiBots.update(existing)
        } else {
            aiBots.addBot(
                AIBot(
                    name: trimmedName,
                    avatar: avatarValue.isEmpty ? "🤖" : avatarValue,
                    personality: personalityValue,
                    instructions: instructionsValue,
                    providerID: providerID,
                    model: model.trimmingCharacters(in: .whitespacesAndNewlines),
                    enabled: enabled
                )
            )
        }
        dismiss()
    }
}

private struct SettingsText: View {
    @Environment(\.palette) private var palette
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .dmFont(size: 10.5)
            .foregroundStyle(palette.textTertiary)
    }
}

// MARK: - Management

struct AIBotManagementCard: View {
    @EnvironmentObject private var aiBots: AIBotStore
    @EnvironmentObject private var aiSettings: AISettingsStore
    @Environment(\.palette) private var palette
    @State private var editingBot: AIBot?
    @State private var creatingBot = false

    var body: some View {
        SettingsCard(
            title: "AI Bots",
            subtitle: "Create assistants that appear in the sidebar when a compatible provider is ready."
        ) {
            if aiBots.bots.isEmpty {
                SettingsNotice(text: "No bots yet. Create one to start using AI in the sidebar.")
            } else {
                VStack(spacing: 8) {
                    ForEach(aiBots.bots) { bot in
                        botRow(bot)
                    }
                }
            }

            HStack(spacing: 8) {
                Button {
                    creatingBot = true
                } label: {
                    Label("Add Bot", systemImage: "plus")
                        .dmFont(size: 12, weight: .semibold)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(palette.accent)
                .foregroundStyle(palette.onAccent)
                Spacer()
                if !aiSettings.hasAnyReadyProvider {
                    Text("Connect a provider to activate bots")
                        .dmFont(size: 11)
                        .foregroundStyle(palette.textSecondary)
                }
            }
        }
        .sheet(item: $editingBot) { bot in
            BotEditorView(bot: bot)
                .environmentObject(aiBots)
                .environmentObject(aiSettings)
        }
        .sheet(isPresented: $creatingBot) {
            BotEditorView()
                .environmentObject(aiBots)
                .environmentObject(aiSettings)
        }
    }

    private func botRow(_ bot: AIBot) -> some View {
        let available = aiBots.isAvailable(bot, settings: aiSettings)
        return HStack(spacing: 10) {
            BotAvatarView(bot: bot, size: 32, isAvailable: available)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(bot.displayName)
                        .dmFont(size: 13, weight: .semibold)
                        .foregroundStyle(palette.textPrimary)
                    SettingsBadge(
                        text: available ? "Ready" : (bot.enabled ? "Needs provider" : "Disabled"),
                        tint: available ? palette.online : palette.textTertiary
                    )
                }
                Text("\(aiBots.effectiveProviderName(for: bot, settings: aiSettings)) · \(aiBots.effectiveModel(for: bot, settings: aiSettings))")
                    .dmFont(size: 10.5)
                    .foregroundStyle(palette.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Toggle("", isOn: Binding(
                get: { bot.enabled },
                set: { newValue in
                    var updated = bot
                    updated.enabled = newValue
                    aiBots.update(updated)
                }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)
            .tint(palette.accent)

            Button {
                editingBot = bot
            } label: {
                Image(systemName: "pencil")
                    .dmFont(size: 11.5, weight: .medium)
                    .foregroundStyle(palette.textSecondary)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(palette.hoverFill))
            }
            .buttonStyle(.plain)
            .help("Edit \(bot.displayName)")
            .accessibilityLabel("Edit \(bot.displayName)")

            Button {
                aiBots.deleteBot(id: bot.id)
            } label: {
                Image(systemName: "trash")
                    .dmFont(size: 11.5, weight: .medium)
                    .foregroundStyle(palette.textSecondary)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(palette.hoverFill))
            }
            .buttonStyle(.plain)
            .help("Delete \(bot.displayName)")
            .accessibilityLabel("Delete \(bot.displayName)")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(palette.surface.opacity(palette.isDark ? 0.65 : 0.85))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(palette.border.opacity(0.7), lineWidth: 1)
        )
    }
}
