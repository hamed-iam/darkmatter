import Foundation

/// A platform-neutral notification request produced after `NotificationPolicy` approves a message.
public struct LocalNotification: Sendable, Equatable, Identifiable {
    public var id: String
    public var postId: String
    public var channelId: String
    public var teamId: String
    public var title: String
    public var body: String
    public var reason: NotificationDecision.Reason?
    public var createdAt: Int64
    public var playsSound: Bool

    public init(
        id: String,
        postId: String,
        channelId: String,
        teamId: String,
        title: String,
        body: String,
        reason: NotificationDecision.Reason? = nil,
        createdAt: Int64 = 0,
        playsSound: Bool = true
    ) {
        self.id = id
        self.postId = postId
        self.channelId = channelId
        self.teamId = teamId
        self.title = title
        self.body = body
        self.reason = reason
        self.createdAt = createdAt
        self.playsSound = playsSound
    }
}

/// Platform bridge that turns a `LocalNotification` into an OS notification.
/// The macOS app backs this with UserNotifications; tests and the CLI use `NoopNotificationService`.
public protocol NotificationService: Sendable {
    func deliver(_ notification: LocalNotification) async
    func removeNotifications(channelId: String) async
}

public extension NotificationService {
    func removeNotifications(channelId: String) async {}
}

public actor NoopNotificationService: NotificationService {
    public private(set) var delivered: [LocalNotification] = []

    public init() {}

    public func deliver(_ notification: LocalNotification) async {
        delivered.append(notification)
    }

    public func removeNotifications(channelId: String) async {
        delivered.removeAll { $0.channelId == channelId }
    }

    public func allDelivered() -> [LocalNotification] { delivered }
}
