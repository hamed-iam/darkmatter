import DarkMatterCore
import SwiftUI

struct SearchView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette
    @State private var terms = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search messages in this team…", text: $terms)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                    .focused($focused)
                    .onSubmit { runSearch() }
                if store.isSearching {
                    ProgressView().controlSize(.small)
                }
                if !terms.isEmpty {
                    Button {
                        terms = ""
                        store.clearSearch()
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(palette.headerBackground)
            Rectangle().fill(palette.separator).frame(height: 1)

            if store.searchQuery.isEmpty {
                placeholder("Search your team’s message history", symbol: "text.magnifyingglass")
            } else if store.isSearching && store.searchResults.isEmpty {
                placeholder("Searching…", symbol: "hourglass")
            } else if store.searchResults.isEmpty {
                placeholder("No messages found for “\(store.searchQuery)”", symbol: "magnifyingglass")
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        Text("\(store.searchResults.count) result\(store.searchResults.count == 1 ? "" : "s")")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 16)
                            .padding(.top, 10)
                            .padding(.bottom, 4)
                        ForEach(store.searchResults) { post in
                            resultRow(post)
                            Rectangle().fill(palette.separator).frame(height: 1).padding(.leading, 16)
                        }
                    }
                }
            }
        }
        .frame(width: 640, height: 540)
        .background(palette.chatBackground)
        .onAppear {
            terms = store.searchQuery
            focused = true
        }
    }

    private func placeholder(_ text: String, symbol: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(.tertiary)
            Text(text)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    private func resultRow(_ post: Post) -> some View {
        Button {
            open(post)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                AvatarView(name: store.displayName(for: post.userId), seed: post.userId, size: 30)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(store.displayName(for: post.userId))
                            .font(.system(size: 13, weight: .semibold))
                        if let channel = store.channel(id: post.channelId) {
                            Text(channel.isDirectOrGroup ? store.displayName(for: channel) : "#\(channel.name)")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(DMTime.relative(post.createAt))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)
                    }
                    Text(EmojiCatalog.replacingShortcodes(in: MessageText.plainText(from: post.message, maxLength: 240)))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.primary)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    if post.isReply {
                        Label("Reply in thread", systemImage: "arrow.turn.down.right")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func runSearch() {
        let query = terms
        Task { await store.search(terms: query) }
    }

    private func open(_ post: Post) {
        dismiss()
        Task {
            await store.selectChannel(post.channelId)
            if post.isReply {
                await store.openThread(rootId: post.rootId)
            }
        }
    }
}
