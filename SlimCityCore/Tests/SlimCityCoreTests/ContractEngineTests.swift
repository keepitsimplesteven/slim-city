import Foundation
import Testing
@testable import SlimCityCore

/// A partner that answers one amount for any window.
struct FixedPartner: PartnerSource {
    var amount: Decimal
    var isFinal = true
    func cities() -> [CityRule] { T.realData.dock.cities }
    func earned(city: String, resource: ResourceType, from: Date, to: Date, calendar: Calendar) -> EarnedAnswer {
        EarnedAnswer(amount: amount, isFinal: isFinal)
    }
}

@Suite("ContractEngine (R7)")
struct ContractEngineTests {
    private let rules = T.realData.dock
    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }
    private let day = DayKey(year: 2026, month: 3, day: 15)

    private func contract(term: Int = 0, hours: Int = 24) -> Contract {
        Contract(
            city: "ironhaven", offer: Offer(need: .stone, offer: .wood, termIndex: term),
            signedAt: dockHour(10), termHours: hours)
    }
    private func event(_ r: ResourceType, _ amount: Decimal, at t: Date) -> EarnEvent {
        EarnEvent(time: t, resource: r, amount: amount, day: day)
    }

    @Test("only events inside the window count")
    func window() {
        let c = contract()
        let events = [
            event(.wood, 5, at: dockHour(9)),                // before signing
            event(.wood, 7, at: dockHour(10)),               // at the start
            event(.wood, 11, at: dockHour(20)),
            event(.wood, 13, at: dockHour(10, day: 1)),      // at the end
            event(.wood, 17, at: dockHour(11, day: 1)),      // after the end
            event(.food, 3, at: dockHour(12)),
        ]
        let result = ContractEngine.record(events, into: c)
        #expect(result.sent[.wood] == 31)
        #expect(result.sent[.food] == 3)
    }

    @Test("recording adds to what an earlier sync recorded")
    func accumulates() {
        var c = ContractEngine.record([event(.wood, 4, at: dockHour(12))], into: contract())
        c = ContractEngine.record([event(.wood, 6, at: dockHour(13))], into: c)
        #expect(c.sent[.wood] == 10)
    }

    @Test("a late sample with an old time counts when synced after the end")
    func lateSample() throws {
        let c = contract()
        let now = dockHour(14, day: 1)                      // four hours after the end
        let late = event(.wood, 40, at: dockHour(9, day: 1))
        let recorded = ContractEngine.record([late], into: c)
        let settlement = try #require(ContractEngine.settle(
            recorded, now: now, partner: FixedPartner(amount: 100), rules: rules, calendar: utc))
        guard case .paid(_, _, let sent, _) = settlement else { Issue.record("expected paid"); return }
        #expect(sent == 10)                                  // 40 x 25%
    }

    @Test("a contract before its end returns nil")
    func beforeEnd() {
        let c = contract()
        #expect(ContractEngine.settle(c, now: dockHour(9, day: 1), partner: FixedPartner(amount: 100), rules: rules, calendar: utc) == nil)
    }

    @Test("payout is round(earned x share) for each of the three terms")
    func payoutPerTerm() throws {
        // 25%, 30%, 35% of 101: 25.25, 30.3, 35.35.
        for (index, expected) in [(0, 25), (1, 30), (2, 35)] {
            let c = contract(term: index, hours: rules.terms[index].hours)
            let s = try #require(ContractEngine.settle(
                c, now: c.endsAt, partner: FixedPartner(amount: 101), rules: rules, calendar: utc))
            guard case .paid(let resource, let amount, _, _) = s else { Issue.record("expected paid"); return }
            #expect(resource == .stone)
            #expect(amount == expected)
        }
    }

    @Test("payout rounds halves up")
    func halfUp() throws {
        let c = contract()                                    // 25% of 2 is 0.5
        let s = try #require(ContractEngine.settle(
            c, now: c.endsAt, partner: FixedPartner(amount: 2), rules: rules, calendar: utc))
        guard case .paid(_, let amount, _, _) = s else { Issue.record("expected paid"); return }
        #expect(amount == 1)
    }

    @Test("the log entry holds what you sent and what you received, with the city name")
    func logEntry() throws {
        var c = contract()
        c = ContractEngine.record([event(.wood, 100, at: dockHour(12))], into: c)
        let s = try #require(ContractEngine.settle(
            c, now: dockHour(12, day: 1), partner: FixedPartner(amount: 28), rules: rules, calendar: utc))
        guard case .paid(_, let amount, let sent, let log) = s else { Issue.record("expected paid"); return }
        #expect(amount == 7)
        #expect(sent == 25)
        #expect(log.sentLine == "You sent 25 wood to Ironhaven")
        #expect(log.receivedLine == "You received 7 stone from Ironhaven")
        #expect(log.endedAt == c.endsAt)
        #expect(log.termHours == 24)
    }

    @Test("a pending partner holds the payout")
    func pending() {
        let c = contract()
        let s = ContractEngine.settle(
            c, now: c.endsAt, partner: FixedPartner(amount: 100, isFinal: false), rules: rules, calendar: utc)
        #expect(s == .waiting)
    }

    @Test("a real fake partner settles to a whole number the same way twice")
    func fakePartner() throws {
        let partner = FakePartnerSource(data: T.realData)
        let c = contract(term: 2, hours: 72)
        let a = ContractEngine.settle(c, now: c.endsAt, partner: partner, rules: rules, calendar: utc)
        let b = ContractEngine.settle(c, now: c.endsAt.addingTimeInterval(3600), partner: partner, rules: rules, calendar: utc)
        #expect(a != nil)
        #expect(a == b)
    }

    @Test("a contract round-trips through JSON")
    func codable() throws {
        var c = contract()
        c.sent = [.wood: 12.5]
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        #expect(try dec.decode(Contract.self, from: enc.encode(c)) == c)
    }

    @Test("progress shows the share of what each side earned so far, capped at the end")
    func progressFigures() {
        var c = contract()
        c.sent[.wood] = 100
        let partner = FixedPartner(amount: 41)
        let mid = ContractEngine.progress(c, now: dockHour(20), partner: partner, rules: rules, calendar: utc)
        #expect(mid.sent == 25)          // 100 x 0.25
        #expect(mid.received == 10)      // 41 x 0.25 = 10.25
        #expect(mid.isFinal)
        let pending = FixedPartner(amount: 41, isFinal: false)
        #expect(!ContractEngine.progress(c, now: dockHour(20), partner: pending, rules: rules, calendar: utc).isFinal)
    }
}
