import AppKit
import DarkMatterCore
import Foundation
import UserNotifications

extension Notification.Name {
    /// Posted when the user clicks a delivered notification. `object` is the channel id string.
    static let dmOpenChannel = Notification.Name("com.darkmatter.openChannel")
}

/// Bridges the platform-neutral `NotificationService` to `UNUserNotificationCenter`.
///
/// When the executable is not running from an `.app` bundle (for example during `swift run`),
/// the notification centre is unavailable, so delivery silently degrades to a no-op.
final class MacNotificationService: NSObject, NotificationService, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = MacNotificationService()

    private let lock = NSLock()
    private var isConfigured = false
    private var authorizationRequested = false

    var isAvailable: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    /// Current macOS notification permission for this app.
    func permissionStatus() async -> UNAuthorizationStatus {
        guard isAvailable else { return .denied }
        configure()
        return await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Explicitly asks macOS for notification permission from Settings.
    @discardableResult
    func requestPermission() async -> Bool {
        guard isAvailable else { return false }
        configure()
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        if granted { authorizationRequested = true }
        return granted
    }

    func configure() {
        guard isAvailable else { return }
        lock.lock()
        defer { lock.unlock() }
        guard !isConfigured else { return }
        isConfigured = true
        UNUserNotificationCenter.current().delegate = self
    }

    func deliver(_ notification: LocalNotification) async {
        guard isAvailable else { return }
        configure()
        let center = UNUserNotificationCenter.current()
        let settings: UNNotificationSettings
        if authorizationRequested {
            settings = await center.notificationSettings()
        } else {
            authorizationRequested = true
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
            settings = await center.notificationSettings()
        }
        let status = settings.authorizationStatus
        guard status == .authorized || status == .provisional else { return }

        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        content.sound = notification.playsSound ? .default : nil
        content.threadIdentifier = notification.channelId
        content.userInfo = [
            "channel_id": notification.channelId,
            "post_id": notification.postId,
            "team_id": notification.teamId,
        ]
        let request = UNNotificationRequest(identifier: notification.id, content: content, trigger: nil)
        try? await center.add(request)
    }

    func removeNotifications(channelId: String) async {
        guard isAvailable else { return }
        let center = UNUserNotificationCenter.current()
        let delivered = await center.deliveredNotifications()
        let identifiers = delivered.filter { $0.request.content.threadIdentifier == channelId }.map(\.request.identifier)
        if !identifiers.isEmpty {
            center.removeDeliveredNotifications(withIdentifiers: identifiers)
        }
        let pending = await center.pendingNotificationRequests()
        let pendingIDs = pending.filter { $0.content.threadIdentifier == channelId }.map(\.identifier)
        if !pendingIDs.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: pendingIDs)
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let hasSound = notification.request.content.sound != nil
        completionHandler(hasSound ? [.banner, .sound] : [.banner])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        if let channelID = info["channel_id"] as? String, !channelID.isEmpty {
            DispatchQueue.main.async {
                NSApp.activate(ignoringOtherApps: true)
                NotificationCenter.default.post(name: .dmOpenChannel, object: channelID)
            }
        }
        completionHandler()
    }
}
