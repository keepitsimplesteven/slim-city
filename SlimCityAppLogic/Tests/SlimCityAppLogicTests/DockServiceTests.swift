import Testing
import Foundation
@testable import SlimCityAppLogic
import SlimCityCore
import SlimCityPersistence

private let data: GameData = { try! GameData.loadAllPlains() }()
private var utc: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}
private let day0 = DayKey(year: 2026, month: 3, day: 15)
private let midnight = day0.startOfDay(in: utc)!
/// `h` hours after midnight UTC of 2026-03-15; `day` shifts whole days.
private func at(_ h: Double, day: Int = 0) -> Date { midnight.addingTimeInterval((Double(day) * 24 + h) * 3600) }

private let hall = PlacedBuilding(definitionID: "hall", anchor: GridPosition(column: -4, row: -4), status: .open)
private let dock = PlacedBuilding(definitionID: "dock", anchor: GridPosition(column: 5, row: -1), status: .open)
private func city(dockBuilt: Bool = true, wallet: ResourceBundle = ResourceBundle()) -> CityState {
    CityState(wallet: wallet, buildings: dockBuilt ? [hall, dock] : [hall])
}

private let toIronhaven = Offer(need: .stone, offer: .wood, termIndex: 0)      // 24 hours
private let toGreenmere = Offer(need: .food, offer: .wood, termIndex: 0)

/// A partner that answers a fixed amount, or pending.
private struct StubPartner: PartnerSource {
    var amount: Decimal
    var isFinal = true
    func cities() -> [CityRule] { data.dock.cities }
    func earned(city: String, resource: ResourceType, from: Date, to: Date, calendar: Calendar) -> EarnedAnswer {
        EarnedAnswer(amount: amount, isFinal: isFinal)
    }
}

@MainActor
@Suite("DockService (R7.11 to R7.16, R8)")
struct DockServiceTests {
    private func service(
        store: PersistenceController? = nil, partner: PartnerSource? = nil
    ) throws -> (DockService, PersistenceController) {
        let s = try store ?? PersistenceController(inMemory: true)
        return (DockService(store: s, data: data, partner: partner, calendar: utc), s)
    }

    private func event(_ r: ResourceType, _ amount: Decimal, _ t: Date) -> EarnEvent {
        EarnEvent(time: t, resource: r, amount: amount, day: DayKey(date: t, calendar: utc))
    }

    /// Signs a contract through the real path: send, then a sync after the reply delay.
    private func signed(_ svc: DockService, offer: Offer = toIronhaven, city cityId: String = "ironhaven", at t: Date) {
        _ = try! svc.send(offer, to: cityId, at: t)
        var state = city()
        svc.afterSync(events: [], now: t.addingTimeInterval(6), state: &state)
    }

    // MARK: Sending and accepting

    @Test("a sent offer is accepted after the reply delay and becomes the contract")
    func sendAccepted() throws {
        let (svc, _) = try service()
        let t = at(2)                                         // before any city offer can arrive
        let n = try svc.send(toIronhaven, to: "ironhaven", at: t)
        #expect(n.turn == .city)
        #expect(n.replyDueAt == t.addingTimeInterval(5))
        var state = city()
        svc.afterSync(events: [], now: t.addingTimeInterval(4), state: &state)
        #expect(svc.record.contract == nil)                   // not yet
        svc.afterSync(events: [], now: t.addingTimeInterval(6), state: &state)
        let contract = try #require(svc.record.contract)
        #expect(contract.signedAt == t.addingTimeInterval(5))
        #expect(contract.city == "ironhaven")
        #expect(contract.termHours == 24)
        #expect(svc.record.negotiations.isEmpty)
    }

    @Test("the first accepted contract voids every other open negotiation")
    func acceptVoidsOthers() throws {
        let (svc, _) = try service()
        let t = at(2)
        _ = try svc.send(toIronhaven, to: "ironhaven", at: t)
        _ = try svc.send(toGreenmere, to: "greenmere", at: t.addingTimeInterval(1))
        _ = try svc.send(toGreenmere, to: "goldcrest", at: t.addingTimeInterval(2))
        var state = city()
        svc.afterSync(events: [], now: t.addingTimeInterval(60), state: &state)
        #expect(svc.record.contract?.city == "ironhaven")     // the earliest reply
        #expect(svc.record.negotiations.isEmpty)
    }

