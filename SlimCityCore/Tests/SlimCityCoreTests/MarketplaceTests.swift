import Foundation
import Testing
@testable import SlimCityCore

@Suite("Marketplace (R2)")
struct MarketplaceTests {
    private let data = T.realData
    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }
    private let now = Date(timeIntervalSince1970: 1_773_576_000)   // 2026-03-15 12:00 UTC

    @Test("cost of one unit at rate 5: 5, 17, 42 (rounded up)")
    func unitCost() {
        #expect(Marketplace.goldCost(of: 1, resource: .food, data: data) == 5)
        #expect(Marketplace.goldCost(of: 1, resource: .wood, data: data) == 17)
        #expect(Marketplace.goldCost(of: 1, resource: .stone, data: data) == 42)
    }

    @Test("the cost rounds up once on the whole amount, not per unit")
    func roundsTotal() {
        // 3 wood = 50 gold exactly (3 x 5 x 100 / 30); per-unit rounding would give 51.
        #expect(Marketplace.goldCost(of: 3, resource: .wood, data: data) == 50)
        // 5 stone = 125 exactly; 7 stone = 291.67 -> 292.
        #expect(Marketplace.goldCost(of: 7, resource: .stone, data: data) == 292)
    }

    @Test("zero or negative amounts cost nothing")
    func zeroCost() {
        #expect(Marketplace.goldCost(of: 0, resource: .food, data: data) == 0)
        #expect(Marketplace.goldCost(of: -2, resource: .food, data: data) == 0)
    }

    @Test("buy debits gold and credits the resource")
    func buys() throws {
        let wallet = ResourceBundle(food: 1, wood: 2, stone: 3, gold: 100)
        let after = try Marketplace.buy(4, resource: .wood, wallet: wallet, data: data)
        #expect(after[.wood] == 6)
        #expect(after[.gold] == Decimal(33))   // 100 - ceil(4 x 5 x 100 / 30) = 100 - 67
        #expect(after[.food] == 1)
        #expect(after[.stone] == 3)
    }

    @Test("exactly enough gold buys")
    func exactGold() throws {
        let after = try Marketplace.buy(1, resource: .stone, wallet: ResourceBundle(gold: 42), data: data)
        #expect(after[.gold] == 0)
        #expect(after[.stone] == 1)
    }

    @Test("short gold throws and nothing changes")
    func shortGold() {
        #expect(throws: MarketError.notEnoughGold) {
            try Marketplace.buy(1, resource: .stone, wallet: ResourceBundle(gold: 41), data: data)
        }
    }

    @Test("gold cannot be bought")
    func goldNotSold() {
        #expect(throws: MarketError.notSellable) {
            try Marketplace.buy(1, resource: .gold, wallet: ResourceBundle(gold: 999), data: data)
        }
    }

    @Test("zero or negative amount throws")
    func noAmount() {
        #expect(throws: MarketError.noAmount) {
            try Marketplace.buy(0, resource: .food, wallet: ResourceBundle(gold: 999), data: data)
        }
        #expect(throws: MarketError.noAmount) {
            try Marketplace.buy(-1, resource: .food, wallet: ResourceBundle(gold: 999), data: data)
        }
    }

    @Test("the price does not rise with use")
    func fixedPrice() throws {
        let once = Marketplace.goldCost(of: 10, resource: .food, data: data)
        var wallet = ResourceBundle(gold: 10_000)
        for _ in 0..<5 { wallet = try Marketplace.buy(10, resource: .food, wallet: wallet, data: data) }
        #expect(Marketplace.goldCost(of: 10, resource: .food, data: data) == once)
        #expect(wallet[.gold] == 10_000 - 5 * Decimal(once))
    }

    // MARK: Log

    private func entry(_ at: Date, _ r: ResourceType, _ n: Int, _ gold: Int) -> MarketEntry {
        MarketEntry(time: at, resource: r, amount: n, goldSpent: gold)
    }

    @Test("bought today sums by resource for today only")
    func boughtToday() {
        var log = MarketLog()
        log.append(entry(now.addingTimeInterval(-86_400), .food, 9, 45), now: now, retentionDays: 7)
        log.append(entry(now.addingTimeInterval(-3600), .food, 2, 10), now: now, retentionDays: 7)
        log.append(entry(now, .food, 3, 15), now: now, retentionDays: 7)
        log.append(entry(now, .wood, 1, 17), now: now, retentionDays: 7)
        let today = log.boughtToday(now: now, calendar: utc)
        #expect(today[.food] == 5)
        #expect(today[.wood] == 1)
        #expect(today[.stone] == nil)
    }

    @Test("entries older than the retention are dropped on append")
    func prunes() {
        var log = MarketLog()
        log.append(entry(now.addingTimeInterval(-8 * 86_400), .food, 1, 5), now: now, retentionDays: 7)
        #expect(log.entries.isEmpty)
        log.append(entry(now.addingTimeInterval(-6 * 86_400), .food, 1, 5), now: now, retentionDays: 7)
        log.append(entry(now, .food, 1, 5), now: now, retentionDays: 7)
        #expect(log.entries.count == 2)
        let later = now.addingTimeInterval(2 * 86_400)
        log.append(entry(later, .stone, 1, 42), now: later, retentionDays: 7)
        #expect(log.entries.count == 2)   // the 6-day-old entry is now 8 days old
    }

    @Test("the log round-trips as JSON")
    func codable() throws {
        var log = MarketLog()
        log.append(entry(now, .stone, 2, 84), now: now, retentionDays: 7)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        #expect(try decoder.decode(MarketLog.self, from: encoder.encode(log)) == log)
    }
}
