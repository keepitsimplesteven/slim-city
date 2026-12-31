import Foundation
import SlimCityCore
import SlimCityPersistence

/// The `dock` feature record (design 5.5). Seeded things are never saved: the offers a
/// city sends and the cities' earnings come from the date.
public struct DockRecord: Codable, Equatable, Sendable {
    public var contract: Contract?
    /// At most `negotiationSlots`, counting offers you sent and offers you received.
    public var negotiations: [Negotiation] = []
    /// City offers already taken or skipped, so a catch-up never adds one twice.
    public var handledOfferIds: Set<String> = []
    /// The last day whose city offers were looked at.
    public var lastOfferDay: DayKey?
    /// The "Waiting for <city>" notice was already queued for the running contract.
    public var waitingNotified = false
    /// Finished contracts, kept for the log retention (R7.13).
    public var log: [ContractLogEntry] = []

    public init() {}
}

/// What the caller may tell the player. Slice g maps these to notifications (R11).
public enum DockNotice: Equatable, Sendable {
    case offerArrived(city: String)
    case contractEnded(ContractLogEntry)
    case contractWaiting(city: String)
}

public struct DockSyncResult: Equatable, Sendable {
    /// Contracts that settled in this call, oldest first. Their payout is already in the wallet.
    public var settled: [ContractLogEntry] = []
    public var notices: [DockNotice] = []
}

public enum DockError: Error, Equatable, Sendable {
    case contractRunning
    case slotsFull
    case unknownCity
    case notTradable
    case unknownTerm
    case unknownNegotiation
    /// The negotiation is waiting on the city, not on you.
    case notYourTurn
}

/// The Dock's rules in one place: contracts, negotiations and city offers (R7, R8).
///
/// `afterSync` runs after a live sync has worked out the new city state. Everything else is
/// an action the Dock screen calls. All times come from the caller, never from a clock here.
@MainActor
public final class DockService {
    public static let featureId = "dock"

    private let store: FeatureStore?
    private let data: GameData
    private let partner: PartnerSource
    private let negotiation: NegotiationSource
    private let calendar: Calendar
    private var memory = DockRecord()

    /// - Parameter store: nil keeps the record in memory (previews, tests).
    public init(
        store: PersistenceController? = nil, data: GameData, partner: PartnerSource? = nil,
        negotiation: NegotiationSource = FakeNegotiationSource(), calendar: Calendar = .current
    ) {
        self.store = store.map(FeatureStore.init)
        self.data = data
        self.partner = partner ?? FakePartnerSource(data: data)
        self.negotiation = negotiation
        self.calendar = calendar
    }

    private var rules: DockRules { data.dock }

    /// The saved record, read fresh each time. A deleted Dock leaves nothing behind (R7.16).
    public var record: DockRecord {
        guard let store else { return memory }
        return (try? store.load(Self.featureId, as: DockRecord.self)) ?? DockRecord()
    }

    private func save(_ record: DockRecord) {
        memory = record
        try? store?.save(record, featureId: Self.featureId)
    }

    /// A finished Dock stands in the city. A contract runs only then (R1.3).
    private func isBuilt(in state: CityState) -> Bool {
        state.buildings.contains {
            $0.status == .open && data.catalog.definition(for: $0.definitionID)?.featureId == Self.featureId
        }
    }

    // MARK: After a sync (design 5.5)

