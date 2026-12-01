import Foundation
import SlimCityCore

// Pure models and text for the UI slots (tasks 5.3 to 5.10). They hold behavior
// and wording only, no styling, so they can be tested headlessly. The views read
// them and draw plain controls.

// MARK: - Header and popovers (R18)

/// The resource popover: "x collected today", "y% remaining", or "Daily max
/// reached". It shows no base-rate line (R18.2).
public struct ResourcePopoverModel: Equatable, Sendable {
    public let resource: ResourceType
    /// "Wood": the name the player reads, from the data file.
    public let name: String
    /// Asset catalog image name for the icon, from the data file.
    public let icon: String
    /// The ring that feeds it, such as "Exercise ring".
    public let ring: String
    /// Today's ring progress and the daily max, in percent of the ring goal.
    public let ringPercent: Int
    public let maxPercent: Int
    /// What today's syncs paid for this resource, cut off to whole numbers.
    public let collectedToday: Int
    /// Share of today's daily max still open, 0 to 100, cut off.
    public let percentRemaining: Int
    public let maxReached: Bool

    public var text: String {
        let first = maxReached
            ? "\(name): Daily max reached"
            : "\(name): \(collectedToday) collected today, \(percentRemaining)% remaining"
        return first + "\nFed by your \(ring): \(ringPercent)% of \(maxPercent)% daily max"
    }
}

/// What the player reads for each Health source (the rings, and steps).
public enum RingText {
    public static func label(_ source: Source) -> String {
        switch source {
        case .move: return "Move ring"
        case .exercise: return "Exercise ring"
        case .stand: return "Stand ring"
        case .steps: return "Steps"
        }
    }
}

/// One line of the daily summary: a resource, the ring behind it, and today's
/// progress against the daily max.
public struct DailySummaryRow: Equatable, Sendable, Identifiable {
    public let resource: ResourceType
    public let resourceName: String
    public let icon: String
    public let ring: String
    public let ringPercent: Int
    public let maxPercent: Int
    public let collectedToday: Int
    public let maxReached: Bool
    public var id: ResourceType { resource }
}

/// The daily summary screen: each ring and how it maps to a resource today.
public struct DailySummaryModel: Equatable, Sendable {
    public let rows: [DailySummaryRow]
}

/// The people popover (R18.5): food per interval, free people with their food,
/// working people with their food.
public struct PeoplePopoverModel: Equatable, Sendable {
    public let foodPerInterval: Decimal
    public let intervalMinutes: Int
    public let freePeople: Int
    public let freeFood: Decimal
    public let workingPeople: Int
    public let workingFood: Decimal
    /// Empty state: nobody is free (R18.5, R17).
    public var showBuildHouseHint: Bool { freePeople == 0 }
    public static let buildHouseText = "Build a house for more people"
}

extension Decimal {
    /// Cut off (not rounded) to a whole number, for the screen.
    var truncatedInt: Int {
        var value = self
        var result = Decimal()
        NSDecimalRound(&result, &value, 0, .down)
        return NSDecimalNumber(decimal: result).intValue
    }
}

public enum PeoplePopover {
    public static func make(state: CityState, data: GameData) -> PeoplePopoverModel {
        let people = People.summary(state, data: data)
        let working = max(0, min(people.total, people.stationed + people.working))
        let free = max(0, people.total - working)
        let drain = EffectsEngine.multiplier(target: "foodDrain", in: state, catalog: data.catalog)
        // Multiply before dividing so the fractions stay exact.
        let minutes = Decimal(data.people.foodIntervalMinutes)
        return PeoplePopoverModel(
            foodPerInterval: FoodService.intervalNeed(state, data: data),
            intervalMinutes: data.people.foodIntervalMinutes,
            freePeople: free,
            freeFood: Decimal(free) * data.people.freeFoodPerPersonDay * drain * minutes / 1440,
            workingPeople: working,
            workingFood: Decimal(working) * data.people.foodPerPersonDay * drain * minutes / 1440)
    }
}

/// Sync age (R18.6): "last synced xx ago", and the fade when it is old.
public enum SyncAge {
    public static func text(last: Date?, now: Date) -> String {
        guard let last else { return "Not synced yet" }
        let seconds = max(0, Int(now.timeIntervalSince(last)))
        switch seconds {
        case ..<60: return "Last synced just now"
        case ..<3600: return "Last synced \(seconds / 60) min ago"
        case ..<86_400: return "Last synced \(seconds / 3600) h ago"
        default: return "Last synced \(seconds / 86_400) d ago"
        }
    }

