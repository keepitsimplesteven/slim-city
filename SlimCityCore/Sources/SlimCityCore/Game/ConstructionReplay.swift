import Foundation

/// What `ConstructionReplay.run` produced.
public struct ReplayResult: Equatable, Sendable {
    /// The city at `to`: wallet and scaffold bars updated, finished scaffolds ready.
    public let state: CityState
    public let food: FoodState
    public let foodReport: FoodReport
    /// `.ready` at the true fill time, then one `.earned` and one `.pulled` per
    /// scaffold, stamped at `to`. The caller appends them to the state log.
    public let changes: [TimedChange]
    /// Store this as the next `from`.
    public let lastPullAt: Date
    /// Earned resources no scaffold could take; they went to the stockpile.
    public let earnedToStock: ResourceBundle
}

/// Walks the timeline from `from` to `to` (R7). Earned resources go to open
/// scaffolds first (R3), workers pull from the stockpile (R6), and people eat
/// on the same clock. Pure and deterministic: one call from t0 to t8 gives the
/// same city as eight calls of one hour, given the same events.
public enum ConstructionReplay {
    private static let secondsPerDay: Decimal = 86_400
    /// Amounts closer than this are the same amount (Decimal division is inexact).
    private static let epsilon = Decimal(sign: .plus, exponent: -20, significand: 1)

    private enum Entry {
        case earn(EarnEvent)
        case food(Date)
    }

