import Foundation

/// A non-negative quantity of each resource.
///
/// Amounts are `Decimal` so fractions stay exact and a cost check compares the
/// exact amount (R1.6). Arithmetic returns a new bundle. `display` is the only
/// place amounts are cut to whole numbers, and it truncates.
///
/// shortcut: Decimal is slower than Double. Fine at this scale; switch only if
/// profiling says so.
public struct ResourceBundle: Equatable, Codable, Sendable, Hashable {
    private var amounts: [ResourceType: Decimal]

    public static let zero = ResourceBundle()

    public init(_ amounts: [ResourceType: Decimal] = [:]) {
        var cleaned: [ResourceType: Decimal] = [:]
        for type in ResourceType.allCases {
            cleaned[type] = max(0, amounts[type] ?? 0)
        }
        self.amounts = cleaned
    }

    public init(food: Decimal = 0, wood: Decimal = 0, stone: Decimal = 0, gold: Decimal = 0) {
        self.init([.food: food, .wood: wood, .stone: stone, .gold: gold])
    }

    /// The exact amount of one resource (always >= 0).
    public subscript(_ type: ResourceType) -> Decimal {
        amounts[type] ?? 0
    }

    public var isEmpty: Bool {
        ResourceType.allCases.allSatisfy { self[$0] == 0 }
    }

    /// The amount cut off (not rounded) to a whole number, for the screen.
    public func display(_ type: ResourceType) -> Int {
        var value = self[type]
        var result = Decimal()
        NSDecimalRound(&result, &value, 0, .down)
        return NSDecimalNumber(decimal: result).intValue
    }

    public func adding(_ other: ResourceBundle) -> ResourceBundle {
        combine(other) { $0 + $1 }
    }

    /// Component-wise subtraction, clamped at zero. Call `canAfford` first when
    /// the full amount must be there.
    public func subtracting(_ other: ResourceBundle) -> ResourceBundle {
        combine(other) { $0 - $1 }
    }

    public func scaled(by factor: Decimal) -> ResourceBundle {
        ResourceBundle(amounts.mapValues { $0 * factor })
    }

    /// Each amount cut down to at most the matching amount of `limit`.
    public func clamped(toMax limit: ResourceBundle) -> ResourceBundle {
        var result: [ResourceType: Decimal] = [:]
        for type in ResourceType.allCases { result[type] = min(self[type], limit[type]) }
        return ResourceBundle(result)
    }

    /// True when every resource is at least the cost, compared exactly.
    public func canAfford(_ cost: ResourceBundle) -> Bool {
        ResourceType.allCases.allSatisfy { self[$0] >= cost[$0] }
    }

    public static func + (lhs: ResourceBundle, rhs: ResourceBundle) -> ResourceBundle { lhs.adding(rhs) }
    public static func - (lhs: ResourceBundle, rhs: ResourceBundle) -> ResourceBundle { lhs.subtracting(rhs) }

    private func combine(_ other: ResourceBundle, _ op: (Decimal, Decimal) -> Decimal) -> ResourceBundle {
        var result: [ResourceType: Decimal] = [:]
        for type in ResourceType.allCases { result[type] = op(self[type], other[type]) }
        return ResourceBundle(result)
    }

    // MARK: Codable (a plain object keyed by resource id; missing keys are 0)

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode([String: Decimal].self)
        var amounts: [ResourceType: Decimal] = [:]
        for (key, value) in raw {
            guard let type = ResourceType(rawValue: key) else {
                throw GameDataError.unknownResource(key)
            }
            amounts[type] = value
        }
        self.init(amounts)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(Dictionary(uniqueKeysWithValues: amounts.map { ($0.key.rawValue, $0.value) }))
    }
}
