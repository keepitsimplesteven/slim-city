import Foundation

/// One Health sample: when it started, how big it was, and whether the user
/// typed it in.
public struct SourceSample: Equatable, Sendable {
    public let start: Date
    public let end: Date
    public let value: Decimal
    public let userEntered: Bool

    public init(start: Date, end: Date, value: Decimal, userEntered: Bool = false) {
        self.start = start
        self.end = end
        self.value = value
        self.userEntered = userEntered
    }
}

/// A source's day total, the goal fixed for that day, and its samples.
public struct SourceReading: Equatable, Sendable {
    public let source: Source
    public let day: DayKey
    /// The day total in source units. The ring total is the truth (R3.3).
    public let total: Decimal
    public let goal: Decimal
    public let samples: [SourceSample]

    public init(source: Source, day: DayKey, total: Decimal, goal: Decimal, samples: [SourceSample] = []) {
        self.source = source
        self.day = day
        self.total = total
        self.goal = goal
        self.samples = samples
    }
}

/// Everything one sync brings in. The app builds it from Health.
public struct SyncInput: Equatable, Sendable {
    public let readings: [SourceReading]
    public let now: Date
    /// Where progress with no samples is priced (R3.4). Falls back to `now`.
    public let lastSyncAt: Date?
    /// Decides where a day starts, for the no-samples timestamp (R7).
    public let calendar: Calendar

    public init(readings: [SourceReading], now: Date, lastSyncAt: Date? = nil, calendar: Calendar = .current) {
        self.readings = readings
        self.now = now
        self.lastSyncAt = lastSyncAt
        self.calendar = calendar
    }
}

/// Resources earned at one time from one day's ring progress (R3, R7).
public struct EarnEvent: Equatable, Sendable {
    public let time: Date
    public let resource: ResourceType
    public let amount: Decimal
    /// The Health day the progress belongs to.
    public let day: DayKey

    public init(time: Date, resource: ResourceType, amount: Decimal, day: DayKey) {
        self.time = time
        self.resource = resource
        self.amount = amount
        self.day = day
    }
}

public struct SyncResult: Equatable, Sendable {
    /// What this sync earned, by time. Nothing is credited yet: `ConstructionReplay` hands it out.
    public let events: [EarnEvent]
    public let paid: PaidProgress
    /// The sum of `events`, for the collected modal.
    public let payout: ResourceBundle
    /// Resources whose daily cap is reached (for the "Daily max" text).
    public let capReached: Set<ResourceType>
    public let at: Date

    public init(events: [EarnEvent], paid: PaidProgress, payout: ResourceBundle, capReached: Set<ResourceType>, at: Date) {
        self.events = events
        self.paid = paid
        self.payout = payout
        self.capReached = capReached
        self.at = at
    }
}

/// Turns Health progress into earn events (D4, R7).
public enum EarningEngine {
    /// `workerCurve[min(workers, count - 1)]`. Zero workers give 0.
    public static func curve(workers: Int, data: GameData) -> Decimal {
        let curve = data.construction.workerCurve
        guard workers > 0, !curve.isEmpty else { return 0 }
        return curve[min(workers, curve.count - 1)]
    }

    /// Ring fractions that pay for a raw day total / goal. A resource with an
    /// `overflowRate` pays 100% in full, then that share of the rest, with no max.
    /// The others stop at `earning.cap`, with the optional overflow hook past it.
    public static func progress(raw: Decimal, rule: ResourceRule, data: GameData, overflowOn: Bool = false) -> Decimal {
        if let rate = rule.overflowRate { return min(raw, 1) + max(raw - 1, 0) * rate }
        let cap = data.earning.cap
        var progress = min(raw, cap)
        if overflowOn, raw > cap {
            let over = min(raw, data.earning.overflow.maxRaw) - cap
            progress = cap + over * data.earning.overflow.rate
        }
        return progress
    }

    /// What a full ring (100%) pays with the buildings in `state`, and where it comes from:
    /// (base + building bonus) x worker bonus x connected bonus x other bonus.
    public struct Breakdown: Equatable, Sendable {
        public let base: Decimal
        /// Every add from buildings, terrain adds included.
        public let buildingBonus: Decimal
        /// The part of `buildingBonus` that came from terrain (R3). 0 when none.
        public let terrainBonus: Decimal
        public let workerMultiplier: Decimal
        /// Multipliers that came from connection (R6). 1 when none.
        public let connectedMultiplier: Decimal
        /// Multipliers that depend on neither people nor connection. 1 when there are none.
        public let otherMultiplier: Decimal
        public let connection: ConnectionSummary
        public var total: Decimal { (base + buildingBonus) * workerMultiplier * connectedMultiplier * otherMultiplier }

