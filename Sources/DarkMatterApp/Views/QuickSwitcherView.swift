import DarkMatterCore
import SwiftUI

/// ⌘K command palette for jumping between channels and conversations.
struct QuickSwitcherView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.palette) private var palette
    @Binding var isPresented: Bool
    @State private var query = ""
    @FocusState private var focused: Bool

    private var matches: [Channel] {
        let teamID = store.selectedTeamID ?? ""
        let all = store.sortedChannels(for: teamID)
        let trimmed = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !trimmed.isEmpty else { return Array(all.prefix(40)) }
        return all.filter { channel in
            let name = store.displayName(for: channel).lowercased()
            return name.contains(trimmed) || channel.name.lowercased().contains(trimmed)
        }
        .prefix(40)
        .map { $0 }
    }

    var body: some View {
        ZStack {
            palette.scrim
                .ignoresSafeArea()
                .onTapGesture { isPresented = false }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(palette.accent)
                    TextField("Jump to a channel or conversation…", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 17))
                        .focused($focused)
                        .onSubmit { if let first = matches.first { open(first) } }
                    Text("esc")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 4).fill(palette.hoverFill))
                        .onTapGesture { isPresented = false }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)

                Rectangle().fill(palette.separator).frame(height: 1)

                ScrollView {
                    LazyVStack(spacing: 2) {
                        if matches.isEmpty {
                            Text("No matching channels")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 28)
                        } else {
                            ForEach(Array(matches.enumerated()), id: \.element.id) { index, channel in
                                row(channel, isFirst: index == 0)
                            }
                        }
                    }
                    .padding(8)
                }
                .frame(maxHeight: 380)
            }
            .frame(width: 500)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(palette.panelBackground)
                    .shadow(color: palette.shadow, radius: 30, y: 10)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(palette.border, lineWidth: 1)
            )
            .offset(y: -60)
        }
        .onAppear { focused = true }
        .onExitCommand { isPresented = false }
    }

    private func row(_ channel: Channel, isFirst: Bool) -> some View {
        Button {
            open(channel)
        } label: {
            HStack(spacing: 10) {
                ChannelIcon(channel: channel, currentUserID: store.currentUserID)
                VStack(alignment: .leading, spacing: 1) {
                    Text(store.displayName(for: channel))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if !channel.isDirectOrGroup && channel.purposeNonEmpty {
                        Text(MessageText.plainText(from: channel.purpose, maxLength: 80))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
                Text(channel.kindLabel)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                if store.unreadCount(for: channel.id) > 0 {
                    UnreadBadge(count: store.mentionCount(for: channel.id) > 0 ? store.mentionCount(for: channel.id) : store.unreadCount(for: channel.id))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isFirst && !query.isEmpty ? palette.accentSoft : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }

    private func open(_ channel: Channel) {
        isPresented = false
        Task { await store.selectChannel(channel.id) }
    }
}

private extension Channel {
    var purposeNonEmpty: Bool { !purpose.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}