    public static func run(
        _ state: CityState, events: [EarnEvent], food: FoodState, from: Date, to: Date,
        data: GameData, mode: ConstructionMode = .timed
    ) -> ReplayResult {
        var cur = state
        var food = food
        var foodReport = FoodReport()
        var earnedToStock = ResourceBundle.zero
        var earnedTotals: [UUID: ResourceBundle] = [:]
        var pulledTotals: [UUID: ResourceBundle] = [:]
        var changes: [TimedChange] = []
        let total = seconds(max(0, to.timeIntervalSince(from)))
        var now: Decimal = 0

        // MARK: the timeline: earn events, then food ticks at equal times

        func offset(_ date: Date) -> Decimal { min(total, max(0, seconds(date.timeIntervalSince(from)))) }
        var timeline: [(at: Decimal, rank: Int, index: Int, entry: Entry)] = []
        for (i, e) in events.enumerated() where e.amount > 0 { timeline.append((offset(e.time), 0, i, .earn(e))) }
        let interval = Double(data.people.foodIntervalMinutes) * 60
        var lastTick: Date?
        if interval > 0 {
            let walked = max(0, Int((to.timeIntervalSince(food.lastFoodAt) / interval).rounded(.down)))
            let maxIntervals = Int(Double(data.earning.catchUpDays) * 86_400 / interval)
            let skipped = max(0, walked - maxIntervals)
            for k in (skipped + 1)..<max(skipped + 1, walked + 1) {
                let end = food.lastFoodAt.addingTimeInterval(Double(k) * interval)
                timeline.append((offset(end), 1, k, .food(end)))
            }
            if walked > 0 { lastTick = food.lastFoodAt.addingTimeInterval(Double(walked) * interval) }
        }
        timeline.sort { ($0.at, $0.rank, $0.index) < ($1.at, $1.rank, $1.index) }

        // MARK: helpers over `cur`

        func openIndices() -> [Int] {
            cur.buildings.indices.filter { i in
                guard let s = cur.buildings[i].scaffold else { return false }
                return !s.ready && cur.buildings[i].status != .ready && !s.cost.isEmpty
            }
        }
        func need(_ i: Int, _ r: ResourceType) -> Decimal {
            guard let s = cur.buildings[i].scaffold else { return 0 }
            let missing = s.cost[r] - s.gathered[r]
            return missing < epsilon ? 0 : missing
        }
        /// What workers may pull: the stock, less the food kept for people.
        func rawFree(_ r: ResourceType) -> Decimal {
            let reserve = data.construction.reserveResources.contains(r.rawValue) && r == .food
                ? FoodService.intervalNeed(cur, data: data) : 0
            return cur.wallet[r] - reserve
        }
        func available(_ r: ResourceType) -> Decimal {
            let free = rawFree(r)
            return free < epsilon ? 0 : free
        }
        func perDay(_ i: Int, _ r: ResourceType) -> Decimal {
            guard let s = cur.buildings[i].scaffold else { return 0 }
            return (data.construction.pullPerDay[r.rawValue] ?? 0) * EarningEngine.curve(workers: s.workers, data: data)
        }
        func markReady(at time: Decimal) {
            for i in openIndices() {
                guard ResourceType.allCases.allSatisfy({ need(i, $0) == 0 }) else { continue }
                let id = cur.buildings[i].id
                cur.apply(.ready(id: id))
                changes.append(TimedChange(time: from.addingTimeInterval(double(time)), change: .ready(id: id)))
            }
        }
        func add(_ amount: ResourceBundle, to i: Int) {
            let before = cur.buildings[i].scaffold?.gathered ?? .zero
            let cost = cur.buildings[i].scaffold?.cost ?? .zero
            cur.buildings[i].scaffold?.gathered = (before + amount).clamped(toMax: cost)
        }

        // MARK: pulling between two timeline points

        func advance(to limit: Decimal) {
            while now < limit {
                let open = mode == .timed ? openIndices() : []
                var active: [(i: Int, r: ResourceType, rate: Decimal)] = []
                for i in open {
                    for r in ResourceType.allCases {
                        let rate = perDay(i, r)
                        if rate > 0, need(i, r) > 0, available(r) > 0 { active.append((i, r, rate)) }
                    }
                }
                if active.isEmpty { now = limit; return }
                // The next breakpoint: a scaffold's need or a stock reaching 0.
                var dt = limit - now
                for a in active { dt = min(dt, need(a.i, a.r) * secondsPerDay / a.rate) }
                for r in ResourceType.allCases {
                    let rates = active.filter { $0.r == r }.reduce(Decimal(0)) { $0 + $1.rate }
                    if rates > 0 { dt = min(dt, available(r) * secondsPerDay / rates) }
                }
                for r in ResourceType.allCases {
                    let group = active.filter { $0.r == r }
                    guard !group.isEmpty else { continue }
                    var amounts = group.map { min(need($0.i, r), $0.rate * dt / secondsPerDay) }
                    let sum = amounts.reduce(0, +)
                    let stock = available(r)
                    // Never take more than the stock; when it runs dry, take all of it.
                    if sum > stock { amounts = amounts.map { $0 * stock / sum } }
                    defer {
                        // Drop dust left by Decimal division so an emptied stock is exactly empty.
                        let dust = rawFree(r)
                        if dust > 0, dust < epsilon { cur.wallet = cur.wallet - ResourceBundle([r: dust]) }
                    }
                    for (k, a) in group.enumerated() where amounts[k] > 0 {
                        let bundle = ResourceBundle([r: amounts[k]])
                        add(bundle, to: a.i)
                        cur.wallet = cur.wallet - bundle
                        pulledTotals[cur.buildings[a.i].id, default: .zero] = pulledTotals[cur.buildings[a.i].id, default: .zero] + bundle
                    }
                }
                now += dt
                markReady(at: now)
            }
        }

        // MARK: earning (R3)

        func earn(_ e: EarnEvent) {
            var amount = e.amount
            let r = e.resource
            if r == .food, data.construction.reserveResources.contains("food") {
                let top = min(amount, max(0, FoodService.intervalNeed(cur, data: data) - cur.wallet[.food]))
                cur.wallet = cur.wallet + ResourceBundle(food: top)
                amount -= top
            }
            if mode == .timed, amount > 0 {
                let candidates = openIndices().filter { need($0, r) > 0 }
                let items = candidates.map { i in
                    Allocator.Item(
                        id: cur.buildings[i].id,
                        weight: Decimal(cur.buildings[i].scaffold?.workers ?? 0) + data.construction.scaffoldBaseWeight,
                        cap: need(i, r))
                }
                let split = Allocator.split(amount, among: items, precision: data.construction.precision)
                for (k, i) in candidates.enumerated() where split.shares[k] > 0 {
                    let bundle = ResourceBundle([r: split.shares[k]])
                    add(bundle, to: i)
                    earnedTotals[cur.buildings[i].id, default: .zero] = earnedTotals[cur.buildings[i].id, default: .zero] + bundle
                }
                amount = split.leftover
            }
            if amount > 0 {
                let bundle = ResourceBundle([r: amount])
                cur.wallet = cur.wallet + bundle
                earnedToStock = earnedToStock + bundle
            }
        }

        // MARK: walk

        for item in timeline {
            advance(to: item.at)
            switch item.entry {
            case .earn(let e):
                earn(e)
                markReady(at: item.at)
            case .food(let end):
                let one = FoodService.step(interval: end, state: cur, food: food, data: data)
                cur = one.state
                food = one.food
                foodReport.eaten += one.report.eaten
                foodReport.intervals += one.report.intervals
                foodReport.shortage = foodReport.shortage || one.report.shortage
                foodReport.graceStarted = foodReport.graceStarted || one.report.graceStarted
                foodReport.penaltyDue = foodReport.penaltyDue || one.report.penaltyDue
            }
        }
        advance(to: total)
        if let lastTick { food.lastFoodAt = lastTick }

        // One aggregated change per scaffold per cause, at `to`, in placement order.
        for b in cur.buildings {
            if let amount = earnedTotals[b.id], !amount.isEmpty {
                changes.append(TimedChange(time: to, change: .earned(id: b.id, amount: amount)))
            }
            if let amount = pulledTotals[b.id], !amount.isEmpty {
                changes.append(TimedChange(time: to, change: .pulled(id: b.id, amount: amount)))
            }
        }
        return ReplayResult(
            state: cur, food: food, foodReport: foodReport, changes: changes,
            lastPullAt: to, earnedToStock: earnedToStock)
    }

    /// Seconds as an exact decimal, to the millisecond.
    private static func seconds(_ value: Double) -> Decimal { Decimal((value * 1000).rounded()) / 1000 }

    private static func double(_ value: Decimal) -> Double { NSDecimalNumber(decimal: value).doubleValue }
}
