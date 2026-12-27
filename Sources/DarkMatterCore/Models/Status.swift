import Foundation

public enum PresenceStatus: String, Codable, Sendable, Hashable, CaseIterable {
    case online
    case away
    case dnd
    case offline

    public init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
        self = PresenceStatus(rawValue: raw.lowercased()) ?? .offline
    }

    public var label: String {
        switch self {
        case .online: return "Online"
        case .away: return "Away"
        case .dnd: return "Do Not Disturb"
        case .offline: return "Offline"
        }
    }

    public var symbolName: String {
        switch self {
        case .online: return "checkmark.circle.fill"
        case .away: return "clock.fill"
        case .dnd: return "minus.circle.fill"
        case .offline: return "moon.fill"
        }
    }
}

public struct UserStatus: Codable, Hashable, Sendable {
    public var userId: String
    public var status: PresenceStatus
    public var manual: Bool
    public var lastActivityAt: Int64
    public var activeChannel: String
    public var dndEndTime: Int64

    public init(userId: String, status: PresenceStatus, manual: Bool = false, lastActivityAt: Int64 = 0, activeChannel: String = "", dndEndTime: Int64 = 0) {
        self.userId = userId
        self.status = status
        self.manual = manual
        self.lastActivityAt = lastActivityAt
        self.activeChannel = activeChannel
        self.dndEndTime = dndEndTime
    }

    enum CodingKeys: String, CodingKey {
        case status, manual
        case userId = "user_id"
        case lastActivityAt = "last_activity_at"
        case activeChannel = "active_channel"
        case dndEndTime = "dnd_end_time"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userId = c.decodeString(.userId)
        status = c.decodeLenient(PresenceStatus.self, forKey: .status) ?? .offline
        manual = c.decodeLenient(Bool.self, forKey: .manual) ?? false
        lastActivityAt = c.decodeLenient(Int64.self, forKey: .lastActivityAt) ?? 0
        activeChannel = c.decodeLenient(String.self, forKey: .activeChannel) ?? ""
        dndEndTime = c.decodeLenient(Int64.self, forKey: .dndEndTime) ?? 0
    }
}
