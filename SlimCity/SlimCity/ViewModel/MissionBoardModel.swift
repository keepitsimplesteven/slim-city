import Foundation
import Observation
import SlimCityCore
import SlimCityPersistence

/// One card on the Mission board (R3.15).
public struct MissionCard: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    /// "Easy", "Medium" or "Hard".
    public let tierTag: String
    /// One line on what counts, such as "Walk the town walls".
    public let blurb: String
    public let resource: ResourceType
    public let state: MissionState
    /// "4,200 / 7,500 steps".
    public let progressText: String
    /// 0 to 1, for the progress bar.
    public let fraction: Double
    /// Whole units, with the building multipliers applied.
    public let reward: Int
}

/// What the Mission board screen reads and calls (R3.4 to R3.15, R4.5).
///
/// `refresh()` reads today's Health totals, builds the three cards, writes `done`
/// flags and saves the `missionBoard` record when it changed. Call it at each sync
/// and when the board opens. `collect(_:)` pays the reward into the stockpile.
@MainActor
@Observable
public final class MissionBoardModel {
    public static let featureId = "missionBoard"

    public static let emptyText = "Build a Mission board to get daily missions."
    public static let allDoneText = "All done for today. Come back after midnight."
    public static let multipliersText = "Rewards include your building multipliers."
    public static let reflectionNote =
        "No Mindful Minutes found in the last 30 days. Do a Breathe session, or allow access in Settings, "
        + "Health, Data Access, to get Reflection tasks."
    public static let readFailedText = "Could not read Health. It will try again at the next sync."

    public private(set) var record: MissionRecord
    public private(set) var totals = MissionTotals()
    /// Reflection is in the roll. True until a read says there are no Mindful Minutes.
    public private(set) var reflectionAvailable = true
    /// The last read failed. Progress shows zero until the next refresh works (R4.5).
    public private(set) var readFailed = false

    private let city: CityViewModel
    private let health: any MissionHealthProviding
    private let store: FeatureStore?
    private let clock: Clock
    private let calendar: Calendar

    /// - Parameter store: nil keeps the record in memory (previews, tests).
    init(
        city: CityViewModel, health: any MissionHealthProviding, store: PersistenceController? = nil,
        clock: Clock = SystemClock(), calendar: Calendar = .current
    ) {
        self.city = city
        self.health = health
        self.store = store.map(FeatureStore.init)
        self.clock = clock
        self.calendar = calendar
        self.record = (try? self.store?.load(Self.featureId, as: MissionRecord.self)) ?? MissionRecord()
    }

    private var today: DayKey { DayKey(date: clock.now, calendar: calendar) }

    /// A finished Mission board stands in the city. Missions count only then (R3.4).
    public var isBuilt: Bool {
        city.state.buildings.contains {
            $0.status == .open && city.definition(of: $0)?.featureId == Self.featureId
        }
    }

    /// `workerMultiplier x connectedMultiplier x otherMultiplier` for a resource, read now (R3.7).
    private func multiplier(_ type: ResourceType) -> Decimal {
        let b = EarningEngine.breakdown(type, in: city.state, data: city.data)
        return b.workerMultiplier * b.connectedMultiplier * b.otherMultiplier
    }

    private var slots: [MissionSlot] {
        MissionEngine.slots(
            day: today, totals: totals, record: record, reflectionAvailable: reflectionAvailable,
            multiplier: multiplier, rules: city.data.missions)
    }

    // MARK: Screen text

    public var cards: [MissionCard] {
        guard isBuilt else { return [] }
        return slots.map { slot in
            let fraction = slot.target > 0 ? min(1, NSDecimalNumber(decimal: slot.progress / slot.target).doubleValue) : 0
            return MissionCard(
                id: slot.id, name: slot.kind.name, tierTag: Self.tierTags[min(slot.tier, 2)],
                blurb: Self.blurbs[slot.kind.id] ?? "", resource: slot.resource,
                state: slot.state,
                progressText: "\(Self.format(slot.progress, slot.kind.metric)) / \(Self.format(slot.target, slot.kind.metric)) \(Self.unit(slot.kind.metric))",
                fraction: slot.state == .active ? fraction : 1, reward: slot.reward)
        }
    }

