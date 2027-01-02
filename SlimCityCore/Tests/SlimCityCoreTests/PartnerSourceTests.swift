import Foundation
import Testing
@testable import SlimCityCore

private var utc: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

/// Midnight UTC of 2026-03-15.
let dockDay0 = DayKey(year: 2026, month: 3, day: 15).startOfDay(in: utc)!
func dockHour(_ h: Double, day: Int = 0) -> Date { dockDay0.addingTimeInterval((Double(day) * 24 + h) * 3600) }

@Suite("FakePartnerSource (R6)")
struct PartnerSourceTests {
    private let data = T.realData
    private var source: FakePartnerSource { FakePartnerSource(data: data) }

    @Test("the four cities come from data")
    func cities() {
        #expect(source.cities().map(\.id) == ["greenmere", "ironhaven", "timberfall", "goldcrest"])
    }

    @Test("the daily wobble stays inside 0.8 to 1.2 of the profile total")
    func wobbleRange() {
        for d in 1...28 {
            for city in data.dock.cities {
                for r in [ResourceType.food, .wood, .stone] {
                    let day = DayKey(year: 2026, month: 3, day: d)
                    let total = source.dayTotal(city: city.id, resource: r, day: day)
                    let normal = data.rule(for: r)!.base * city.profile[r.rawValue]! * city.multiplier
                    #expect(total >= normal * Decimal(string: "0.8")!)
                    #expect(total <= normal * Decimal(string: "1.2")!)
                }
            }
        }
    }

    @Test("the wobble differs between days")
    func wobbleVaries() {
        let totals = Set((1...10).map {
            source.dayTotal(city: "greenmere", resource: .food, day: DayKey(year: 2026, month: 3, day: $0))
        })
        #expect(totals.count > 1)
    }

    @Test("a full active day earns the whole day total")
    func fullDay() {
        let day = DayKey(year: 2026, month: 3, day: 15)
        let answer = source.earned(city: "ironhaven", resource: .stone, from: dockHour(6), to: dockHour(22), calendar: utc)
        let total = source.dayTotal(city: "ironhaven", resource: .stone, day: day)
        #expect(abs(NSDecimalNumber(decimal: answer.amount - total).doubleValue) < 1e-9)
        #expect(answer.isFinal)
    }

    @Test("nothing is earned outside 06:00 to 22:00")
    func outsideHours() {
        #expect(source.earned(city: "greenmere", resource: .food, from: dockHour(22), to: dockHour(30), calendar: utc).amount == 0)
        #expect(source.earned(city: "greenmere", resource: .food, from: dockHour(0), to: dockHour(6), calendar: utc).amount == 0)
    }

    @Test("earnings spread evenly inside the active hours")
    func evenSpread() {
        let all = source.earned(city: "greenmere", resource: .food, from: dockHour(6), to: dockHour(22), calendar: utc).amount
        let quarter = source.earned(city: "greenmere", resource: .food, from: dockHour(6), to: dockHour(10), calendar: utc).amount
        #expect(abs(NSDecimalNumber(decimal: quarter * 4 - all).doubleValue) < 1e-9)
    }

    @Test("a 24 hour window from 15:00 sums two partial days")
    func twoPartialDays() {
        let answer = source.earned(city: "timberfall", resource: .wood, from: dockHour(15), to: dockHour(15, day: 1), calendar: utc)
        let d0 = source.dayTotal(city: "timberfall", resource: .wood, day: DayKey(year: 2026, month: 3, day: 15))
        let d1 = source.dayTotal(city: "timberfall", resource: .wood, day: DayKey(year: 2026, month: 3, day: 16))
        // day 0: 15:00 to 22:00 is 7 of 16 hours; day 1: 06:00 to 15:00 is 9 of 16 hours.
        let expected = d0 * 7 / 16 + d1 * 9 / 16
        #expect(abs(NSDecimalNumber(decimal: answer.amount - expected).doubleValue) < 1e-9)
    }

    @Test("a longer window sums every day it touches")
    func threeDays() {
        let answer = source.earned(city: "goldcrest", resource: .food, from: dockHour(0), to: dockHour(0, day: 3), calendar: utc)
        let expected = (15...17).map { source.dayTotal(city: "goldcrest", resource: .food, day: DayKey(year: 2026, month: 3, day: $0)) }
            .reduce(0, +)
        #expect(abs(NSDecimalNumber(decimal: answer.amount - expected).doubleValue) < 1e-9)
    }

    @Test("the same inputs give the same answer, and an empty window earns zero")
    func deterministic() {
        let a = source.earned(city: "greenmere", resource: .wood, from: dockHour(8), to: dockHour(8, day: 2), calendar: utc)
        let b = FakePartnerSource(data: data).earned(city: "greenmere", resource: .wood, from: dockHour(8), to: dockHour(8, day: 2), calendar: utc)
        #expect(a == b)
        #expect(source.earned(city: "greenmere", resource: .wood, from: dockHour(9), to: dockHour(9), calendar: utc).amount == 0)
        #expect(source.earned(city: "nowhere", resource: .wood, from: dockHour(6), to: dockHour(22), calendar: utc).amount == 0)
    }
}
