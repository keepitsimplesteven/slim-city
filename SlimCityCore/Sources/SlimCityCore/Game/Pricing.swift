import Foundation

extension Decimal {
    /// `self` to a whole, non-negative power, by repeated multiplication.
    func power(_ exponent: Int) -> Decimal {
        var result: Decimal = 1
        for _ in 0..<max(0, exponent) { result *= self }
        return result
    }
}

/// Copy pricing (R5.2): `baseCost x growth^(copies owned)`.
///
/// The price follows only the copy count, so deleting a copy lowers the next
/// price. Every copy counts, including scaffolds.
public enum Pricing {
    public static func cost(of definition: BuildingDefinition, in state: CityState, data: GameData) -> ResourceBundle {
        let copies = state.buildings.filter { $0.definitionID == definition.id }.count
        let growth = definition.costGrowth ?? data.costGrowth
        return definition.baseCost.scaled(by: growth.power(copies))
    }
}