    /// True when never synced, or the last sync is older than `staleMinutes`.
    public static func isStale(last: Date?, now: Date, staleMinutes: Int) -> Bool {
        guard let last else { return true }
        return now.timeIntervalSince(last) > Double(staleMinutes) * 60
    }

    /// 1 while fresh, lower once older than `fadeMinutes` (data, about 60).
    public static func opacity(last: Date?, now: Date, fadeMinutes: Int) -> Double {
        guard let last else { return 0.4 }
        return now.timeIntervalSince(last) > Double(fadeMinutes) * 60 ? 0.4 : 1
    }
}

/// What the player collected today, saved so "x collected today" survives a
/// relaunch.
public struct CollectedToday: Equatable, Codable, Sendable {
    public var day: DayKey?
    public var amounts: ResourceBundle

    public init(day: DayKey? = nil, amounts: ResourceBundle = .zero) {
        self.day = day
        self.amounts = amounts
    }

    /// The amounts for `today`, or none when the saved day is another day.
    public func amounts(on today: DayKey) -> ResourceBundle { day == today ? amounts : .zero }

    public func adding(_ payout: ResourceBundle, on today: DayKey) -> CollectedToday {
        CollectedToday(day: today, amounts: amounts(on: today) + payout)
    }
}

// MARK: - Collected modal (R19)

public struct CollectedView: Equatable, Sendable {
    public let gained: [(type: ResourceType, amount: Int)]
    public let foodEaten: Int
    /// Resources at their daily max, with their own text.
    public let maxReached: [ResourceType]
    public let sinceLastText: String?

    public static func == (a: CollectedView, b: CollectedView) -> Bool {
        a.gained.map(\.type) == b.gained.map(\.type) && a.gained.map(\.amount) == b.gained.map(\.amount)
            && a.foodEaten == b.foodEaten && a.maxReached == b.maxReached && a.sinceLastText == b.sinceLastText
    }

    public static let maxReachedText = "Daily max reached"

    /// The modal's content. No build bars and no day ledger (R19.2).
    public static func make(_ payload: CollectedPayload) -> CollectedView {
        CollectedView(
            gained: ResourceType.allCases.compactMap { type in
                let amount = payload.gained.display(type)
                return amount > 0 ? (type, amount) : nil
            },
            foodEaten: payload.foodEaten.truncatedInt,
            maxReached: ResourceType.allCases.filter { payload.capReached.contains($0) },
            sinceLastText: payload.sinceLast.map { "Since last collected: \(duration($0))" })
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let s = Int(seconds)
        switch s {
        case ..<60: return "under a minute"
        case ..<3600: return "\(s / 60) min"
        case ..<86_400: return "\(s / 3600) h \((s % 3600) / 60) min"
        default: return "\(s / 86_400) d"
        }
    }
}

// MARK: - Building sheet (R22)

/// Which body the building sheet shows (R22.1).
public enum SheetBodyKind: Equatable, Sendable {
    case scaffold
    case ready
    case open
    /// An open building with a `featureId` and no registered feature (R15).
    case stub
}

public struct SheetModel: Equatable, Sendable {
    public let kind: SheetBodyKind
    /// An upgrade is being built: the normal open body plus the upgrade part.
    public let upgradeInProgress: Bool
    /// The upgrade is finished: the open action sits above the card.
    public let upgradeReady: Bool
}

/// Features that replace the stub sheet. Empty in the MVP (R15.4).
public enum FeatureRegistry {
    public static let registered: Set<String> = []
    public static func isRegistered(_ featureId: String) -> Bool { registered.contains(featureId) }
}

/// One entry in the Upgrade menu (R22.4). `blockedBy` is why it cannot start.
public struct UpgradeChoice: Equatable, Sendable, Identifiable {
    public let node: UpgradeNode
    public let blockedBy: PlacementError?
    /// The display name, such as "Village Hall Lv 2".
    public let title: String
    /// What the upgrade gives: effects, buildings it unlocks, a bigger area.
    public let unlocks: [String]
    /// Display names of the buildings the city must own first.
    public let needs: [String]
    public var id: String { node.id }

