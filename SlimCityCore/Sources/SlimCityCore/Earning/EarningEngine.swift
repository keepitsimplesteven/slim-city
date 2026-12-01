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

    public init(readings: [SourceReading], now: Date, lastSyncAt: Date? = nil) {
        self.readings = readings
        self.now = now
        self.lastSyncAt = lastSyncAt
    }
}

public struct SyncResult: Equatable, Sendable {
    /// The city after the sync: wallet credited, bars filled, ready flags set.
    public let state: CityState
    public let paid: PaidProgress
    /// Resources credited by this sync.
    public let payout: ResourceBundle
    /// Bar progress added per building, after the cap at each bar's cost.
    public let barFills: [UUID: ResourceBundle]
    /// Buildings that became ready. Their `ready` changes are in `changes`.
    public let readyIDs: [UUID]
    /// Changes the caller appends to the state log at `at`.
    public let changes: [StateChange]
    /// Resources whose daily cap is reached (for the "Daily max" text).
    public let capReached: Set<ResourceType>
    public let at: Date

    public init(
        state: CityState, paid: PaidProgress, payout: ResourceBundle, barFills: [UUID: ResourceBundle],
        readyIDs: [UUID], changes: [StateChange], capReached: Set<ResourceType>, at: Date
    ) {
        self.state = state
        self.paid = paid
        self.payout = payout
        self.barFills = barFills
        self.readyIDs = readyIDs
        self.changes = changes
        self.capReached = capReached
        self.at = at
    }
}

/// Turns Health progress into resources and bar fill (D4).
public enum EarningEngine {
    /// `workerCurve[min(workers, count - 1)]`. Zero workers give 0.
    public static func curve(workers: Int, data: GameData) -> Decimal {
        let curve = data.construction.workerCurve
        guard workers > 0, !curve.isEmpty else { return 0 }
        return curve[min(workers, curve.count - 1)]
    }

    public static func apply(
        _ input: SyncInput, state: CityState, paid: PaidProgress, log: StateLog, data: GameData
    ) -> SyncResult {
        var paid = paid
        var payout = ResourceBundle.zero
        var rawFills: [UUID: ResourceBundle] = [:]
        var capReached = Set<ResourceType>()
        let catalog = data.catalog
        let typedInFilter = data.hooks["typedInFilter"]?.on == true
        let overflowOn = data.hooks["ringOverflow"]?.on == true
        // The daily max is about today, the newest day in the input. Older
        // catch-up days that hit the cap must not mark today's resources.
        let today = input.readings.map(\.day).max()

        for reading in input.readings {
            guard reading.goal > 0 else { continue }
            for type in ResourceType.allCases {
                guard let rule = data.rule(for: type), rule.source == reading.source else { continue }
                let raw = reading.total / reading.goal
                let cap = data.earning.cap
                var progress = min(raw, cap)
                if overflowOn, raw > cap {
                    let over = min(raw, data.earning.overflow.maxRaw) - cap
                    progress = cap + over * data.earning.overflow.rate
                }
                if raw >= cap, reading.day == today { capReached.insert(type) }

                let key = PaidKey(source: reading.source, day: reading.day)
                let new = progress - (paid.paid[key] ?? 0)
                guard new > 0 else { continue }

                for (time, part) in split(new, reading, input, typedInFilter) {
                    let at = log.state(at: time)
                    let adds = EffectsEngine.adds(target: type.rawValue, in: at, catalog: catalog)
                    let multiplier = EffectsEngine.multiplier(target: type.rawValue, in: at, catalog: catalog)
                    payout = payout + ResourceBundle([type: (rule.base + adds) * part * multiplier])

                    for b in at.buildings {
                        guard let scaffold = b.scaffold, !scaffold.ready, b.status != .ready else { continue }
                        let fill = rule.base * part * data.construction.assemble
                            * curve(workers: scaffold.workers, data: data)
                        if fill > 0 {
                            rawFills[b.id, default: .zero] = rawFills[b.id, default: .zero] + ResourceBundle([type: fill])
                        }
                    }
                }
                paid.paid[key] = progress
            }
        }

        // Apply the fills to the scaffolds that still exist, capped at each cost.
        var next = state
        next.wallet = next.wallet + payout
        var fills: [UUID: ResourceBundle] = [:]
        for (id, fill) in rawFills {
            guard let i = next.buildings.firstIndex(where: { $0.id == id }),
                  let scaffold = next.buildings[i].scaffold, !scaffold.ready,
                  next.buildings[i].status != .ready else { continue }
            let gathered = (scaffold.gathered + fill).clamped(toMax: scaffold.cost)
            fills[id] = gathered - scaffold.gathered
            next.buildings[i].scaffold?.gathered = gathered
        }

        var changes: [StateChange] = []
        var readyIDs: [UUID] = []
        for b in next.buildings {
            guard let scaffold = b.scaffold, !scaffold.ready, b.status != .ready,
                  !scaffold.cost.isEmpty, scaffold.gathered == scaffold.cost else { continue }
            readyIDs.append(b.id)
            changes.append(.ready(id: b.id))
        }
        next = next.applying(changes)
        return SyncResult(
            state: next, paid: paid, payout: payout, barFills: fills, readyIDs: readyIDs,
            changes: changes, capReached: capReached, at: input.now)
    }

    /// Splits new progress across samples by size, each priced at its start
    /// time. No samples: one part at the last sync time (R3.3, R3.4). With the
    /// typed-in filter on, flagged samples are dropped before the split.
    private static func split(
        _ new: Decimal, _ reading: SourceReading, _ input: SyncInput, _ filter: Bool
    ) -> [(Date, Decimal)] {
        guard !reading.samples.isEmpty else { return [(input.lastSyncAt ?? input.now, new)] }
        let samples = filter ? reading.samples.filter { !$0.userEntered } : reading.samples
        guard !samples.isEmpty else { return [] }
        let sum = samples.reduce(Decimal(0)) { $0 + $1.value }
        if sum <= 0 { return samples.map { ($0.start, new / Decimal(samples.count)) } }
        return samples.map { ($0.start, new * $0.value / sum) }
    }
}
