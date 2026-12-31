import AppKit
import DarkMatterCore
import SwiftUI

extension Notification.Name {
    static let dmShowQuickSwitcher = Notification.Name("com.darkmatter.showQuickSwitcher")
    static let dmFocusComposer = Notification.Name("com.darkmatter.focusComposer")
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MacNotificationService.shared.configure()
        // When launched as a bare executable (`swift run`), promote to a regular app so it
        // appears in the Dock and can receive keyboard focus.
        if Bundle.main.bundleURL.pathExtension != "app" {
            NSApp.setActivationPolicy(.regular)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct DarkMatterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var store: ChatStore
    @StateObject private var updates = UpdateManager()
    @StateObject private var aiSettings = AISettingsStore()
    @StateObject private var aiBots = AIBotStore()
    @StateObject private var integrations = IntegrationsStore()

    init() {
        AppearanceStorage.migrateIfNeeded()
        let store = ChatStore(
            cache: FileChatCache(),
            sessionStore: FileSessionStore(),
            notifications: MacNotificationService.shared
        )
        _store = State(initialValue: store)
    }

    var body: some Scene {
        WindowGroup("Dark Matter") {
            ThemeScope {
                RootView()
                    .environment(store)
                    .environmentObject(updates)
                    .environmentObject(aiSettings)
                    .environmentObject(aiBots)
                    .environmentObject(integrations)
                    .task {
                        await store.start()
                    }
                    .onChange(of: scenePhase) { _, phase in
                        store.setAppActive(phase == .active)
                    }
                    .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                        Task { await store.persistCache() }
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .dmOpenChannel)) { note in
                        guard let channelID = note.object as? String else { return }
                        Task { await store.selectChannel(channelID) }
                    }
            }
        }
        .defaultSize(width: 1180, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .toolbar) {
                Button("Quick Switcher…") {
                    NotificationCenter.default.post(name: .dmShowQuickSwitcher, object: nil)
                }
                .keyboardShortcut("k", modifiers: .command)
                Button("Mark All as Read") {
                    Task { await store.markAllRead() }
                }
                .keyboardShortcut("a", modifiers: [.command, .shift])
                Divider()
                Button("Refresh") {
                    Task { await store.refreshAll(initial: false) }
                }
                .keyboardShortcut("r", modifiers: .command)
                Button("Check for Updates…") {
                    Task { await updates.checkForUpdates(manual: true) }
                }
            }
        }

        Settings {
            ThemeScope {
                SettingsView()
                    .environment(store)
                    .environmentObject(updates)
                    .environmentObject(aiSettings)
                    .environmentObject(aiBots)
                    .environmentObject(integrations)
            }
        }
    }
}