    public init(node: UpgradeNode, blockedBy: PlacementError?, title: String? = nil,
                unlocks: [String] = [], needs: [String] = []) {
        self.node = node
        self.blockedBy = blockedBy
        self.title = title ?? node.title
        self.unlocks = unlocks
        self.needs = needs
    }
}

public enum UpgradeText {
    /// Effects, newly buildable buildings and area growth for one upgrade node.
    /// A Hall upgrade node `hall.N` makes Hall level N (data: `unlockLevel`,
    /// `grid`).
    public static func unlocks(_ node: UpgradeNode, of building: BuildingDefinition, state: CityState, data: GameData) -> [String] {
        var lines = node.effects.map(EffectText.describe)
        guard building.id == GameData.hallID, let level = Int(node.id.split(separator: ".").last ?? "") else { return lines }
        let names = data.buildings.filter { $0.unlockLevel == level }.map(\.displayName)
        if !names.isEmpty { lines.append("Unlocks: " + names.joined(separator: ", ")) }
        let old = Grid.side(data.grid, hallLevel: max(1, state.hallLevel))
        let new = Grid.side(data.grid, hallLevel: level)
        if new > old { lines.append("Build area: \(new) x \(new) (now \(old) x \(old))") }
        return lines
    }
}

public enum EffectText {
    /// "+10 food", "x1.1 food per person", "+2 people".
    public static func describe(_ effect: Effect) -> String {
        let amount = NSDecimalNumber(decimal: effect.amount).stringValue
        let target = label(effect.target)
        switch effect.kind {
        case .add: return "+\(amount) \(target)"
        case .multiply: return "x\(amount) \(target)\(effect.perPerson ? " per person" : "")"
        }
    }

    static func label(_ target: String) -> String {
        switch target {
        case "constructionWorkers": return "construction workers"
        case "foodDrain": return "food drain"
        default: return target
        }
    }
}

public enum WorkLeftText {
    /// "About 12 min of exercise", "No workers", or nil when the bar is full.
    public static func text(_ left: WorkLeft?) -> String? {
        switch left {
        case .none: return "Work left: unknown"
        case .some(.done): return nil
        case .some(.noWorkers): return "No workers"
        case .some(.amount(let value, let source)):
            let rounded = NSDecimalNumber(decimal: value).doubleValue.rounded(.up)
            return "About \(Int(rounded)) \(unit(source))"
        }
    }

    static func unit(_ source: Source) -> String {
        switch source {
        case .move: return "kcal of move"
        case .exercise: return "min of exercise"
        case .stand: return "h of standing"
        case .steps: return "steps"
        }
    }
}

// MARK: - First run (R16)

public enum FirstRunPhase: Equatable, Sendable {
    /// One screen, no skip, once per install: Health data is read only.
    case intro(text: String, button: String)
    /// The Health ask is in progress.
    case healthAsk
    /// An empty grid with the ghost Hall; Confirm places it.
    case ghostHall
    case done
}

// MARK: - Art stages (R25)

/// What the renderer draws for a building.
public enum BuildVisual: Hashable, Sendable {
    /// The shared scaffold: a fenced pad with poles and planks sized to the
    /// footprint, tinted as `progress` (0 to 1) grows (R25.3).
    case scaffold(progress: Double)
    /// One of the model's four stage nodes, `stage1` to `stage4` (R25.1, R25.2).
    case stage(Int)
    /// A finished building with no stage parts: its model, or a plain box (R25.4).
    case finished
}

public enum ArtPlan {
    /// Stage `k` shows once build progress reaches `k x 25%`. Below 25% the
    /// shared scaffold shows. Ready and open buildings show stage 4 (R25.1).
    public static func visual(
        status: BuildingStatus, scaffold: Scaffold?, art: BuildingArt, progress: Decimal
    ) -> BuildVisual {
        let hasStages = art.stages.contains { !$0.isEmpty }
        var building = false
        if status == .scaffold { building = true }
        if status == .scaffold, let scaffold, scaffold.ready { building = false }
        guard building else { return hasStages ? .stage(4) : .finished }
        let p = NSDecimalNumber(decimal: min(max(progress, 0), 1)).doubleValue
        let stage = min(4, Int(p * 4 + 1e-9))
        return (hasStages && stage >= 1) ? .stage(stage) : .scaffold(progress: p)
    }
}