    /// Records the sync's events into a running contract, answers due replies, settles an ended
    /// contract into `state.wallet`, expires old offers, and takes the city offers that arrived.
    /// Saves the record once. Does nothing when no Dock stands.
    @discardableResult
    public func afterSync(events: [EarnEvent], now: Date, state: inout CityState) -> DockSyncResult {
        var result = DockSyncResult()
        guard isBuilt(in: state) else { return result }
        var rec = record

        // 1. Replies that are due. The first accepted offer becomes the contract and voids the rest (R8.7).
        if rec.contract == nil,
           let due = rec.negotiations.filter({ $0.turn == .city && ($0.replyDueAt ?? .distantFuture) <= now })
               .min(by: { ($0.replyDueAt ?? .distantFuture) < ($1.replyDueAt ?? .distantFuture) }),
           let offer = due.latest, let signedAt = due.replyDueAt,
           let contract = makeContract(city: due.city, offer: offer, at: signedAt) {
            rec.contract = contract
            rec.negotiations = []
        }

        // 2. Record the events, then settle at the first sync after the end (R7.7, R7.8).
        var lastContractEnd: Date?
        if var contract = rec.contract {
            contract = ContractEngine.record(events, into: contract)
            rec.contract = contract
            lastContractEnd = contract.endsAt
            switch ContractEngine.settle(contract, now: now, partner: partner, rules: rules, calendar: calendar) {
            case nil:
                break
            case .waiting:
                if !rec.waitingNotified {
                    rec.waitingNotified = true
                    result.notices.append(.contractWaiting(city: contract.city))
                }
            case .paid(let resource, let amount, _, let entry):
                state.wallet = state.wallet + ResourceBundle([resource: Decimal(amount)])
                rec.log.append(entry)
                rec.contract = nil
                rec.waitingNotified = false
                result.settled.append(entry)
                result.notices.append(.contractEnded(entry))
            }
        }

        // 3. Offers that waited on you too long close and free their slot (R8.6).
        rec.negotiations.removeAll { $0.turn == .me && ($0.expiresAt ?? .distantFuture) <= now }

        // 4. City offers (R8.4). While a contract runs, or before one ended, none arrive.
        takeCityOffers(into: &rec, now: now, contractEnd: rec.contract == nil ? lastContractEnd : .distantFuture, result: &result)

        // 5. Keep seven days of log and offer ids.
        let cutoff = StateLog.cutoff(now: now, retentionDays: data.logRetentionDays)
        rec.log.removeAll { $0.endedAt < cutoff }
        let cutoffStamp = DayKey(date: cutoff, calendar: calendar).stamp
        rec.handledOfferIds = rec.handledOfferIds.filter { String($0.prefix(10)) >= cutoffStamp }

        save(rec)
        return result
    }

    private func takeCityOffers(
        into rec: inout DockRecord, now: Date, contractEnd: Date?, result: inout DockSyncResult
    ) {
        let today = DayKey(date: now, calendar: calendar)
        let expiry = Double(rules.offerExpiryHours) * 3600
        // An offer older than its expiry is skipped, so earlier days need no look. With no earlier
        // look at all (the Dock was just built), only today counts: it had no offers before it stood.
        let earliest = DayKey(date: now.addingTimeInterval(-expiry), calendar: calendar)
        var day = rec.lastOfferDay.map { max($0, earliest) } ?? today
        while day <= today {
            for scheduled in OfferScheduler.due(on: day, rules: rules, calendar: calendar)
            where scheduled.time <= now && !rec.handledOfferIds.contains(scheduled.id) {
                rec.handledOfferIds.insert(scheduled.id)
                let expiresAt = scheduled.time.addingTimeInterval(expiry)
                guard expiresAt > now,
                      contractEnd.map({ scheduled.time >= $0 }) ?? true,
                      rec.negotiations.count < rules.negotiationSlots
                else { continue }
                rec.negotiations.append(Negotiation(
                    id: scheduled.id, city: scheduled.city,
                    thread: [OfferMessage(by: .city, offer: scheduled.offer, at: scheduled.time)],
                    turn: .me, expiresAt: expiresAt))
                result.notices.append(.offerArrived(city: scheduled.city))
            }
            guard let start = day.startOfDay(in: calendar),
                  let next = calendar.date(byAdding: .day, value: 1, to: start)
            else { break }
            day = DayKey(date: next, calendar: calendar)
        }
        rec.lastOfferDay = today
    }

    // MARK: Actions from the screen (R7.11, R8)