        public init(
            base: Decimal, buildingBonus: Decimal, terrainBonus: Decimal = 0, workerMultiplier: Decimal,
            connectedMultiplier: Decimal = 1, otherMultiplier: Decimal, connection: ConnectionSummary = .none
        ) {
            self.base = base
            self.buildingBonus = buildingBonus
            self.terrainBonus = terrainBonus
            self.workerMultiplier = workerMultiplier
            self.connectedMultiplier = connectedMultiplier
            self.otherMultiplier = otherMultiplier
            self.connection = connection
        }
    }

    /// How many of the buildings that gain a connected multiplier on a resource are
    /// connected, and the first one that is not (R8.1, R8.2).
    public struct ConnectionSummary: Equatable, Sendable {
        public struct Unconnected: Equatable, Sendable {
            public let definitionID: String
            /// What the player reads, such as "Farm".
            public let displayName: String
            /// The product of its connected multipliers on this resource.
            public let multiplier: Decimal
        }
        public let connectedCount: Int
        /// Open buildings with a connected multiplier on this resource.
        public let producerCount: Int
        /// The display name of the first of them, such as "Farm". Nil when there is none.
        public let producerName: String?
        /// The first by placement order that is not connected.
        public let firstUnconnected: Unconnected?
        public static let none = ConnectionSummary(connectedCount: 0, producerCount: 0, producerName: nil, firstUnconnected: nil)
    }

    public static func breakdown(_ type: ResourceType, in state: CityState, data: GameData) -> Breakdown {
        let layout = CityLayout.make(state, data: data)
        let target = type.rawValue
        let parts = EffectsEngine.multiplierParts(target: target, in: state, catalog: data.catalog, layout: layout)
        let adds = EffectsEngine.addParts(target: target, in: state, catalog: data.catalog, layout: layout)
        return Breakdown(
            base: data.rule(for: type)?.base ?? 0,
            buildingBonus: adds.base + adds.terrain, terrainBonus: adds.terrain,
            workerMultiplier: parts.perPerson, connectedMultiplier: parts.connected, otherMultiplier: parts.other,
            connection: connectionSummary(target, in: state, data: data, layout: layout))
    }

    private static func connectionSummary(
        _ target: String, in state: CityState, data: GameData, layout: CityLayout
    ) -> ConnectionSummary {
        var producers = 0, connected = 0
        var producerName: String?
        var first: ConnectionSummary.Unconnected?
        for building in state.buildings where building.status == .open {
            guard let def = data.catalog.definition(for: building.definitionID) else { continue }
            let gains = def.connectedEffects.filter { $0.kind == .multiply && $0.target == target && $0.scope == .self }
            guard !gains.isEmpty else { continue }
            producers += 1
            if producerName == nil { producerName = def.displayName }
            if layout.connected.contains(building.id) {
                connected += 1
            } else if first == nil {
                first = .init(definitionID: def.id, displayName: def.displayName, multiplier: gains.reduce(1) { $0 * $1.amount })
            }
        }
        return ConnectionSummary(
            connectedCount: connected, producerCount: producers, producerName: producerName, firstUnconnected: first)
    }

    public static func dailyTotal(_ type: ResourceType, in state: CityState, data: GameData) -> Decimal {
        breakdown(type, in: state, data: data).total
    }

