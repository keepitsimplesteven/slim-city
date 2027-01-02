import Foundation

public enum MarketError: Error, Equatable, Sendable {
    /// The resource is not in the data's `sells` list (gold is never in it).
    case notSellable
    case noAmount
    case notEnoughGold
}

/// Swaps gold for food, wood or stone at a fixed rate from data (R2).
public enum Marketplace {
    /// `ceil(n x exchangeRate x goldBase / base_r)`. Zero for `n <= 0` or a missing ring base.
    public static func goldCost(of n: Int, resource: ResourceType, data: GameData) -> Int {
        guard n > 0,
              let base = data.rule(for: resource)?.base, base > 0,
              let goldBase = data.rule(for: .gold)?.base
        else { return 0 }
        var exact = Decimal(n) * data.marketplace.exchangeRate * goldBase / base
        var rounded = Decimal()
        NSDecimalRound(&rounded, &exact, 0, .up)
        return NSDecimalNumber(decimal: rounded).intValue
    }

    /// The wallet after the buy: gold down, the resource up. No multipliers (R2.5).
    public static func buy(
        _ n: Int, resource: ResourceType, wallet: ResourceBundle, data: GameData
    ) throws(MarketError) -> ResourceBundle {
        guard data.marketplace.sells.contains(resource.rawValue) else { throw .notSellable }
        guard n > 0 else { throw .noAmount }
        let cost = goldCost(of: n, resource: resource, data: data)
        let price = ResourceBundle(gold: Decimal(cost))
        guard wallet.canAfford(price) else { throw .notEnoughGold }
        return wallet - price + ResourceBundle([resource: Decimal(n)])
    }
}

/// One purchase (R2.6).
public struct MarketEntry: Codable, Equatable, Sendable {
    public let time: Date
    public let resource: ResourceType
    public let amount: Int
    public let goldSpent: Int

    public init(time: Date, resource: ResourceType, amount: Int, goldSpent: Int) {
        self.time = time
        self.resource = resource
        self.amount = amount
        self.goldSpent = goldSpent
    }
}

/// The `marketplace` feature record: every buy, kept for the log retention (R2.6).
public struct MarketLog: Codable, Equatable, Sendable {
    public private(set) var entries: [MarketEntry]

    public init(entries: [MarketEntry] = []) { self.entries = entries }

    /// Units bought on `now`'s local day, per resource (R2.7).
    public func boughtToday(now: Date, calendar: Calendar) -> [ResourceType: Int] {
        var totals: [ResourceType: Int] = [:]
        for e in entries where calendar.isDate(e.time, inSameDayAs: now) {
            totals[e.resource, default: 0] += e.amount
        }
        return totals
    }

    /// Adds an entry and drops those older than `retentionDays` before `now`.
    public mutating func append(_ entry: MarketEntry, now: Date, retentionDays: Int) {
        entries.append(entry)
        let cutoff = StateLog.cutoff(now: now, retentionDays: retentionDays)
        entries.removeAll { $0.time < cutoff }
    }
}
