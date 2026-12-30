import Foundation

/// Counts of people (R7, R13). One pool feeds production and construction.
public struct PeopleSummary: Equatable, Sendable {
    public let total: Int
    /// Stationed in open buildings.
    public let stationed: Int
    /// Working on scaffolds.
    public let working: Int
    public var free: Int { total - stationed - working }
    /// Sum of `constructionWorkers` effects, or 1 until the Hall is opened.
    public let constructionCap: Int
    /// `min(cap, people)`: how many can build at once.
    public var effectiveConstructionWorkers: Int { min(constructionCap, total) }
}

public enum People {
    public static func summary(_ state: CityState, data: GameData) -> PeopleSummary {
        let catalog = data.catalog
        let hallOpen = state.buildings.contains { $0.definitionID == GameData.hallID && $0.status == .open }
        let layout = CityLayout.make(state, data: data)
        let effectPeople = EffectsEngine.total(target: "people", in: state, catalog: catalog, layout: layout)
        let effectCap = EffectsEngine.total(target: "constructionWorkers", in: state, catalog: catalog, layout: layout)
        return PeopleSummary(
            total: 1 + Int(truncating: effectPeople as NSDecimalNumber),
            stationed: state.buildings.reduce(0) { $0 + $1.stationed },
            working: state.buildings.reduce(0) { $0 + ($1.scaffold?.workers ?? 0) },
            constructionCap: hallOpen ? Int(truncating: effectCap as NSDecimalNumber) : 1)
    }

    /// Changes that bring assignments back within the people and the cap, after
    /// a house or workshop is lost. The most recently placed buildings lose
    /// people first (the state keeps no assignment times).
    public static func shrinkChanges(_ state: CityState, data: GameData) -> [StateChange] {
        var working = state
        var changes: [StateChange] = []
        func trim(over: Int, workersOnly: Bool) {
            var over = over
            for b in working.buildings.reversed() where over > 0 {
                let workers = min(over, b.scaffold?.workers ?? 0)
                if workers > 0 {
                    let change = StateChange.workersChanged(id: b.id, count: (b.scaffold?.workers ?? 0) - workers)
                    working.apply(change); changes.append(change); over -= workers
                }
                let station = workersOnly ? 0 : min(over, b.stationed)
                if station > 0 {
                    let change = StateChange.stationedChanged(id: b.id, count: b.stationed - station)
                    working.apply(change); changes.append(change); over -= station
                }
            }
        }
        var s = summary(working, data: data)
        trim(over: s.stationed + s.working - s.total, workersOnly: false)
        s = summary(working, data: data)
        trim(over: s.working - s.effectiveConstructionWorkers, workersOnly: true)
        return changes
    }
}
