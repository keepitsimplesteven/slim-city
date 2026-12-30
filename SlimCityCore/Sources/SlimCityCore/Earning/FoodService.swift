import Foundation

/// Where the food walk stopped, and whether a grace day is running.
public struct FoodState: Equatable, Codable, Sendable {
    /// The end of the last interval that was walked.
    public var lastFoodAt: Date
    /// When the first unpaid interval of the current shortage ended.
    public var graceStartedAt: Date?

    public init(lastFoodAt: Date, graceStartedAt: Date? = nil) {
        self.lastFoodAt = lastFoodAt
        self.graceStartedAt = graceStartedAt
    }
}

/// What the walk did, for the collected modal and the badges.
public struct FoodReport: Equatable, Sendable {
    public var eaten: Decimal = 0
    /// At least one interval could not be paid in full.
    public var shortage = false
    /// A grace day started during this walk.
    public var graceStarted = false
    /// The grace day ran out while food was still short and the penalty hook is
    /// on. The penalty is undecided, so nothing is applied (R8.6).
    public var penaltyDue = false
    /// Intervals walked.
    public var intervals = 0

    public init() {}
}

/// Food eaten at regular intervals (R8). Pure.
///
/// shortcut: every missed interval uses the people and buildings as they are
/// now, not as they were during the gap. Upgrade to replaying the state log if
/// that matters.
public enum FoodService {
    public static func consume(
        to now: Date, state: CityState, food: FoodState, data: GameData
    ) -> (state: CityState, food: FoodState, report: FoodReport) {
        let interval = Double(data.people.foodIntervalMinutes) * 60
        var state = state
        var food = food
        var report = FoodReport()
        guard interval > 0 else { return (state, food, report) }

        let walked = max(0, Int((now.timeIntervalSince(food.lastFoodAt) / interval).rounded(.down)))
        let maxIntervals = Int(Double(data.earning.catchUpDays) * 86_400 / interval)
        let skipped = max(0, walked - maxIntervals)
        let origin = food.lastFoodAt

        for k in (skipped + 1)..<max(skipped + 1, walked + 1) {
            let end = origin.addingTimeInterval(Double(k) * interval)
            let one = step(interval: end, state: state, food: food, data: data)
            state = one.state
            food = one.food
            report.eaten += one.report.eaten
            report.intervals += one.report.intervals
            report.shortage = report.shortage || one.report.shortage
            report.graceStarted = report.graceStarted || one.report.graceStarted
            report.penaltyDue = report.penaltyDue || one.report.penaltyDue
        }
        food.lastFoodAt = origin.addingTimeInterval(Double(walked) * interval)
        return (state, food, report)
    }

    /// One interval that ends at `end`: people eat what the wallet has, up to
    /// their need. Starts, keeps or ends the grace day. Sets `lastFoodAt` to `end`.
    public static func step(
        interval end: Date, state: CityState, food: FoodState, data: GameData
    ) -> (state: CityState, food: FoodState, report: FoodReport) {
        var state = state
        var food = food
        var report = FoodReport()
        let need = intervalNeed(state, data: data)
        let eaten = min(state.wallet[.food], need)
        state.wallet = state.wallet - ResourceBundle(food: eaten)
        report.eaten = eaten
        report.intervals = 1
        if eaten < need {
            report.shortage = true
            if food.graceStartedAt == nil {
                food.graceStartedAt = end
                report.graceStarted = true
            } else if let start = food.graceStartedAt,
                      end >= start.addingTimeInterval(Double(data.people.graceDays) * 86_400),
                      data.hooks["foodPenalty"]?.on == true {
                report.penaltyDue = true
            }
        } else {
            food.graceStartedAt = nil
        }
        food.lastFoodAt = end
        return (state, food, report)
    }

    /// Food one interval takes: working people and free people at their own
    /// rates, times the `foodDrain` multiplier (1 with none).
    public static func intervalNeed(_ state: CityState, data: GameData) -> Decimal {
        let people = People.summary(state, data: data)
        let working = max(0, min(people.total, people.stationed + people.working))
        let free = max(0, people.total - working)
        let daily = Decimal(working) * data.people.foodPerPersonDay + Decimal(free) * data.people.freeFoodPerPersonDay
        let drain = EffectsEngine.multiplier(
            target: "foodDrain", in: state, catalog: data.catalog, layout: CityLayout.make(state, data: data))
        return daily * drain * Decimal(data.people.foodIntervalMinutes) / 1440
    }
}
