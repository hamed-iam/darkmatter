import DarkMatterCore
import SwiftUI

/// Compact, searchable emoji picker used by the rich message composer.
struct EmojiPickerView: View {
    @Environment(\.palette) private var palette
    let onPick: (String) -> Void

    @State private var query = ""

    private let columns = [GridItem(.adaptive(minimum: 30), spacing: 4)]

    private var entries: [(name: String, glyph: String)] {
        let all = EmojiCatalog.names
            .map { (name: $0.key, glyph: $0.value) }
            .sorted { $0.name < $1.name }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return all }
        return all.filter { $0.name.lowercased().contains(trimmed) || $0.glyph.contains(query) }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .dmFont(size: 11, weight: .medium)
                    .foregroundStyle(palette.textTertiary)
                TextField("Search emoji", text: $query)
                    .textFieldStyle(.plain)
                    .dmFont(size: 12.5)
                    .foregroundStyle(palette.textPrimary)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .dmFont(size: 11)
                            .foregroundStyle(palette.textTertiary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear search")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(palette.border, lineWidth: 1))

            if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                HStack(spacing: 4) {
                    ForEach(EmojiCatalog.quickReactions, id: \.self) { name in
                        if let glyph = EmojiCatalog.emoji(for: name) {
                            Button {
                                onPick(":\(name):")
                            } label: {
                                Text(glyph)
                                    .font(.system(size: 18))
                                    .frame(width: 30, height: 30)
                                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(palette.hoverFill))
                            }
                            .buttonStyle(.plain)
                            .help(":\(name):")
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if entries.isEmpty {
                Text("No emoji found")
                    .dmFont(size: 11.5)
                    .foregroundStyle(palette.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 4) {
                        ForEach(entries, id: \.name) { entry in
                            Button {
                                onPick(":\(entry.name):")
                            } label: {
                                Text(entry.glyph)
                                    .font(.system(size: 20))
                                    .frame(width: 28, height: 28)
                            }
                            .buttonStyle(.plain)
                            .help(":\(entry.name):")
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(height: 230)
            }
        }
        .padding(12)
        .frame(width: 330)
        .background(palette.panelBackground)
    }
}

/// Compact, searchable emoji grid for adding a reaction to a message.
struct ReactionPickerView: View {
    @Environment(\.palette) private var palette
    let onPick: (String) -> Void

    @State private var query = ""

    private let columns = [GridItem(.adaptive(minimum: 30), spacing: 4)]

    private var entries: [(name: String, glyph: String)] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.isEmpty {
            return EmojiCatalog.reactionChoices.compactMap { name in
                guard let glyph = EmojiCatalog.emoji(for: name) else { return nil }
                return (name, glyph)
            }
        }
        var seenGlyphs = Set<String>()
        return EmojiCatalog.names
            .map { (name: $0.key, glyph: $0.value) }
            .sorted { $0.name < $1.name }
            .filter { entry in
                let matches = entry.name.lowercased().contains(trimmed) || entry.glyph.contains(query)
                return matches && seenGlyphs.insert(entry.glyph).inserted
            }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .dmFont(size: 11, weight: .medium)
                    .foregroundStyle(palette.textTertiary)
                TextField("Search emoji", text: $query)
                    .textFieldStyle(.plain)
                    .dmFont(size: 12.5)
                    .foregroundStyle(palette.textPrimary)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .dmFont(size: 11)
                            .foregroundStyle(palette.textTertiary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear search")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(palette.border, lineWidth: 1))

            if entries.isEmpty {
                Text("No emoji found")
                    .dmFont(size: 11.5)
                    .foregroundStyle(palette.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 4) {
                        ForEach(entries, id: \.name) { entry in
                            Button {
                                onPick(entry.name)
                            } label: {
                                Text(entry.glyph)
                                    .font(.system(size: 20))
                                    .frame(width: 28, height: 28)
                            }
                            .buttonStyle(.plain)
                            .help(":\(entry.name):")
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(height: 230)
            }
        }
        .padding(12)
        .frame(width: 320)
        .background(palette.panelBackground)
    }
}