    @Test("accepting a city's offer signs now and voids the rest")
    func acceptCityOffer() throws {
        let (svc, _) = try service()
        var state = city()
        svc.afterSync(events: [], now: at(23), state: &state)
        let incoming = svc.record.negotiations
        #expect(!incoming.isEmpty)
        let first = try #require(incoming.first)
        try svc.accept(first.id, at: at(23.5))
        let contract = try #require(svc.record.contract)
        #expect(contract.signedAt == at(23.5))
        #expect(contract.city == first.city)
        #expect(contract.offer == first.latest)
        #expect(svc.record.negotiations.isEmpty)
    }

    @Test("a counter is accepted after the delay")
    func counterAccepted() throws {
        let (svc, _) = try service()
        var state = city()
        svc.afterSync(events: [], now: at(23), state: &state)
        let first = try #require(svc.record.negotiations.first)
        let mine = Offer(need: .wood, offer: .food, termIndex: 2)
        try svc.counter(first.id, with: mine, at: at(23.2))
        #expect(svc.record.negotiations.first?.turn == .city)
        svc.afterSync(events: [], now: at(23.2).addingTimeInterval(6), state: &state)
        #expect(svc.record.contract?.offer == mine)
        #expect(svc.record.contract?.termHours == 72)
    }

    @Test("decline closes the thread and frees the slot; cancel closes any thread")
    func declineAndCancel() throws {
        let (svc, _) = try service()
        var state = city()
        svc.afterSync(events: [], now: at(23), state: &state)
        let first = try #require(svc.record.negotiations.first)
        try svc.decline(first.id)
        #expect(!svc.record.negotiations.contains { $0.id == first.id })
        let mine = try svc.send(toIronhaven, to: "ironhaven", at: at(23.1))
        try svc.cancelNegotiation(mine.id)
        #expect(!svc.record.negotiations.contains { $0.id == mine.id })
        #expect(throws: DockError.unknownNegotiation) { try svc.cancelNegotiation(mine.id) }
    }

    @Test("you cannot accept or decline a thread that waits on the city")
    func notYourTurn() throws {
        let (svc, _) = try service()
        let n = try svc.send(toIronhaven, to: "ironhaven", at: at(2))
        #expect(throws: DockError.notYourTurn) { try svc.accept(n.id, at: at(2)) }
        #expect(throws: DockError.notYourTurn) { try svc.decline(n.id) }
    }

    @Test("an offer must use food, wood or stone, a known city and a known term")
    func validation() throws {
        let (svc, _) = try service()
        #expect(throws: DockError.notTradable) { try svc.send(Offer(need: .gold, offer: .wood, termIndex: 0), to: "ironhaven", at: at(2)) }
        #expect(throws: DockError.notTradable) { try svc.send(Offer(need: .food, offer: .gold, termIndex: 0), to: "ironhaven", at: at(2)) }
        #expect(throws: DockError.unknownCity) { try svc.send(toIronhaven, to: "atlantis", at: at(2)) }
        #expect(throws: DockError.unknownTerm) { try svc.send(Offer(need: .food, offer: .wood, termIndex: 3), to: "ironhaven", at: at(2)) }
        _ = try svc.send(Offer(need: .wood, offer: .wood, termIndex: 0), to: "ironhaven", at: at(2))   // same resource both ways is fine
    }

    // MARK: Slots

    @Test("slots cap at three: you cannot send a fourth offer")
    func sendCap() throws {
        let (svc, _) = try service()
        for i in 0..<3 { _ = try svc.send(toIronhaven, to: "ironhaven", at: at(2 + Double(i) / 60)) }
        #expect(throws: DockError.slotsFull) { try svc.send(toIronhaven, to: "ironhaven", at: at(3)) }
    }

    @Test("slots cap at three: a full house takes no city offer")
    func citySlots() throws {
        let (svc, _) = try service()
        let t = at(23.5)
        for _ in 0..<3 { _ = try svc.send(toIronhaven, to: "ironhaven", at: t) }
        var state = city()
        svc.afterSync(events: [], now: t, state: &state)       // the replies are due at t + 5 s, so all three still wait
        #expect(svc.record.negotiations.count == 3)
        #expect(svc.record.negotiations.allSatisfy { $0.turn == .city })
        // The day's offers were seen and skipped, so they do not arrive later when a slot frees.
        let ids = OfferScheduler.due(on: day0, rules: data.dock, calendar: utc).map(\.id)
        #expect(Set(ids).isSubset(of: svc.record.handledOfferIds))
    }

    // MARK: City offers

