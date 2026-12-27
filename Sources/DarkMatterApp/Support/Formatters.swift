import DarkMatterCore
import SwiftUI

enum DMTheme {
    static let accent = Color(red: 0.36, green: 0.42, blue: 0.98)
    static let sidebarWidth: CGFloat = 264
    static let threadWidth: CGFloat = 380
    static let mention = Color(red: 0.88, green: 0.24, blue: 0.32)
}

enum DMTime {
    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()

    static func time(_ milliseconds: Int64) -> String {
        timeFormatter.string(from: Date(timeIntervalSince1970: Double(milliseconds) / 1000))
    }

    static func day(_ milliseconds: Int64) -> String {
        let date = Date(timeIntervalSince1970: Double(milliseconds) / 1000)
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        return dayFormatter.string(from: date)
    }

    static func relative(_ milliseconds: Int64) -> String {
        guard milliseconds > 0 else { return "" }
        let date = Date(timeIntervalSince1970: Double(milliseconds) / 1000)
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

extension Color {
    /// Deterministic, pleasant avatar colour derived from a user id.
    static func avatar(for seed: String) -> Color {
        let hash = seed.utf8.reduce(UInt32(2166136261)) { ($0 ^ UInt32($1)) &* 16777619 }
        let hue = Double(hash % 360) / 360.0
        return Color(hue: hue, saturation: 0.52, brightness: 0.72)
    }
}

extension User {
    var bestName: String { displayName.isEmpty ? username : displayName }
}

extension Channel {
    var symbolName: String {
        switch type {
        case .direct: return "person.fill"
        case .group: return "person.2.fill"
        case .privateChannel: return "lock.fill"
        case .open: return "number"
        }
    }

    var kindLabel: String {
        switch type {
        case .direct: return "Direct message"
        case .group: return "Group message"
        case .privateChannel: return "Private channel"
        case .open: return "Public channel"
        }
    }
}