    /// Sends an offer to a city. A fake city accepts after the reply delay (R8.3).
    @discardableResult
    public func send(_ offer: Offer, to city: String, at now: Date) throws -> Negotiation {
        var rec = record
        try checkOffer(offer, city: city)
        guard rec.contract == nil else { throw DockError.contractRunning }
        guard rec.negotiations.count < rules.negotiationSlots else { throw DockError.slotsFull }
        var id = "me|\(Int(now.timeIntervalSince1970))"
        while rec.negotiations.contains(where: { $0.id == id }) { id += "+" }
        let n = Negotiation(
            id: id, city: city, thread: [OfferMessage(by: .me, offer: offer, at: now)], turn: .city,
            replyDueAt: negotiation.reply(to: offer, from: city, sentAt: now, rules: rules).at)
        rec.negotiations.append(n)
        save(rec)
        return n
    }

    /// Accepts and signs a city's offer now. Every other negotiation closes (R8.7).
    public func accept(_ id: String, at now: Date) throws {
        var rec = record
        let n = try waitingOnMe(id, in: rec)
        guard rec.contract == nil else { throw DockError.contractRunning }
        guard let offer = n.latest, let contract = makeContract(city: n.city, offer: offer, at: now) else {
            throw DockError.unknownTerm
        }
        rec.contract = contract
        rec.negotiations = []
        save(rec)
    }

    public func decline(_ id: String) throws {
        var rec = record
        _ = try waitingOnMe(id, in: rec)
        rec.negotiations.removeAll { $0.id == id }
        save(rec)
    }

    /// Answers a city's offer with your own. The fake city accepts it after the delay (R8.5).
    public func counter(_ id: String, with offer: Offer, at now: Date) throws {
        var rec = record
        let n = try waitingOnMe(id, in: rec)
        try checkOffer(offer, city: n.city)
        guard let index = rec.negotiations.firstIndex(where: { $0.id == id }) else { throw DockError.unknownNegotiation }
        rec.negotiations[index].thread.append(OfferMessage(by: .me, offer: offer, at: now))
        rec.negotiations[index].turn = .city
        rec.negotiations[index].expiresAt = nil
        rec.negotiations[index].replyDueAt = negotiation.reply(to: offer, from: n.city, sentAt: now, rules: rules).at
        save(rec)
    }

    /// Closes an open negotiation of either kind (R8.8).
    public func cancelNegotiation(_ id: String) throws {
        var rec = record
        guard rec.negotiations.contains(where: { $0.id == id }) else { throw DockError.unknownNegotiation }
        rec.negotiations.removeAll { $0.id == id }
        save(rec)
    }

    /// Ends the running contract. Nothing is paid (R7.11).
    public func cancelContract() {
        var rec = record
        guard rec.contract != nil else { return }
        rec.contract = nil
        rec.waitingNotified = false
        save(rec)
    }

    // MARK: Helpers

    private func waitingOnMe(_ id: String, in rec: DockRecord) throws -> Negotiation {
        guard let n = rec.negotiations.first(where: { $0.id == id }) else { throw DockError.unknownNegotiation }
        guard n.turn == .me else { throw DockError.notYourTurn }
        return n
    }

    private func checkOffer(_ offer: Offer, city: String) throws {
        guard rules.cities.contains(where: { $0.id == city }) else { throw DockError.unknownCity }
        guard rules.tradable.contains(offer.need.rawValue), rules.tradable.contains(offer.offer.rawValue) else {
            throw DockError.notTradable
        }
        guard rules.terms.indices.contains(offer.termIndex) else { throw DockError.unknownTerm }
    }

    private func makeContract(city: String, offer: Offer, at time: Date) -> Contract? {
        guard rules.terms.indices.contains(offer.termIndex) else { return nil }
        return Contract(city: city, offer: offer, signedAt: time, termHours: rules.terms[offer.termIndex].hours)
    }
}
