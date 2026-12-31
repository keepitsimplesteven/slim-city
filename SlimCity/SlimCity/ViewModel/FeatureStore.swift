import Foundation
import SlimCityPersistence

/// Loads, saves and deletes one `Codable` record under a `featureId` (R1.2).
///
/// A feature keeps its own data apart from the city. `load` returns nil when
/// none exists, which callers read as the empty record. The JSON uses sorted keys
/// and ISO 8601 dates, so the same record always gives the same bytes.
struct FeatureStore {
    private let store: PersistenceController

    init(_ store: PersistenceController) { self.store = store }

    func load<Record: Decodable>(_ featureId: String, as type: Record.Type = Record.self) throws -> Record? {
        guard let payload = try store.loadFeature(featureId) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Record.self, from: payload)
    }

    func save<Record: Encodable>(_ record: Record, featureId: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try store.saveFeature(featureId, payload: try encoder.encode(record))
    }

    func delete(_ featureId: String) throws {
        try store.deleteFeature(featureId)
    }
}