    @Test("offers that arrived by now are added, with a 24 hour timer")
    func cityOffers() throws {
        let (svc, _) = try service()
        var state = city()
        let result = svc.afterSync(events: [], now: at(23), state: &state)
        let scheduled = OfferScheduler.due(on: day0, rules: data.dock, calendar: utc)
        let record = svc.record
        #expect(record.negotiations.map(\.id) == scheduled.map(\.id))
        for n in record.negotiations {
            let s = try #require(scheduled.first { $0.id == n.id })
            #expect(n.turn == .me)
            #expect(n.expiresAt == s.time.addingTimeInterval(24 * 3600))
            #expect(n.latest == s.offer)
        }
        #expect(result.notices == scheduled.map { .offerArrived(city: $0.city) })
    }

    @Test("an offer whose time has not come is not added yet")
    func notYet() throws {
        let (svc, _) = try service()
        var state = city()
        svc.afterSync(events: [], now: at(1), state: &state)
        #expect(svc.record.negotiations.isEmpty)
    }

    @Test("a second sync does not add the same offer twice")
    func noDuplicates() throws {
        let (svc, _) = try service()
        var state = city()
        svc.afterSync(events: [], now: at(23), state: &state)
        let first = svc.record.negotiations
        svc.afterSync(events: [], now: at(23.5), state: &state)
        #expect(svc.record.negotiations == first)
    }

    @Test("the same seeded offers arrive on a second run")
    func sameOnSecondRun() throws {
        let (a, _) = try service()
        let (b, _) = try service()
        var s1 = city(), s2 = city()
        a.afterSync(events: [], now: at(23), state: &s1)
        b.afterSync(events: [], now: at(23), state: &s2)
        #expect(a.record.negotiations == b.record.negotiations)
    }

    @Test("an offer expires after 24 hours and frees its slot")
    func expires() throws {
        let (svc, _) = try service()
        var state = city()
        svc.afterSync(events: [], now: at(23), state: &state)
        let ids = Set(svc.record.negotiations.map(\.id))
        let expiry = try #require(svc.record.negotiations.compactMap(\.expiresAt).max())
        // Just before the last one lapses it is still there.
        svc.afterSync(events: [], now: expiry.addingTimeInterval(-60), state: &state)
        #expect(!ids.isDisjoint(with: svc.record.negotiations.map(\.id)))
        svc.afterSync(events: [], now: expiry, state: &state)
        #expect(ids.isDisjoint(with: svc.record.negotiations.map(\.id)))
    }

    @Test("no city offer arrives while a contract runs")
    func noOffersDuringContract() throws {
        let (svc, _) = try service()
        signed(svc, at: at(2))
        #expect(svc.record.contract != nil)
        var state = city()
        svc.afterSync(events: [], now: at(23), state: &state)
        #expect(svc.record.negotiations.isEmpty)
        #expect(svc.record.contract != nil)
    }

    @Test("a catch-up over several days takes only offers still inside their 24 hours")
    func catchUp() throws {
        let (svc, _) = try service()
        var state = city()
        svc.afterSync(events: [], now: at(23), state: &state)             // day 0
        let before = Set(svc.record.negotiations.map(\.id))
        let now = at(12, day: 4)                                           // four days later, app was closed
        svc.afterSync(events: [], now: now, state: &state)
        let record = svc.record
        #expect(before.isDisjoint(with: record.negotiations.map(\.id)))    // day 0's offers lapsed
        #expect(record.negotiations.count <= 3)
        for n in record.negotiations {
            #expect(try #require(n.expiresAt) > now)
            #expect(n.thread[0].at > now.addingTimeInterval(-24 * 3600))
        }
        // Only the day before and today were looked at; older days could not still be open.
        let handled = record.handledOfferIds
        #expect(!handled.contains { $0.hasPrefix("2026-03-16") })
        #expect(handled.contains { $0.hasPrefix("2026-03-18") })
        #expect(record.lastOfferDay == DayKey(year: 2026, month: 3, day: 19))
    }

    // MARK: Settling

    @Test("a contract settles at the first sync after its end and pays the wallet")
    func settlePays() throws {
        let (svc, _) = try service(partner: StubPartner(amount: 101))   // 25% of 101 is 25
        signed(svc, at: at(2))
        var state = city(wallet: ResourceBundle(stone: 10))
        let beforeEnd = at(2).addingTimeInterval(5 + 24 * 3600 - 60)
        let early = svc.afterSync(events: [], now: beforeEnd, state: &state)
        #expect(early.settled.isEmpty)
        #expect(state.wallet[.stone] == 10)
        let result = svc.afterSync(events: [], now: beforeEnd.addingTimeInterval(120), state: &state)
        #expect(state.wallet[.stone] == 35)
        let entry = try #require(result.settled.first)
        #expect(entry.receivedAmount == 25)
        #expect(entry.cityName == "Ironhaven")
        #expect(result.notices.contains(.contractEnded(entry)))
        #expect(svc.record.contract == nil)
        #expect(svc.record.log == [entry])
    }

