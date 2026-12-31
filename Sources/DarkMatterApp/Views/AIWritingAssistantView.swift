import AppKit
import DarkMatterCore
import SwiftUI

/// Writing assistant presented from the composer. Suggestions are always shown for review and
/// never replace the draft until the user explicitly applies them.
struct AIWritingAssistantView: View {
    @EnvironmentObject private var settings: AISettingsStore
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    let sourceText: String
    let onApply: (String) -> Void

    @State private var providerID = ""
    @State private var model = ""
    @State private var action: AIWritingAction = .improve
    @State private var tone: AITone = .friendly
    @State private var targetLanguage: AITargetLanguage = .english
    @State private var customInstruction = ""
    @State private var suggestion = ""
    @State private var isGenerating = false
    @State private var errorMessage: String?
    @State private var usage: AIUsage?
    @State private var copied = false

    private var readyProviders: [AIProviderDefinition] { settings.readyProviders }
    private var currentDefinition: AIProviderDefinition? {
        settings.definition(for: providerID) ?? readyProviders.first
    }
    private var availableActions: [AIWritingAction] {
        AIWritingAction.allCases.filter { settings.isWritingActionEnabled($0) }
    }
    private var modelSuggestions: [String] {
        currentDefinition?.suggestedModels ?? []
    }
    private var canGenerate: Bool {
        !sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !isGenerating
            && currentDefinition.map { settings.isProviderReady($0) } == true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider().overlay(palette.separator)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    sourcePreview
                    if readyProviders.isEmpty {
                        SettingsNotice(text: "Connect and enable an AI provider in Settings → AI to use writing assistance.")
                    } else {
                        actionPicker
                        actionParameters
                        configuration
                        generateButton
                    }
                    if let errorMessage {
                        errorBanner(errorMessage)
                    }
                    suggestionArea
                }
                .padding(18)
            }
            Divider().overlay(palette.separator)
            footer
        }
        .frame(width: 470, height: 610)
        .background(palette.threadBackground)
        .preferredColorScheme(palette.preferredColorScheme)
        .onAppear(perform: prepareDefaults)
        .onChange(of: providerID) { _, newValue in
            guard !newValue.isEmpty else { return }
            let saved = settings.config(for: newValue).model.trimmingCharacters(in: .whitespacesAndNewlines)
            model = saved.isEmpty ? (settings.definition(for: newValue)?.defaultModel ?? "") : saved
            suggestion = ""
            usage = nil
            errorMessage = nil
        }
        .onChange(of: action) { _, _ in
            suggestion = ""
            usage = nil
            errorMessage = nil
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .dmFont(size: 15, weight: .semibold)
                .foregroundStyle(palette.accentText)
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(palette.accentSoft))
            VStack(alignment: .leading, spacing: 1) {
                Text("AI writing assistant")
                    .dmFont(size: 15.5, weight: .bold)
                    .foregroundStyle(palette.textPrimary)
                Text("Review and edit the suggestion before it touches your draft.")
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
            fieldLabel("Draft")
            Text(sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Write a message first, then ask the assistant for help." : sourceText)
                .dmFont(size: 12)
                .foregroundStyle(sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? palette.textTertiary : palette.textPrimary)
                .lineLimit(4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.border, lineWidth: 1))
        }
    }

    @ViewBuilder
    private var actionPicker: some View {
        VStack(alignment: .leading, spacing: 7) {
            fieldLabel("Action")
            if availableActions.isEmpty {
                SettingsNotice(text: "All writing actions are disabled in Settings → AI.")
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    ForEach(availableActions) { item in
                        Button {
                            action = item
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: item.symbolName)
                                    .dmFont(size: 11)
                                    .frame(width: 14)
                                Text(item.title)
                                    .dmFont(size: 11.5, weight: .medium)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .foregroundStyle(action == item ? palette.onAccent : palette.textPrimary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(action == item ? palette.accent : palette.surface)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(action == item ? Color.clear : palette.border, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(action == item ? [.isSelected] : [])
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var actionParameters: some View {
        if action == .tone {
            VStack(alignment: .leading, spacing: 5) {
                fieldLabel("Tone")
                Picker("Tone", selection: $tone) {
                    ForEach(AITone.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }
        } else if action == .translate {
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
        } else if action == .custom {
            VStack(alignment: .leading, spacing: 5) {
                fieldLabel("Custom instructions")
                TextField("e.g. Make this sound warmer and more confident", text: $customInstruction, axis: .vertical)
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

    private var generateButton: some View {
        Button {
            generate()
        } label: {
            HStack(spacing: 7) {
                if isGenerating {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "wand.and.stars")
                        .dmFont(size: 12, weight: .semibold)
                }
                Text(isGenerating ? "Generating suggestion…" : "Generate suggestion")
                    .dmFont(size: 12.5, weight: .semibold)
                    .foregroundStyle(palette.onAccent.opacity(canGenerate || isGenerating ? 1 : 0.6))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(canGenerate || isGenerating ? palette.accent : palette.textTertiary.opacity(0.25))
            )
        }
        .buttonStyle(.plain)
        .disabled(!canGenerate && !isGenerating)
        .keyboardShortcut(.return, modifiers: .command)
    }

    @ViewBuilder
    private var suggestionArea: some View {
        if !suggestion.isEmpty || isGenerating {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    fieldLabel("Suggestion")
                    Spacer()
                    if let usage {
                        Text(usage.summary ?? "")
                            .dmFont(size: 10)
                            .foregroundStyle(palette.textTertiary)
                    }
                }
                if isGenerating && suggestion.isEmpty {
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
                    TextEditor(text: $suggestion)
                        .font(.system(size: 12.5))
                        .foregroundStyle(palette.textPrimary)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 104, maxHeight: 168)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(palette.surface))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.accent.opacity(0.45), lineWidth: 1))
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if !suggestion.isEmpty {
                Button(copied ? "Copied" : "Copy") { copySuggestion() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            Spacer()
            Button("Dismiss") { dismiss() }
                .buttonStyle(.bordered)
                .controlSize(.small)
            Button("Apply to Draft") {
                let result = suggestion.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !result.isEmpty else { return }
                onApply(result)
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .tint(palette.accent)
            .foregroundStyle(palette.onAccent)
            .disabled(suggestion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .help("Replace the draft with the edited suggestion")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title.uppercased())
            .dmFont(size: 10, weight: .bold)
            .tracking(0.6)
            .foregroundStyle(palette.textTertiary)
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

    private func generate() {
        guard !isGenerating else { return }
        guard let definition = currentDefinition, settings.isProviderReady(definition) else {
            errorMessage = "Connect and enable an AI provider in Settings → AI first."
            return
        }
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedModel = trimmedModel.isEmpty ? settings.effectiveModel(for: definition.id) : trimmedModel
        let messages = AIPromptBuilder.writingAssistantMessages(
            text: sourceText,
            action: action,
            tone: tone,
            targetLanguage: targetLanguage,
            customInstruction: customInstruction
        )
        isGenerating = true
        errorMessage = nil
        usage = nil
        suggestion = ""
        Task { @MainActor in
            defer { isGenerating = false }
            do {
                let result = try await AIClient(settings: settings).complete(
                    providerID: definition.id,
                    model: resolvedModel,
                    messages: messages
                )
                suggestion = result.text
                usage = result.usage
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func copySuggestion() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(suggestion, forType: .string)
        copied = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            copied = false
        }
    }
}
