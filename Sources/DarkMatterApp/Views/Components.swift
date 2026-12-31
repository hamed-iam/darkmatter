import DarkMatterCore
import SwiftUI

/// Circular initials avatar with an optional presence dot.
struct AvatarView: View {
    let name: String
    let seed: String
    var status: PresenceStatus? = nil
    var size: CGFloat = 36
    /// Colour behind the presence ring; defaults to the palette window background.
    var ringColor: Color? = nil

    @Environment(\.palette) private var palette

    private var initials: String {
        let parts = name.split(whereSeparator: { $0 == " " || $0 == "." || $0 == "-" || $0 == "_" }).prefix(2)
        let letters = parts.compactMap(\.first).map(String.init).joined()
        return letters.isEmpty ? "?" : letters.uppercased()
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Circle()
                .fill(Color.avatar(for: seed))
                .frame(width: size, height: size)
                .overlay(
                    Text(initials)
                        .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                )
            if let status {
                let dot = max(9, size * 0.3)
                StatusDot(status: status, size: dot, ringColor: ringColor)
                    .background(
                        Circle()
                            .fill(ringColor ?? palette.windowBackground)
                            .frame(width: dot + 3, height: dot + 3)
                    )
                    .offset(x: 1, y: 1)
            }
        }
    }
}

struct StatusDot: View {
    let status: PresenceStatus
    var size: CGFloat = 9
    var ringColor: Color? = nil

    @Environment(\.palette) private var palette

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .overlay(
                Group {
                    if status == .dnd {
                        RoundedRectangle(cornerRadius: 1)
                            .fill(Color.white)
                            .frame(width: size * 0.55, height: size * 0.16)
                    } else if status == .away {
                        Circle()
                            .trim(from: 0.0, to: 0.25)
                            .stroke(ringColor ?? palette.windowBackground, lineWidth: size * 0.16)
                    }
                }
            )
            .accessibilityLabel(status.label)
    }

    private var color: Color {
        switch status {
        case .online: return palette.online
        case .away: return palette.away
        case .dnd: return palette.dnd
        case .offline: return palette.textTertiary.opacity(0.6)
        }
    }
}

struct UnreadBadge: View {
    let count: Int
    @Environment(\.palette) private var palette

    var body: some View {
        if count > 0 {
            Text(count > 99 ? "99+" : "\(count)")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(palette.mentionText)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(Capsule().fill(palette.mention))
                .accessibilityLabel("\(count) unread mentions")
        }
    }
}

/// Simple wrapping layout used for reaction chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, maxWidth), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

struct ChannelIcon: View {
    @Environment(\.palette) private var palette
    let channel: Channel
    let currentUserID: String?

    var body: some View {
        if channel.isDirect, let other = channel.otherParticipantIDs(currentUserID: currentUserID ?? "").first {
            Image(systemName: "person.fill")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(palette.textSecondary)
                .frame(width: 16)
        } else {
            Image(systemName: channel.symbolName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.textSecondary)
                .frame(width: 16)
        }
    }
}
