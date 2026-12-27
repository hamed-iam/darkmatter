import DarkMatterCore
import SwiftUI

struct SettingsView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var store = store
        Form {
            Section("Account") {
                LabeledContent("Name", value: store.currentUser?.bestName ?? "—")
                LabeledContent("Username", value: store.currentUser.map { "@\($0.username)" } ?? "—")
                LabeledContent("Server", value: store.serverURL?.absoluteString ?? "—")
                LabeledContent("Status", value: store.myStatus.label)
                LabeledContent("Server version", value: store.serverVersion ?? "Unknown")
                LabeledContent("Connection", value: connectionLabel)
            }

            Section("Notifications") {
                Picker("Notify me about", selection: $store.notificationMode) {
                    ForEach(NotificationMode.allCases, id: \.self) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                Text("Notifications are suppressed for the channel you are actively viewing, muted channels, and while your status is Do Not Disturb.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                HStack {
                    Button("Refresh Now") {
                        Task { await store.refreshAll(initial: false) }
                    }
                    Button("Mark All as Read") {
                        Task { await store.markAllRead() }
                    }
                    Spacer()
                    Button("Sign Out", role: .destructive) {
                        dismiss()
                        Task { await store.signOut() }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 430)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
    }

    private var connectionLabel: String {
        switch store.connectionState {
        case .connected: return "Connected"
        case .connecting: return "Connecting…"
        case .reconnecting(let attempt): return "Reconnecting (attempt \(attempt))"
        case .disconnected: return "Offline"
        }
    }
}
