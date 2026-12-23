import Foundation

/// Splits an amount over items by weight, each with a cap (R4). Pure and
/// deterministic: the same input gives the same output.
public enum Allocator {
    public struct Item: Equatable, Sendable {
        public let id: UUID
        public let weight: Decimal
        /// The most this item can take.
        public let cap: Decimal

        public init(id: UUID, weight: Decimal, cap: Decimal) {
            self.id = id
            self.weight = weight
            self.cap = cap
        }
    }

    public struct Result: Equatable, Sendable {
        /// One share per input item, in the input (placement) order.
        public let shares: [Decimal]
        /// What nobody could take. `shares.sum + leftover == amount`.
        public let leftover: Decimal
    }

    /// Water-filling: share by weight, give an item that would pass its cap
    /// exactly its cap, and re-split the rest among the others until nothing
    /// changes. Items with weight 0 or cap 0 get nothing. Proportional shares
    /// are rounded down to `precision` places; the rounding units go out by
    /// largest remainder, ties by input order, never past a cap.
    public static func split(_ amount: Decimal, among items: [Item], precision: Int) -> Result {
        var shares = [Decimal](repeating: 0, count: items.count)
        guard amount > 0 else { return Result(shares: shares, leftover: max(0, amount)) }

        var open = items.indices.filter { items[$0].weight > 0 && items[$0].cap > 0 }
        var remaining = amount
        var settled = false
        while !open.isEmpty && !settled {
            let totalWeight = open.reduce(Decimal(0)) { $0 + items[$1].weight }
            let capped = open.filter { remaining * items[$0].weight / totalWeight >= items[$0].cap }
            if capped.isEmpty {
                settled = true
            } else {
                for i in capped {
                    shares[i] = items[i].cap
                    remaining -= items[i].cap
                }
                open.removeAll { capped.contains($0) }
            }
        }

        if !open.isEmpty && remaining > 0 {
            let unit = Decimal(sign: .plus, exponent: -precision, significand: 1)
            let totalWeight = open.reduce(Decimal(0)) { $0 + items[$1].weight }
            var floors: [Int: Decimal] = [:]
            var fractions: [(index: Int, fraction: Decimal)] = []
            for i in open {
                let ideal = remaining * items[i].weight / totalWeight
                let down = round(ideal, places: precision)
                floors[i] = down
                shares[i] = down
                fractions.append((i, ideal - down))
            }
            let handedOut = floors.values.reduce(0, +)
            var units = NSDecimalNumber(decimal: round((remaining - handedOut) / unit, places: 0)).intValue
            let order = fractions.sorted { $0.fraction != $1.fraction ? $0.fraction > $1.fraction : $0.index < $1.index }
            for entry in order where units > 0 {
                if shares[entry.index] + unit <= items[entry.index].cap {
                    shares[entry.index] += unit
                    units -= 1
                }
            }
        }
        return Result(shares: shares, leftover: amount - shares.reduce(0, +))
    }

    private static func round(_ value: Decimal, places: Int) -> Decimal {
        var input = value
        var output = Decimal()
        NSDecimalRound(&output, &input, places, .down)
        return output
    }
}
