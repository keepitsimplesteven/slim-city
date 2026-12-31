import Foundation

/// Three fields: what you need, what you offer, and for how long (R7.1, R8.1).
/// No amount appears anywhere: the amounts come from the partner and the term's share.
public struct Offer: Equatable, Codable, Sendable {
    /// The resource you receive.
    public let need: ResourceType
    /// The resource you send.
    public let offer: ResourceType
    /// Index into `dock.terms`.
    public let termIndex: Int

    public init(need: ResourceType, offer: ResourceType, termIndex: Int) {
        self.need = need
        self.offer = offer
        self.termIndex = termIndex
    }
}

/// A signed trade (R7). `termHours` is copied from data at signing, so a running
/// contract keeps its length if the data is tuned later.
public struct Contract: Equatable, Codable, Sendable {
    public let city: String
    public let offer: Offer
    public let signedAt: Date
    public let termHours: Int
    /// Your earnings inside the window, per resource, added up at each sync (R7.7).
    public var sent: [ResourceType: Decimal]

    public init(city: String, offer: Offer, signedAt: Date, termHours: Int, sent: [ResourceType: Decimal] = [:]) {
        self.city = city
        self.offer = offer
        self.signedAt = signedAt
        self.termHours = termHours
        self.sent = sent
    }

    public var endsAt: Date { signedAt.addingTimeInterval(Double(termHours) * 3600) }
}

/// One finished contract, kept for the log retention (R7.13). Carries the city name
/// so the log and the daily summary read without the data file.
public struct ContractLogEntry: Equatable, Codable, Sendable {
    public let city: String
    public let cityName: String
    public let termHours: Int
    public let sentResource: ResourceType
    public let sentAmount: Int
    public let receivedResource: ResourceType
    public let receivedAmount: Int
    public let endedAt: Date

    public init(
        city: String, cityName: String, termHours: Int, sentResource: ResourceType, sentAmount: Int,
        receivedResource: ResourceType, receivedAmount: Int, endedAt: Date
    ) {
        self.city = city
        self.cityName = cityName
        self.termHours = termHours
        self.sentResource = sentResource
        self.sentAmount = sentAmount
        self.receivedResource = receivedResource
        self.receivedAmount = receivedAmount
        self.endedAt = endedAt
    }

    /// "You sent 25 wood to Ironhaven" (R7.14).
    public var sentLine: String { "You sent \(sentAmount) \(sentResource.rawValue) to \(cityName)" }
    /// "You received 7 stone from Ironhaven" (R7.14).
    public var receivedLine: String { "You received \(receivedAmount) \(receivedResource.rawValue) from \(cityName)" }
}

public enum Settlement: Equatable, Sendable {
    case paid(resource: ResourceType, amount: Int, sent: Int, log: ContractLogEntry)
    /// The partner has not finished reporting. The payout is held (R7.10).
    case waiting
}

public enum ContractEngine {
    /// The contract with the events of one sync added that fall inside its window,
    /// both ends included. An event keeps its own time, so a late Watch sample with an
    /// old time still counts when it arrives after the end (R7.7, R7.8).
    public static func record(_ events: [EarnEvent], into contract: Contract) -> Contract {
        var result = contract
        let end = contract.endsAt
        for e in events where e.time >= contract.signedAt && e.time <= end {
            result.sent[e.resource, default: 0] += e.amount
        }
        return result
    }

    /// Nil while the term runs. At or after the end it asks the partner and returns the
    /// payout, or `.waiting` when the answer is not final (R7.8 to R7.10).
    public static func settle(
        _ contract: Contract, now: Date, partner: PartnerSource, rules: DockRules, calendar: Calendar
    ) -> Settlement? {
        let end = contract.endsAt
        guard now >= end, rules.terms.indices.contains(contract.offer.termIndex) else { return nil }
        let share = rules.terms[contract.offer.termIndex].share
        let answer = partner.earned(
            city: contract.city, resource: contract.offer.need, from: contract.signedAt, to: end, calendar: calendar)
        guard answer.isFinal else { return .waiting }
        let received = roundHalfUp(answer.amount * share)
        let sent = roundHalfUp((contract.sent[contract.offer.offer] ?? 0) * share)
        let name = partner.cities().first { $0.id == contract.city }?.name ?? contract.city
        let entry = ContractLogEntry(
            city: contract.city, cityName: name, termHours: contract.termHours,
            sentResource: contract.offer.offer, sentAmount: sent,
            receivedResource: contract.offer.need, receivedAmount: received, endedAt: end)
        return .paid(resource: contract.offer.need, amount: received, sent: sent, log: entry)
    }

    /// The "so far" figures for the contract screen (R9.5): what the city has earned up to
    /// `min(now, end)` and what you have earned so far, each times the term's share, whole
    /// units. `isFinal` is false while the partner is still reporting.
    public static func progress(
        _ contract: Contract, now: Date, partner: PartnerSource, rules: DockRules, calendar: Calendar
    ) -> (sent: Int, received: Int, isFinal: Bool) {
        guard rules.terms.indices.contains(contract.offer.termIndex) else { return (0, 0, true) }
        let share = rules.terms[contract.offer.termIndex].share
        let answer = partner.earned(
            city: contract.city, resource: contract.offer.need, from: contract.signedAt,
            to: min(now, contract.endsAt), calendar: calendar)
        return (
            roundHalfUp((contract.sent[contract.offer.offer] ?? 0) * share),
            roundHalfUp(answer.amount * share), answer.isFinal)
    }

    /// Whole units, halves up (R7.5).
    static func roundHalfUp(_ value: Decimal) -> Int {
        var exact = value
        var rounded = Decimal()
        NSDecimalRound(&rounded, &exact, 0, .plain)
        return NSDecimalNumber(decimal: rounded).intValue
    }
}