    @Test("events of a sync count toward the contract, and a settle after the app was closed pays what they earned")
    func settleAfterClosed() throws {
        let (svc, _) = try service(partner: StubPartner(amount: 100))
        signed(svc, at: at(2))                                           // signed at 02:00:05
        var state = city()
        svc.afterSync(events: [event(.wood, 40, at(5)), event(.wood, 8, at(1))], now: at(6), state: &state)
        #expect(svc.record.contract?.sent[.wood] == 40)                  // the 01:00 event is before signing
        // The app stays closed for three days. A late sample from the window arrives with the next sync.
        let result = svc.afterSync(events: [event(.wood, 20, at(20))], now: at(9, day: 3), state: &state)
        let entry = try #require(result.settled.first)
        #expect(entry.sentAmount == 15)                                  // 60 x 25%
        #expect(entry.receivedAmount == 25)
        #expect(state.wallet[.stone] == 25)
    }

    @Test("a pending partner holds the payout and tells once")
    func pending() throws {
        let (svc, _) = try service(partner: StubPartner(amount: 100, isFinal: false))
        signed(svc, at: at(2))
        var state = city()
        let end = at(2).addingTimeInterval(5 + 24 * 3600)
        let first = svc.afterSync(events: [], now: end, state: &state)
        #expect(first.notices == [.contractWaiting(city: "ironhaven")])
        #expect(svc.record.contract != nil)
        #expect(state.wallet.isEmpty)
        let second = svc.afterSync(events: [], now: end.addingTimeInterval(600), state: &state)
        #expect(second.notices.isEmpty)
        #expect(svc.record.contract != nil)
    }

    @Test("cancelling a running contract pays nothing")
    func cancelPaysNothing() throws {
        let (svc, _) = try service(partner: StubPartner(amount: 1000))
        signed(svc, at: at(2))
        svc.cancelContract()
        #expect(svc.record.contract == nil)
        var state = city()
        let result = svc.afterSync(events: [], now: at(2, day: 3), state: &state)
        #expect(result.settled.isEmpty)
        #expect(state.wallet.isEmpty)
        #expect(svc.record.log.isEmpty)
    }

    @Test("a new contract can be signed at once after one ends")
    func signAgain() throws {
        let (svc, _) = try service(partner: StubPartner(amount: 100))
        signed(svc, at: at(2))
        var state = city()
        svc.afterSync(events: [], now: at(3, day: 1), state: &state)
        #expect(svc.record.contract == nil)
        _ = try svc.send(toGreenmere, to: "greenmere", at: at(3, day: 1))
    }

    @Test("no contract runs while the Dock is not built")
    func notBuilt() throws {
        let (svc, _) = try service(partner: StubPartner(amount: 1000))
        _ = try svc.send(toIronhaven, to: "ironhaven", at: at(2))
        var state = city(dockBuilt: false)
        let result = svc.afterSync(events: [], now: at(2, day: 3), state: &state)
        #expect(result == DockSyncResult())
        #expect(svc.record.contract == nil)
        #expect(state.wallet.isEmpty)
    }

    @Test("a scaffold Dock does nothing yet")
    func scaffoldDock() throws {
        let (svc, _) = try service()
        var state = CityState(wallet: ResourceBundle(), buildings: [
            hall, PlacedBuilding(definitionID: "dock", anchor: GridPosition(column: 5, row: -1), status: .scaffold),
        ])
        svc.afterSync(events: [], now: at(23), state: &state)
        #expect(svc.record.negotiations.isEmpty)
    }

    // MARK: Persistence and delete

    @Test("the record survives a new service on the same store")
    func persists() throws {
        let (svc, store) = try service()
        _ = try svc.send(toIronhaven, to: "ironhaven", at: at(2))
        let (again, _) = try service(store: store)
        #expect(again.record == svc.record)
        #expect(again.record.negotiations.count == 1)
    }

    @Test("deleting the Dock erases its record, and a contract that was running pays nothing")
    func deleteErases() throws {
        let (svc, store) = try service(partner: StubPartner(amount: 1000))
        signed(svc, at: at(2))
        #expect(try store.loadFeature("dock") != nil)
        try store.deleteFeature("dock")                                  // what CityViewModel.confirmDelete does
        #expect(svc.record == DockRecord())
        var state = city(dockBuilt: false)
        svc.afterSync(events: [], now: at(2, day: 3), state: &state)
        #expect(state.wallet.isEmpty)
        #expect(try store.loadFeature("dock") == nil)                    // nothing is written back
    }
}