    /// "New missions at midnight" countdown: "5 h left", or "20 min left" in the last hour.
    public var hoursLeftText: String {
        guard let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: clock.now)) else {
            return ""
        }
        let seconds = max(0, midnight.timeIntervalSince(clock.now))
        if seconds <= 3600 { return "\(max(1, Int((seconds / 60).rounded(.up)))) min left" }
        return "\(Int((seconds / 3600).rounded(.up))) h left"
    }

    /// The empty state, or nil when the board is built.
    public var emptyText: String? { isBuilt ? nil : Self.emptyText }

    /// The Reflection note, or nil while Reflection is in the roll (R3.13).
    public var reflectionNoteText: String? { isBuilt && !reflectionAvailable ? Self.reflectionNote : nil }

    /// Shown when any shown reward has a multiplier above 1 (R3.15).
    public var multipliersLine: String? {
        guard isBuilt, slots.contains(where: { multiplier($0.resource) > 1 }) else { return nil }
        return Self.multipliersText
    }

    public var allDoneLine: String? {
        let all = slots
        return isBuilt && !all.isEmpty && all.allSatisfy { $0.state == .collected } ? Self.allDoneText : nil
    }

    public var readFailedLine: String? { isBuilt && readFailed ? Self.readFailedText : nil }

    // MARK: Actions

    /// Reads today's Health totals and settles the record. A failed read gives zero
    /// progress and is tried again at the next call (R4.5). Does nothing without a board.
    public func refresh() async {
        guard isBuilt else { return }
        let now = clock.now
        let day = today
        if let since = calendar.date(byAdding: .day, value: -city.data.missions.reflectionLookbackDays, to: now) {
            // A failed read keeps Reflection in: do not drop it on an error (design 4.2).
            reflectionAvailable = (try? await health.hasMindfulSamples(since: since)) ?? true
        }
        do {
            totals = try await health.missionTotals(for: day)
            readFailed = false
        } catch {
            totals = MissionTotals()
            readFailed = true
        }
        let settled = MissionEngine.settle(record, day: day, slots: slots)
        if settled != record {
            record = settled
            save()
        }
    }

    /// Collects one `done` card: the reward goes to the stockpile, then the city and
    /// the record are saved. Returns false, and changes nothing, when it is not allowed (R3.8).
    @discardableResult
    public func collect(_ kind: String) -> Bool {
        guard isBuilt,
              let result = try? MissionEngine.collect(kind: kind, day: today, record: record, slots: slots)
        else { return false }
        city.setWallet(city.state.wallet.adding(ResourceBundle([result.resource: Decimal(result.amount)])))
        record = result.record
        save()
        return true
    }

    private func save() {
        record = record.pruned(now: clock.now, retentionDays: city.data.logRetentionDays, calendar: calendar)
        try? store?.save(record, featureId: Self.featureId)
    }

    // MARK: Formatting

    private static let tierTags = ["Easy", "Medium", "Hard"]
    private static let blurbs = [
        "patrol": "Walk the town walls",
        "courier": "Run deliveries (running workouts)",
        "repairs": "Strength, HIIT or core workout",
        "reflection": "A mindful session",
    ]

    private static func unit(_ metric: String) -> String {
        switch metric {
        case "steps": return "steps"
        case "runDistance": return "mi"
        default: return "min"
        }
    }

    /// Steps and minutes as whole numbers, distance as miles with one decimal (R3.3).
    private static func format(_ value: Decimal, _ metric: String) -> String {
        let number = NSDecimalNumber(decimal: value).doubleValue
        if metric == "runDistance" { return String(format: "%.1f", number / 1609.344) }
        return String(Int(number))
    }
}
