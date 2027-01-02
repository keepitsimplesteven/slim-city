import Foundation
import Observation
import SlimCityCore
import SlimCityPersistence

/// What the Marketplace screen reads and calls (R2.4 to R2.7): the resource pick,
/// the count, the gold cost line, Buy, and the "Bought today" lines.
///
/// A buy moves gold and the resource in the city's stockpile at once, saves the
/// city, then saves the `marketplace` record.
@MainActor
@Observable
public final class MarketplaceModel {
    public static let featureId = "marketplace"

    public private(set) var log: MarketLog
    public private(set) var resource: ResourceType
    public private(set) var count = 1
    /// The resources on sale, in data order (R2.1).
    public let sellable: [ResourceType]

    private let city: CityViewModel
    private let store: FeatureStore?
    private let clock: Clock
    private let calendar: Calendar

    /// - Parameter store: nil keeps the log in memory (previews, tests).
    init(
        city: CityViewModel, store: PersistenceController? = nil,
        clock: Clock = SystemClock(), calendar: Calendar = .current
    ) {
        self.city = city
        self.store = store.map(FeatureStore.init)
        self.clock = clock
        self.calendar = calendar
        let sellable = city.data.marketplace.sells.compactMap(ResourceType.init(rawValue:))
        self.sellable = sellable
        self.resource = sellable.first ?? .food
        self.log = (try? self.store?.load(Self.featureId, as: MarketLog.self)) ?? MarketLog()
    }

    public func pick(_ type: ResourceType) {
        if sellable.contains(type) { resource = type }
    }

    public func setCount(_ n: Int) { count = max(0, n) }
    public func increment() { count += 1 }
    public func decrement() { count = max(0, count - 1) }

    /// Whole gold the current pick costs, rounded up (R2.4).
    public var goldCost: Int { Marketplace.goldCost(of: count, resource: resource, data: city.data) }

    public var canBuy: Bool {
        count > 0 && city.state.wallet.canAfford(ResourceBundle(gold: Decimal(goldCost)))
    }

    /// "Bought today" per resource, in `sellable` order, zero when none (R2.7).
    public var boughtToday: [(resource: ResourceType, amount: Int)] {
        let totals = log.boughtToday(now: clock.now, calendar: calendar)
        return sellable.map { ($0, totals[$0] ?? 0) }
    }

    /// Buys the current pick. Returns false, and changes nothing, when it is not allowed.
    @discardableResult
    public func buy() -> Bool {
        let now = clock.now
        let cost = goldCost
        guard let wallet = try? Marketplace.buy(count, resource: resource, wallet: city.state.wallet, data: city.data)
        else { return false }
        city.setWallet(wallet)
        log.append(
            MarketEntry(time: now, resource: resource, amount: count, goldSpent: cost),
            now: now, retentionDays: city.data.logRetentionDays)
        try? store?.save(log, featureId: Self.featureId)
        return true
    }
}
