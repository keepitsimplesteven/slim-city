/// The four resources a city earns and spends.
///
/// Each one is tied to a Health source by the data file (`resources` section),
/// not by code. Raw values are stable strings: they are the keys in
/// `game-data.json` and in saved data.
public enum ResourceType: String, CaseIterable, Codable, Sendable, Hashable {
    case food
    case wood
    case stone
    case gold
}
