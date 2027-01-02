import Foundation

/// What a partner city earned in a window, and whether the answer is settled (R6.4).
public struct EarnedAnswer: Equatable, Sendable {
    public let amount: Decimal
    /// False when the partner has not finished reporting: the payout is held (R7.10).
    public let isFinal: Bool

    public init(amount: Decimal, isFinal: Bool) {
        self.amount = amount
        self.isFinal = isFinal
    }
}

/// The seam between the Dock and whoever plays the partner (R6.4). The fake source
/// computes the answer; a real server would replace it. Nothing outside this seam
/// knows which one is used.
public protocol PartnerSource: Sendable {
    func cities() -> [CityRule]
    /// What `city` earned of `resource` between `from` and `to`.
    func earned(city: String, resource: ResourceType, from: Date, to: Date, calendar: Calendar) -> EarnedAnswer
}

/// Four simulated cities from data (R6.1, R6.2, R6.3). A pure function of its inputs,
/// so every phone gets the same answer and nothing is saved.
public struct FakePartnerSource: PartnerSource {
    private let data: GameData

    public init(data: GameData) { self.data = data }

    public func cities() -> [CityRule] { data.dock.cities }

    /// `ring base x profile x cityMultiplier x wobble` for one local day, before the
    /// active-hours fraction (R6.2). Zero for an unknown city or resource.
    public func dayTotal(city id: String, resource: ResourceType, day: DayKey) -> Decimal {
        guard let city = data.dock.cities.first(where: { $0.id == id }),
              let base = data.rule(for: resource)?.base,
              let profile = city.profile[resource.rawValue]
        else { return 0 }
        var random = SeededRandom(seed: "wobble|\(id)|\(resource.rawValue)|\(day.stamp)")
        let wobble = 1 + data.dock.wobble * (2 * random.unit() - 1)
        return base * profile * city.multiplier * wobble
    }

    public func earned(
        city: String, resource: ResourceType, from: Date, to: Date, calendar: Calendar
    ) -> EarnedAnswer {
        guard to > from else { return EarnedAnswer(amount: 0, isFinal: true) }
        let hours = data.dock.activeHours
        let span = Decimal(hours.to - hours.from) * 3600
        guard span > 0 else { return EarnedAnswer(amount: 0, isFinal: true) }
        var total: Decimal = 0
        var dayStart = calendar.startOfDay(for: from)
        while dayStart < to {
            guard let open = calendar.date(byAdding: .hour, value: hours.from, to: dayStart),
                  let close = calendar.date(byAdding: .hour, value: hours.to, to: dayStart),
                  let next = calendar.date(byAdding: .day, value: 1, to: dayStart)
            else { break }
            let overlap = min(close, to).timeIntervalSince(max(open, from))
            if overlap > 0 {
                let fraction = Decimal(overlap) / span
                total += dayTotal(city: city, resource: resource, day: DayKey(date: dayStart, calendar: calendar)) * fraction
            }
            dayStart = next
        }
        return EarnedAnswer(amount: total, isFinal: true)
    }
}
