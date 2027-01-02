import Foundation
import SlimCityCore

/// The local notifications (R26, town R11).
public enum NotificationKind: String, Codable, Sendable, CaseIterable {
    case buildReady
    case foodShort
    /// A city sent a Dock offer.
    case dockOffer
    /// A Dock contract settled, or is held waiting for its city.
    case contractEnded
}

/// Sends local notifications. The live one uses `UserNotifications`; tests use a
/// fake.
public protocol NotificationService: Sendable {
    /// Asks for permission. Called once, from the drawer after the first scaffold
    /// (R16.8). Returns whether it was granted.
    func requestPermission() async -> Bool
    func schedule(_ kind: NotificationKind) async
}

/// The send rule, kept pure so it can be tested headlessly: at most
/// `perDay` of each kind per day, and none while the app is open, because the
/// event shows in-app then (R26).
public struct NotificationLimiter: Equatable, Codable, Sendable {
    public private(set) var day: DayKey?
    public private(set) var sentToday: [NotificationKind: Int]

    public init(day: DayKey? = nil, sentToday: [NotificationKind: Int] = [:]) {
        self.day = day
        self.sentToday = sentToday
    }

    /// True if one may be sent now. Does not record it; call `recordSent`.
    public func shouldSend(
        _ kind: NotificationKind, now: Date, calendar: Calendar, appActive: Bool, perDay: Int
    ) -> Bool {
        guard !appActive, perDay > 0 else { return false }
        let today = DayKey(date: now, calendar: calendar)
        let count = day == today ? (sentToday[kind] ?? 0) : 0
        return count < perDay
    }

    public mutating func recordSent(_ kind: NotificationKind, now: Date, calendar: Calendar) {
        let today = DayKey(date: now, calendar: calendar)
        if day != today {
            day = today
            sentToday = [:]
        }
        sentToday[kind, default: 0] += 1
    }
}

public enum NotificationPlanner {
    /// Which notifications a finished sync calls for: a build that became ready,
    /// food that ran short, and what the Dock reports (a city offer, a contract that
    /// ended or is pending). Each kind once; the limiter applies the per-day rule.
    public static func kinds(for report: SyncReport) -> [NotificationKind] {
        var kinds: [NotificationKind] = []
        if !report.readyIDs.isEmpty { kinds.append(.buildReady) }
        if report.foodReport.shortage { kinds.append(.foodShort) }
        for notice in report.dockNotices {
            let kind: NotificationKind
            switch notice {
            case .offerArrived: kind = .dockOffer
            case .contractEnded, .contractWaiting: kind = .contractEnded
            }
            if !kinds.contains(kind) { kinds.append(kind) }
        }
        return kinds
    }
}
