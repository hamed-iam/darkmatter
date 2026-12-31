import Foundation

public enum NotificationMode: String, Codable, CaseIterable, Sendable {
    case mentionsAndDirectMessages
    case allMessages
    case off

    public var label: String {
        switch self {
        case .mentionsAndDirectMessages: return "Mentions & direct messages"
        case .allMessages: return "All messages"
        case .off: return "Off"
        }
    }
}

public struct NotificationDecision: Equatable, Sendable {
    public enum Reason: Equatable, Sendable {
        case directMessage
        case mention
        case channelWideMention
        case keyword(String)
        case threadReply
        case allMessages
    }

    public enum Suppression: Equatable, Sendable {
        case disabled
        case ownPost
        case mutedChannel
        case viewingChannel
        case doNotDisturb
        case notMentioned
    }

    public enum Outcome: Equatable, Sendable {
        case notify(Reason)
        case suppress(Suppression)
    }

    public var outcome: Outcome

    public init(outcome: Outcome) {
        self.outcome = outcome
    }

    public var shouldNotify: Bool {
        if case .notify = outcome { return true }
        return false
    }

    public var reason: Reason? {
        if case .notify(let reason) = outcome { return reason }
        return nil
    }

    public static func notify(_ reason: Reason) -> NotificationDecision { NotificationDecision(outcome: .notify(reason)) }
    public static func suppress(_ reason: Suppression) -> NotificationDecision { NotificationDecision(outcome: .suppress(reason)) }
}

/// Pure decision function for desktop notifications. Kept free of UserNotifications so it is fully testable.
public struct NotificationPolicy: Sendable, Equatable {
    public var mode: NotificationMode
    public var isAppActive: Bool
    public var selectedChannelID: String?
    public var currentUserID: String
    public var currentUsername: String
    public var mutedChannelIDs: Set<String>
    public var isDoNotDisturb: Bool
    /// Client-side keyword highlights that trigger a notification like a mention.
    public var keywords: [String]

    public init(
        mode: NotificationMode,
        isAppActive: Bool,
        selectedChannelID: String?,
        currentUserID: String,
        currentUsername: String,
        mutedChannelIDs: Set<String>,
        isDoNotDisturb: Bool = false,
        keywords: [String] = []
    ) {
        self.mode = mode
        self.isAppActive = isAppActive
        self.selectedChannelID = selectedChannelID
        self.currentUserID = currentUserID
        self.currentUsername = currentUsername
        self.mutedChannelIDs = mutedChannelIDs
        self.isDoNotDisturb = isDoNotDisturb
        self.keywords = keywords
    }

    /// - Parameters:
    ///   - event: The realtime `posted` event.
    ///   - channel: Known channel metadata when available (nil for a channel we haven't loaded yet).
    ///   - threadRootAuthorID: Author of the thread root when the post is a reply and we know it.
    public func decision(for event: PostedEvent, channel: Channel?, threadRootAuthorID: String? = nil) -> NotificationDecision {
        let post = event.post

        if mode == .off { return .suppress(.disabled) }
        if post.userId == currentUserID { return .suppress(.ownPost) }
        if mutedChannelIDs.contains(event.channelId) { return .suppress(.mutedChannel) }
        if isAppActive, selectedChannelID == event.channelId { return .suppress(.viewingChannel) }

        let parsed = MentionParser.mentions(in: post.message)
        let mentionedByID = event.mentions.contains(currentUserID)
        let mentionedByName = parsed.contains(currentUsername.lowercased())
        let channelWide = !parsed.isDisjoint(with: MentionParser.channelWideMentions)
        let isDM = channel?.isDirect ?? (event.channelType == ChannelType.direct.rawValue)
        let isGroup = channel?.isGroup ?? (event.channelType == ChannelType.group.rawValue)

        // Explicit mentions pierce Do Not Disturb only for direct mentions? No: DND suppresses all desktop alerts.
        if isDoNotDisturb, !(mentionedByID || mentionedByName) { return .suppress(.doNotDisturb) }

        if mentionedByID || mentionedByName { return .notify(.mention) }
        if channelWide { return .notify(.channelWideMention) }
        let message = post.message.lowercased()
        if let keyword = keywords.first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && message.contains($0.lowercased()) }) {
            return .notify(.keyword(keyword))
        }
        if isDM { return .notify(.directMessage) }
        if post.isReply {
            if threadRootAuthorID == currentUserID { return .notify(.threadReply) }
            return .suppress(.notMentioned)
        }
        if isGroup && mode == .mentionsAndDirectMessages {
            return .suppress(.notMentioned)
        }
        if mode == .allMessages { return .notify(.allMessages) }
        return .suppress(.notMentioned)
    }
}
