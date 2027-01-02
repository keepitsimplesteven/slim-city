import Foundation

/// One message in a negotiation thread.
public struct OfferMessage: Equatable, Codable, Sendable {
    public enum Author: String, Codable, Sendable { case me, city }

    public let by: Author
    public let offer: Offer
    public let at: Date

    public init(by: Author, offer: Offer, at: Date) {
        self.by = by
        self.offer = offer
        self.at = at
    }
}

/// One open offer thread with one city (R8). You may hold `negotiationSlots` of them.
public struct Negotiation: Equatable, Codable, Sendable, Identifiable {
    public enum Turn: String, Codable, Sendable {
        /// You sent the last offer and wait for a reply.
        case city
        /// A city's offer waits on you.
        case me
    }

    /// `me|<seconds>` for an offer you started, `<day>#<n>` for a city's.
    public let id: String
    public let city: String
    public var thread: [OfferMessage]
    public var turn: Turn
    /// When a fake reply to your last offer is due. Set while `turn` is `.city`.
    public var replyDueAt: Date?
    /// When an offer waiting on you lapses. Set while `turn` is `.me`.
    public var expiresAt: Date?

    public init(
        id: String, city: String, thread: [OfferMessage], turn: Turn, replyDueAt: Date? = nil,
        expiresAt: Date? = nil
    ) {
        self.id = id
        self.city = city
        self.thread = thread
        self.turn = turn
        self.replyDueAt = replyDueAt
        self.expiresAt = expiresAt
    }

    /// The newest offer in the thread.
    public var latest: Offer? { thread.last?.offer }
}

/// What a city does with an offer you sent, and when (R8.3, R8.9).
public struct NegotiationReply: Equatable, Sendable {
    /// The fake city only ever accepts. No decline, no counter, no reason (R8.3).
    public enum Action: Equatable, Sendable { case accept }

    public let action: Action
    public let at: Date

    public init(action: Action, at: Date) {
        self.action = action
        self.at = at
    }
}

/// The seam for negotiation (R8.9). A real server would carry real players.
public protocol NegotiationSource: Sendable {
    func reply(to offer: Offer, from city: String, sentAt: Date, rules: DockRules) -> NegotiationReply
}

/// Always accepts, `replyDelaySeconds` after the offer was sent (R8.3). A counter you send
/// to a city's offer gets the same answer (R8.5).
public struct FakeNegotiationSource: NegotiationSource {
    public init() {}

    public func reply(to offer: Offer, from city: String, sentAt: Date, rules: DockRules) -> NegotiationReply {
        NegotiationReply(action: .accept, at: sentAt.addingTimeInterval(Double(rules.replyDelaySeconds)))
    }
}

/// An offer a city sends on a given day (R8.4).
public struct ScheduledOffer: Equatable, Sendable, Identifiable {
    /// `<yyyy-MM-dd>#<n>`.
    public let id: String
    public let time: Date
    public let city: String
    public let offer: Offer
}

/// Which city offers what, and when, worked out from the date alone, so every phone
/// gets the same offers and nothing is saved (R8.4).
public enum OfferScheduler {
    /// One to two offers (`offersPerDay`) in the active hours, oldest first. The city
    /// gives its strongest tradable resource (your `need`) and asks for its weakest (your `offer`).
    public static func due(on day: DayKey, rules: DockRules, calendar: Calendar) -> [ScheduledOffer] {
        guard !rules.cities.isEmpty, !rules.terms.isEmpty, rules.activeHours.to > rules.activeHours.from,
              rules.offersPerDay.max >= rules.offersPerDay.min, rules.offersPerDay.max > 0,
              let start = day.startOfDay(in: calendar)
        else { return [] }
        let tradable = rules.tradable.compactMap(ResourceType.init(rawValue:))
        guard !tradable.isEmpty else { return [] }
        var random = SeededRandom(seed: "offers|\(day.stamp)")
        let count = random.int(in: rules.offersPerDay.min...rules.offersPerDay.max)
        var offers: [ScheduledOffer] = []
        for n in 1...count {
            let minute = random.int(in: (rules.activeHours.from * 60)...(rules.activeHours.to * 60 - 1))
            let city = rules.cities[random.int(in: 0...(rules.cities.count - 1))]
            let termIndex = random.int(in: 0...(rules.terms.count - 1))
            let (strongest, weakest) = extremes(of: city, among: tradable)
            guard let time = calendar.date(byAdding: .minute, value: minute, to: start) else { continue }
            offers.append(ScheduledOffer(
                id: "\(day.stamp)#\(n)", time: time, city: city.id,
                offer: Offer(need: strongest, offer: weakest, termIndex: termIndex)))
        }
        return offers.sorted { $0.time < $1.time }
    }

    /// The highest and the lowest profile among the tradable resources. A tie keeps the
    /// earlier one in the data's `tradable` order.
    private static func extremes(of city: CityRule, among tradable: [ResourceType]) -> (ResourceType, ResourceType) {
        func value(_ r: ResourceType) -> Decimal { city.profile[r.rawValue] ?? 0 }
        var strongest = tradable[0]
        var weakest = tradable[0]
        for r in tradable.dropFirst() {
            if value(r) > value(strongest) { strongest = r }
            if value(r) < value(weakest) { weakest = r }
        }
        return (strongest, weakest)
    }
}
