import AppKit
import DarkMatterCore
import SwiftUI

struct AIMessageRequest: Identifiable {
    let id = UUID()
    let action: AIMessageAction
    let messageText: String
    let author: String
    let channelName: String
    let conversation: [String]
}

/// Runs a contextual AI action on a message and shows an editable result sheet. Results are never
/// posted or inserted automatically.
struct AIMessageResultView: View {
    @EnvironmentObject private var settings: AISettingsStore
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    let request: AIMessageRequest

    @State private var providerID = ""
    @State private var model = ""
    @State private var targetLanguage: AITargetLanguage = .english
    @State private var question = ""
    @State private var result = ""
    @State private var isGenerating = false
    @State private var errorMessage: String?
    @State private var usage: AIUsage?
    @State private var copied = false

    private var readyProviders: [AIProviderDefinition] { settings.readyProviders }
    private var currentDefinition: AIProviderDefinition? {
        settings.definition(for: providerID) ?? readyProviders.first
    }
    private var modelSuggestions: [String] {
        currentDefinition?.suggestedModels ?? []
    }
    private var canRun: Bool {
        guard !isGenerating else { return false }
        if request.action == .ask && question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
        return currentDefinition.map { settings.isProviderReady($0) } == true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider().overlay(palette.separator)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    sourcePreview
                    if readyProviders.isEmpty {
                        SettingsNotice(text: "Connect and enable an AI provider in Settings → AI to use AI actions.")
                    } else {
                        actionParameters
                        configuration
                        runButton
                    }
                    if let errorMessage {
                        errorBanner(errorMessage)
                    }
                    resultArea
                }
                .padding(18)
            }
            Divider().overlay(palette.separator)
            footer
        }
        .frame(width: 540, height: 600)
        .background(palette.threadBackground)
        .preferredColorScheme(palette.preferredColorScheme)
        .onAppear(perform: prepareDefaults)
        .onChange(of: providerID) { _, newValue in
            guard !newValue.isEmpty else { return }
            let saved = settings.config(for: newValue).model.trimmingCharacters(in: .whitespacesAndNewlines)
            model = saved.isEmpty ? (settings.definition(for: newValue)?.defaultModel ?? "") : saved
            result = ""
            usage = nil
            errorMessage = nil
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: request.action.symbolName)
                .dmFont(size: 14, weight: .semibold)
                .foregroundStyle(palette.accentText)
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(palette.accentSoft))
            VStack(alignment: .leading, spacing: 1) {
                Text(request.action.title)
                    .dmFont(size: 15.5, weight: .bold)
                    .foregroundStyle(palette.textPrimary)
                Text("AI result • editable before you use it")
                    .dmFont(size: 11.5)
                    .foregroundStyle(palette.textSecondary)
            }
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .dmFont(size: 11, weight: .bold)
                    .foregroundStyle(palette.textSecondary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(palette.hoverFill))
            }
            .buttonStyle(.plain)
            .help("Close")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    private var sourcePreview: some View {
        VStack(alignment: .leading, spacing: 5) {
            fieldLabel("Message from \(request.author) in \(request.channelName)")
            Text(request.messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "(empty message)" : request.messageText)
                .dmFont(size: 12)
                .foregroundStyle(palette.textPrimary)
                .lineLimit(5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
        }
    }

    @ViewBuilder
    private var actionParameters: some View {
        if request.action == .translate {
            HStack {
                Text("Translate to")
                    .dmFont(size: 12, weight: .medium)
                    .foregroundStyle(palette.textPrimary)
                Spacer()
                Picker("Translate to", selection: $targetLanguage) {
                    ForEach(AITargetLanguage.allCases) { language in
                        Text(language.title).tag(language)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 160)
            }
        } else if request.action == .ask {
            VStack(alignment: .leading, spacing: 5) {
                fieldLabel("Your question")
                TextField("Ask about this message or the surrounding conversation…", text: $question, axis: .vertical)
                    .textFieldStyle(.plain)
                    .dmFont(size: 12)
                    .foregroundStyle(palette.textPrimary)
                    .lineLimit(1...4)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
            }
        }
    }

    private var configuration: some View {
        VStack(alignment: .leading, spacing: 8) {
            fieldLabel("Provider & model")
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Provider")
                        .dmFont(size: 10.5, weight: .medium)
                        .foregroundStyle(palette.textTertiary)
                    Picker("Provider", selection: $providerID) {
                        ForEach(readyProviders) { provider in
                            Text(provider.name).tag(provider.id)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Model")
                        .dmFont(size: 10.5, weight: .medium)
                        .foregroundStyle(palette.textTertiary)
                    HStack(spacing: 6) {
                        TextField("Model", text: $model)
                            .textFieldStyle(.plain)
                            .dmFont(size: 12)
                            .foregroundStyle(palette.textPrimary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.surface))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                        if !modelSuggestions.isEmpty {
                            Menu {
                                ForEach(modelSuggestions, id: \.self) { suggestion in
                                    Button(suggestion) { model = suggestion }
                                }
                            } label: {
                                Image(systemName: "chevron.up.chevron.down")
                                    .dmFont(size: 10, weight: .semibold)
                                    .foregroundStyle(palette.textSecondary)
                                    .frame(width: 26, height: 28)
                                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.surface))
                                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()
                            .help("Suggested models")
                        }
                    }
                }
            }
        }
    }

    private var runButton: some View {
        Button {
            run()
        } label: {
            HStack(spacing: 7) {
                if isGenerating {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "sparkles")
                        .dmFont(size: 12, weight: .semibold)
                }
                Text(isGenerating ? "Working…" : "Run \(request.action.title)")
                    .dmFont(size: 12.5, weight: .semibold)
                    .foregroundStyle(palette.onAccent.opacity(canRun || isGenerating ? 1 : 0.6))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(canRun || isGenerating ? palette.accent : palette.textTertiary.opacity(0.25))
            )
        }
        .buttonStyle(.plain)
        .disabled(!canRun && !isGenerating)
        .keyboardShortcut(.return, modifiers: .command)
    }

    @ViewBuilder
    private var resultArea: some View {
        if !result.isEmpty || isGenerating {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    fieldLabel("Result")
                    Spacer()
                    if let usage {
                        Text(usage.summary ?? "")
                            .dmFont(size: 10)
                            .foregroundStyle(palette.textTertiary)
                    }
                }
                if isGenerating && result.isEmpty {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Thinking…")
                            .dmFont(size: 12)
                            .foregroundStyle(palette.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
                } else {
                    TextEditor(text: $result)
                        .font(.system(size: 12.5))
                        .foregroundStyle(palette.textPrimary)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 120, maxHeight: 190)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.accent.opacity(0.45), lineWidth: 1))
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if !result.isEmpty {
                Button(copied ? "Copied" : "Copy Result") { copyResult() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            Spacer()
            Button("Close") { dismiss() }
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title.uppercased())
            .dmFont(size: 10, weight: .bold)
            .tracking(0.6)
            .foregroundStyle(palette.textTertiary)
            .lineLimit(1)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .dmFont(size: 11.5)
                .foregroundStyle(palette.mention)
            Text(message)
                .dmFont(size: 11.5)
                .foregroundStyle(palette.mention)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.mention.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.mention.opacity(0.25), lineWidth: 1))
    }

    private func prepareDefaults() {
        guard providerID.isEmpty else { return }
        let initial = readyProviders.first(where: { $0.id == settings.defaultProviderID }) ?? readyProviders.first
        guard let initial else { return }
        providerID = initial.id
        let saved = settings.config(for: initial).model.trimmingCharacters(in: .whitespacesAndNewlines)
        model = saved.isEmpty ? initial.defaultModel : saved
    }

    private func run() {
        guard !isGenerating else { return }
        guard let definition = currentDefinition, settings.isProviderReady(definition) else {
            errorMessage = "Connect and enable an AI provider in Settings → AI first."
            return
        }
        let trimmedQuestion = question.trimmingCharacters(in: .whitespacesAndNewlines)
        if request.action == .ask && trimmedQuestion.isEmpty {
            errorMessage = "Enter a question for the assistant."
            return
        }
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedModel = trimmedModel.isEmpty ? settings.effectiveModel(for: definition.id) : trimmedModel
        let messages = AIPromptBuilder.messageAssistantMessages(
            action: request.action,
            message: request.messageText,
            author: request.author,
            channel: request.channelName,
            conversation: request.conversation,
            question: request.action == .ask ? trimmedQuestion : nil,
            allowContextSharing: settings.allowContextSharing,
            targetLanguage: targetLanguage
        )
        isGenerating = true
        errorMessage = nil
        usage = nil
        result = ""
        Task { @MainActor in
            defer { isGenerating = false }
            do {
                let response = try await AIClient(settings: settings).complete(
                    providerID: definition.id,
                    model: resolvedModel,
                    messages: messages
                )
                result = response.text
                usage = response.usage
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func copyResult() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(result, forType: .string)
        copied = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            copied = false
        }
    }
}
