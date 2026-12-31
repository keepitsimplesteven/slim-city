import Foundation
import Testing
@testable import SlimCityCore

@Suite("Negotiation and OfferScheduler (R8)")
struct NegotiationTests {
    private let rules = T.realData.dock
    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    @Test("the fake city accepts after the reply delay")
    func fakeAccepts() {
        let sent = dockHour(12)
        let offer = Offer(need: .food, offer: .wood, termIndex: 1)
        let reply = FakeNegotiationSource().reply(to: offer, from: "greenmere", sentAt: sent, rules: rules)
        #expect(reply.action == .accept)
        #expect(reply.at == sent.addingTimeInterval(5))
    }

    @Test("the same date gives the same offers")
    func sameDate() {
        let day = DayKey(year: 2026, month: 3, day: 15)
        #expect(OfferScheduler.due(on: day, rules: rules, calendar: utc) == OfferScheduler.due(on: day, rules: rules, calendar: utc))
    }

    @Test("different dates give different offers")
    func differentDates() {
        let sets = (1...14).map { OfferScheduler.due(on: DayKey(year: 2026, month: 3, day: $0), rules: rules, calendar: utc).map(\.offer) }
        #expect(Set(sets.map { "\($0)" }).count > 1)
    }

    @Test("one to two offers a day, with ids numbered from 1")
    func count() {
        var counts: Set<Int> = []
        for d in 1...28 {
            let day = DayKey(year: 2026, month: 2, day: d)
            let offers = OfferScheduler.due(on: day, rules: rules, calendar: utc)
            counts.insert(offers.count)
            #expect((1...2).contains(offers.count))
            #expect(Set(offers.map(\.id)).isSubset(of: ["2026-02-\(String(format: "%02d", d))#1", "2026-02-\(String(format: "%02d", d))#2"]))
        }
        #expect(counts == [1, 2])
    }

    @Test("every offer lands inside the active hours, oldest first")
    func activeHours() {
        for d in 1...28 {
            let day = DayKey(year: 2026, month: 2, day: d)
            let start = day.startOfDay(in: utc)!
            let offers = OfferScheduler.due(on: day, rules: rules, calendar: utc)
            for o in offers {
                #expect(o.time >= start.addingTimeInterval(6 * 3600))
                #expect(o.time < start.addingTimeInterval(22 * 3600))
            }
            #expect(offers.map(\.time) == offers.map(\.time).sorted())
        }
    }

    @Test("a city gives its strongest resource and asks for its weakest")
    func strongestAndWeakest() {
        let strongest = ["greenmere": ResourceType.food, "ironhaven": .stone, "timberfall": .wood, "goldcrest": .wood]
        let weakest = ["greenmere": ResourceType.wood, "ironhaven": .food, "timberfall": .stone, "goldcrest": .food]
        var seen: Set<String> = []
        for d in 1...28 {
            for o in OfferScheduler.due(on: DayKey(year: 2026, month: 2, day: d), rules: rules, calendar: utc) {
                #expect(o.offer.need == strongest[o.city])
                #expect(o.offer.offer == weakest[o.city])
                #expect(rules.terms.indices.contains(o.offer.termIndex))
                seen.insert(o.city)
            }
        }
        #expect(seen.count == 4)
    }

    @Test("gold is never in an offer")
    func noGold() {
        for d in 1...28 {
            for o in OfferScheduler.due(on: DayKey(year: 2026, month: 3, day: d), rules: rules, calendar: utc) {
                #expect(o.offer.need != .gold && o.offer.offer != .gold)
            }
        }
    }

    @Test("a negotiation round-trips through JSON")
    func codable() throws {
        let offer = Offer(need: .food, offer: .wood, termIndex: 0)
        let n = Negotiation(
            id: "me|1", city: "greenmere", thread: [OfferMessage(by: .me, offer: offer, at: dockHour(1))],
            turn: .city, replyDueAt: dockHour(2))
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        #expect(try dec.decode(Negotiation.self, from: enc.encode(n)) == n)
    }
}