    /// Pays `ring total - already paid` per source and day, priced with the
    /// city as it was at each part's time. Returns events; it does not touch
    /// the wallet or any scaffold.
    public static func apply(
        _ input: SyncInput, paid: PaidProgress, log: StateLog, data: GameData
    ) -> SyncResult {
        var paid = paid
        var events: [EarnEvent] = []
        var payout = ResourceBundle.zero
        var capReached = Set<ResourceType>()
        let catalog = data.catalog
        let typedInFilter = data.hooks["typedInFilter"]?.on == true
        let overflowOn = data.hooks["ringOverflow"]?.on == true
        // The daily max is about today, the newest day in the input. Older
        // catch-up days that hit the cap must not mark today's resources.
        let today = input.readings.map(\.day).max()
        // Many samples share one city state. Build each state, and its rates, once.
        var rates: [Int: [ResourceType: (adds: Decimal, multiplier: Decimal)]] = [:]
        var layouts: [Int: CityLayout] = [:]
        func rate(_ type: ResourceType, at time: Date) -> (adds: Decimal, multiplier: Decimal) {
            let count = log.entryCount(upTo: time)
            if let hit = rates[count]?[type] { return hit }
            let at = log.state(afterEntries: count)
            let layout = layouts[count] ?? CityLayout.make(at, data: data)
            layouts[count] = layout
            let adds = EffectsEngine.adds(target: type.rawValue, in: at, catalog: catalog, layout: layout)
            let multiplier = EffectsEngine.multiplier(target: type.rawValue, in: at, catalog: catalog, layout: layout)
            rates[count, default: [:]][type] = (adds, multiplier)
            return (adds, multiplier)
        }

        for reading in input.readings {
            guard reading.goal > 0 else { continue }
            for type in ResourceType.allCases {
                guard let rule = data.rule(for: type), rule.source == reading.source else { continue }
                let raw = reading.total / reading.goal
                let progress = self.progress(raw: raw, rule: rule, data: data, overflowOn: overflowOn)
                if let cap = data.dailyCap(for: type), raw >= cap, reading.day == today { capReached.insert(type) }

                let key = PaidKey(source: reading.source, day: reading.day)
                let new = progress - (paid.paid[key] ?? 0)
                guard new > 0 else { continue }

                for (time, part) in split(new, reading, input, typedInFilter) {
                    let (adds, multiplier) = rate(type, at: time)
                    let amount = (rule.base + adds) * part * multiplier
                    guard amount > 0 else { continue }
                    events.append(EarnEvent(time: time, resource: type, amount: amount, day: reading.day))
                    payout = payout + ResourceBundle([type: amount])
                }
                paid.paid[key] = progress
            }
        }
        return SyncResult(events: events, paid: paid, payout: payout, capReached: capReached, at: input.now)
    }

    /// Splits new progress across samples by size, each priced at its start
    /// time (R3.3). No samples: one part stamped at `max(lastSyncAt, start of
    /// the reading's day)`, never later than `now` (R7). With the typed-in
    /// filter on, flagged samples are dropped before the split.
    private static func split(
        _ new: Decimal, _ reading: SourceReading, _ input: SyncInput, _ filter: Bool
    ) -> [(Date, Decimal)] {
        guard !reading.samples.isEmpty else {
            var time = input.lastSyncAt ?? input.now
            if let start = reading.day.startOfDay(in: input.calendar) { time = max(time, start) }
            return [(min(time, input.now), new)]
        }
        let samples = filter ? reading.samples.filter { !$0.userEntered } : reading.samples
        guard !samples.isEmpty else { return [] }
        let sum = samples.reduce(Decimal(0)) { $0 + $1.value }
        if sum <= 0 { return samples.map { ($0.start, new / Decimal(samples.count)) } }
        return samples.map { ($0.start, new * $0.value / sum) }
    }

    #if DEBUG
    /// Debug income (R29): `fraction` of every ring, priced like real progress at
    /// `time`, but with no cap, no paid progress and no goal. The events go to
    /// `ConstructionReplay` like real ones; they never touch `PaidProgress`.
    public static func debugEvents(
        fraction: Decimal, at time: Date, day: DayKey, log: StateLog, data: GameData
    ) -> [EarnEvent] {
        guard fraction > 0 else { return [] }
        let at = log.state(at: time)
        let layout = CityLayout.make(at, data: data)
        return ResourceType.allCases.compactMap { type in
            guard let rule = data.rule(for: type) else { return nil }
            let adds = EffectsEngine.adds(target: type.rawValue, in: at, catalog: data.catalog, layout: layout)
            let multiplier = EffectsEngine.multiplier(target: type.rawValue, in: at, catalog: data.catalog, layout: layout)
            let amount = (rule.base + adds) * fraction * multiplier
            return amount > 0 ? EarnEvent(time: time, resource: type, amount: amount, day: day) : nil
        }
    }
    #endif
}
