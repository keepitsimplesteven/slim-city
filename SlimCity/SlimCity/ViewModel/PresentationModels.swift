import Foundation
import SlimCityCore
import SlimCityPersistence

// Pure models and text for the UI slots (tasks 5.3 to 5.10). They hold behavior
// and wording only, no styling, so they can be tested headlessly. The views read
// them and draw plain controls.

// MARK: - Header and popovers (R18)

/// The resource popover: what was collected today, the ring progress, and how the
/// city sets what closing the ring pays (base, building bonus, worker bonus).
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
    /// What closing the ring pays with today's city, and where it comes from.
    public let breakdown: EarningEngine.Breakdown
    /// Share of today's daily max still open, 0 to 100, cut off.
    public let percentRemaining: Int
    public let maxReached: Bool

    public var text: String {
        // The percent is ring progress only, so it does not move when the city changes.
        var lines = ["\(name): \(collectedToday) collected (\(ringPercent)%)"]
        if maxReached { lines.append("Daily max reached") }
        let goal = ring.hasSuffix(" ring") ? "Closing your \(ring.lowercased())" : "Reaching your \(ring.lowercased()) goal"
        lines.append("")
        lines.append("\(goal) gives \(Self.format(breakdown.total)) \(name).")
        var bonus = "\(Self.format(breakdown.base)) base + \(Self.format(breakdown.buildingBonus)) building bonus"
        if breakdown.terrainBonus > 0 { bonus += " (\(Self.format(breakdown.terrainBonus)) from terrain)" }
        lines.append(bonus)
        lines.append("x \(Self.format(breakdown.workerMultiplier)) worker bonus")
        // The connected line sits between the worker line and the "other" line, in the order of the formula (R8.1).
        let connection = breakdown.connection
        if breakdown.connectedMultiplier != 1 || connection.producerCount > 0 {
            var line = "x \(Self.format(breakdown.connectedMultiplier)) connected bonus"
            if let producer = connection.producerName {
                line += " (\(connection.connectedCount) of \(connection.producerCount) \(Self.plural(producer)) connected)"
            }
            lines.append(line)
        }
        if let next = connection.firstUnconnected {
            lines.append("Not connected: \(next.displayName) (x\(Self.format(next.multiplier)) \(name))")
        }
        if breakdown.otherMultiplier != 1 { lines.append("x \(Self.format(breakdown.otherMultiplier)) other bonus") }
        return lines.joined(separator: "\n")
    }

    /// "Farm" to "Farms", "Quarry" to "Quarries", "Lumber mill" to "Lumber mills".
    static func plural(_ name: String) -> String {
        guard let last = name.last else { return name }
        if last == "y", let before = name.dropLast().last, !"aeiou".contains(before.lowercased()) {
            return name.dropLast() + "ies"
        }
        return name + "s"
    }

    /// Whole numbers stay whole; others show up to 2 decimals (1.21, 33.5).
    static func format(_ value: Decimal) -> String {
        NSDecimalNumber(decimal: value).doubleValue.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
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
        let drain = EffectsEngine.multiplier(
            target: "foodDrain", in: state, catalog: data.catalog, layout: CityLayout.make(state, data: data))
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

    /// True when Health's newest sample is older than `staleMinutes`, or there is none. Unlike
    /// `isStale`, this is about the DATA, not about when the phone last asked: the phone can ask
    /// every second and still get the same old sample if the watch has not pushed new ones.
    public static func isDataStale(newestSample: Date?, now: Date, staleMinutes: Int) -> Bool {
        isStale(last: newestSample, now: now, staleMinutes: staleMinutes)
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
    /// Of what was earned: what went onto scaffolds, and what went to the stockpile (R2).
    public let toScaffolds: [(type: ResourceType, amount: Int)]
    public let toStock: [(type: ResourceType, amount: Int)]

    public static func == (a: CollectedView, b: CollectedView) -> Bool {
        a.gained.map(\.type) == b.gained.map(\.type) && a.gained.map(\.amount) == b.gained.map(\.amount)
            && a.foodEaten == b.foodEaten && a.maxReached == b.maxReached && a.sinceLastText == b.sinceLastText
            && a.toScaffolds.map(\.type) == b.toScaffolds.map(\.type)
            && a.toScaffolds.map(\.amount) == b.toScaffolds.map(\.amount)
            && a.toStock.map(\.type) == b.toStock.map(\.type) && a.toStock.map(\.amount) == b.toStock.map(\.amount)
    }

    public static let maxReachedText = "Daily max reached"

    /// The modal's content. No build bars and no day ledger (R19.2).
    public static func make(_ payload: CollectedPayload) -> CollectedView {
        func list(_ bundle: ResourceBundle) -> [(type: ResourceType, amount: Int)] {
            ResourceType.allCases.compactMap { type in
                let amount = bundle.display(type)
                return amount > 0 ? (type, amount) : nil
            }
        }
        let onScaffolds = payload.scaffoldGains.reduce(ResourceBundle.zero) { $0 + $1.earned }
        return CollectedView(
            gained: ResourceType.allCases.compactMap { type in
                let amount = payload.gained.display(type)
                return amount > 0 ? (type, amount) : nil
            },
            foodEaten: payload.foodEaten.truncatedInt,
            maxReached: ResourceType.allCases.filter { payload.capReached.contains($0) },
            sinceLastText: payload.sinceLast.map { "Since last collected: \(duration($0))" },
            toScaffolds: list(onScaffolds), toStock: list(payload.toStockpile))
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
    /// Whether the building is connected to the Hall. Nil when it gains nothing from connection (R8.4).
    public let isConnected: Bool?
    /// Its terrain count, such as "4 of 9 tiles on fields". Nil without a terrain bonus (R8.4).
    public let terrainLine: String?

    public init(
        kind: SheetBodyKind, upgradeInProgress: Bool, upgradeReady: Bool,
        isConnected: Bool? = nil, terrainLine: String? = nil
    ) {
        self.kind = kind
        self.upgradeInProgress = upgradeInProgress
        self.upgradeReady = upgradeReady
        self.isConnected = isConnected
        self.terrainLine = terrainLine
    }
}

/// Features that replace the stub sheet (R15.4, town R1.1).
public enum FeatureRegistry {
    public static let registered: Set<String> = ["marketplace", "missionBoard", "dock"]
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

// MARK: - Scaffold status line and causes (R12)

/// The status line under a scaffold's bars. It never shows a made-up number: with
/// no workers it says so, with an empty stock it names what it waits on, and the
/// hour count shows only when `ScaffoldStatus.etaHours` can tell it.
public struct ScaffoldStatusModel: Equatable, Sendable {
    public let needsWorker: Bool
    /// Display names of the resources the stockpile cannot supply.
    public let waitingOn: [String]
    public let etaHours: Decimal?

    public var line: String? {
        if needsWorker { return "Needs a worker" }
        if !waitingOn.isEmpty { return "Waiting on: " + waitingOn.joined(separator: ", ") }
        guard let hours = etaHours else { return nil }
        if hours < 1 { return "Under 1 h left at this pace" }
        var up = Decimal()
        var value = hours
        NSDecimalRound(&up, &value, 0, .up)
        return "About \(NSDecimalNumber(decimal: up).intValue) h left at this pace"
    }

    public static func make(_ scaffold: Scaffold, stock: ResourceBundle, data: GameData) -> ScaffoldStatusModel {
        guard !scaffold.ready else { return ScaffoldStatusModel(needsWorker: false, waitingOn: [], etaHours: nil) }
        return ScaffoldStatusModel(
            needsWorker: scaffold.workers == 0,
            waitingOn: ScaffoldStatus.waitingOn(scaffold, stock: stock).map { data.rule(for: $0)?.displayName ?? $0.rawValue.capitalized },
            etaHours: ScaffoldStatus.etaHours(scaffold, stock: stock, data: data))
    }
}

public enum CauseText {
    /// The newest lines first: "+25 Wood from workouts", "20 Wood from stock".
    /// Amounts under 1 are left out, like every amount on screen.
    public static func lines(_ entries: [TimedChange], for id: UUID, data: GameData, limit: Int = 5) -> [String] {
        var lines: [String] = []
        for timed in entries.reversed() {
            switch timed.change {
            case .earned(let who, let amount) where who == id:
                lines += describe(amount, data: data).map { "+\($0) from workouts" }
            case .pulled(let who, let amount) where who == id:
                lines += describe(amount, data: data).map { "\($0) from stock" }
            default: break
            }
            if lines.count >= limit { break }
        }
        return Array(lines.prefix(limit))
    }

    private static func describe(_ amount: ResourceBundle, data: GameData) -> [String] {
        ResourceType.allCases.compactMap { type in
            let n = amount.display(type)
            return n > 0 ? "\(n) \(data.rule(for: type)?.displayName ?? type.rawValue.capitalized)" : nil
        }
    }
}

// MARK: - While you were away (R10)

/// The text of the overnight card. Plain lines, no styling.
public struct OvernightView: Equatable, Sendable {
    public static let title = "While you were away"
    /// One line per scaffold: what came from workouts, what from stock, and when it finished.
    public let scaffolds: [String]
    /// What no scaffold could take, or nil.
    public let stockLine: String?
    /// What each day paid, oldest first.
    public let days: [String]
    /// One line per contract that settled in the gap, "You sent ... / You received ..." (town R7.14).
    public let contracts: [String]

    public static func make(_ report: OvernightReport, data: GameData, calendar: Calendar) -> OvernightView {
        let time = DateFormatter()
        time.locale = Locale(identifier: "en_US_POSIX")
        time.calendar = calendar
        time.timeZone = calendar.timeZone
        time.dateFormat = "HH:mm"
        let lines = report.scaffolds.map { line -> String in
            let name = data.catalog.definition(for: line.definitionID)?.displayName ?? line.definitionID
            var parts: [String] = []
            if let earned = list(line.earned, data: data) { parts.append("+\(earned) from workouts") }
            if let pulled = list(line.pulled, data: data) { parts.append("\(pulled) from stock") }
            if let at = line.readyAt { parts.append("ready at \(time.string(from: at))") }
            return "\(name): " + parts.joined(separator: ", ")
        }
        let stock = list(report.toStockpile, data: data).map { "To the stockpile: \($0)" }
        let days = report.dayPayouts.map { payout -> String in
            "\(payout.day.month)/\(payout.day.day): " + (list(payout.amount, data: data) ?? "under 1 of each")
        }
        let contracts = report.contracts.map { "\($0.sentLine) / \($0.receivedLine)" }
        return OvernightView(scaffolds: lines, stockLine: stock, days: days, contracts: contracts)
    }

    /// "10 Wood, 3 Gold", whole numbers, or nil when every amount is under 1.
    static func list(_ bundle: ResourceBundle, data: GameData) -> String? {
        let parts = ResourceType.allCases.compactMap { type -> String? in
            let n = bundle.display(type)
            return n > 0 ? "\(n) \(data.rule(for: type)?.displayName ?? type.rawValue.capitalized)" : nil
        }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}

// MARK: - Resource rings (R11)

/// One header ring: food = move, wood = exercise, stone = stand. Lap 1 fills to
/// the ring goal; lap 2 fills from the goal to the pay cap (`earning.cap`). A
/// full second lap is the daily max. Gold has no ring.
public struct ResourceRingModel: Equatable, Sendable {
    public let resource: ResourceType
    /// 0 to 1: the first lap.
    public let lap1: Double
    /// 0 to 1: the second lap.
    public let lap2: Double
    public let dailyMax: Bool
    /// The numbers are old (or there are none yet).
    public let stale: Bool

    /// Nil for gold. `rings` from another day count as empty: the rings reset at midnight.
    public static func make(
        _ type: ResourceType, rings: TodayRings?, today: DayKey, now: Date, data: GameData
    ) -> ResourceRingModel? {
        guard let source = data.rule(for: type)?.source else { return nil }
        let fraction: Decimal
        switch source {
        case .move: fraction = rings?.move ?? 0
        case .exercise: fraction = rings?.exercise ?? 0
        case .stand: fraction = rings?.stand ?? 0
        case .steps: return nil
        }
        let todays = rings?.day == today
        let f = todays ? max(0, fraction) : 0
        let cap = data.earning.cap
        let lap1 = min(f, 1)
        let lap2 = cap > 1 ? min(max((f - 1) / (cap - 1), 0), 1) : 0
        return ResourceRingModel(
            resource: type, lap1: NSDecimalNumber(decimal: lap1).doubleValue,
            lap2: NSDecimalNumber(decimal: lap2).doubleValue, dailyMax: todays && f >= cap,
            stale: !todays || SyncAge.isStale(last: rings?.asOf, now: now, staleMinutes: data.hud.staleSyncMinutes))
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
