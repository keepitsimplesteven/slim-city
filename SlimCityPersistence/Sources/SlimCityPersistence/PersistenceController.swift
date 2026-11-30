import Foundation
import SwiftData
import SlimCityCore

/// Owns the SwiftData `ModelContainer` and exposes save and load in terms of
/// pure `SlimCityCore` types. It also is the Core `StateLogStore`.
///
/// The app talks to this class and never touches `@Model` objects. Each call
/// uses its own short-lived `ModelContext`, so calls need no actor.
@available(iOS 17, watchOS 10, macOS 14, *)
public final class PersistenceController: StateLogStore, Sendable {
    public let container: ModelContainer

    /// Creates a controller.
    /// - Parameter inMemory: when true nothing is written to disk (tests and
    ///   previews).
    ///
    /// On launch the stored `schemaVersion` is compared to the data file's. A
    /// different one wipes the store (R16.9, D10). A store the new schema cannot
    /// open (a pre-MVP save) is deleted and made again.
    ///
    /// CLOUDKIT SYNC, SINGLE FLIP POINT: set `cloudKitDatabase: .automatic` on
    /// the `ModelConfiguration` below and add the entitlement. Keep `.none` for
    /// the MVP.
    public init(inMemory: Bool = false) throws {
        let schema = Schema(Self.models)
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            cloudKitDatabase: .none // <- flip to .automatic to enable sync
        )
        do {
            self.container = try ModelContainer(for: schema, configurations: [configuration])
        } catch where !inMemory {
            // shortcut: any open failure deletes the store. Narrow to migration errors if that bites.
            for suffix in ["", "-shm", "-wal"] {
                try? FileManager.default.removeItem(at: URL(fileURLWithPath: configuration.url.path + suffix))
            }
            self.container = try ModelContainer(for: schema, configurations: [configuration])
        }
        _ = try wipeIfSchemaChanged(expected: try GameData.load().schemaVersion)
    }

    static let models: [any PersistentModel.Type] = [
        StoredCity.self, StoredBuilding.self, StoredPaidProgress.self, StoredLogEntry.self,
        StoredLogBaseline.self, StoredFeatureData.self, StoredSeenHint.self, StoredSettings.self,
    ]

    private func context() -> ModelContext { ModelContext(container) }

    // MARK: - Wipe on schema change (3.3)

    /// Deletes everything when the stored city has another schema version.
    /// Returns true when it wiped. A store with no city is left alone.
    @discardableResult
    public func wipeIfSchemaChanged(expected: Int) throws -> Bool {
        let ctx = context()
        guard let city = try ctx.fetch(FetchDescriptor<StoredCity>()).first, city.schemaVersion != expected else {
            return false
        }
        try deleteAll()
        return true
    }

    /// Deletes every saved row (a reset).
    public func deleteAll() throws {
        let ctx = context()
        try ctx.delete(model: StoredBuilding.self)
        try ctx.delete(model: StoredCity.self)
        try ctx.delete(model: StoredPaidProgress.self)
        try ctx.delete(model: StoredLogEntry.self)
        try ctx.delete(model: StoredLogBaseline.self)
        try ctx.delete(model: StoredFeatureData.self)
        try ctx.delete(model: StoredSeenHint.self)
        try ctx.delete(model: StoredSettings.self)
        try ctx.save()
    }

    // MARK: - City

    /// Saves the city, replacing the existing one (the MVP has a single city).
    public func saveCity(_ snapshot: CitySnapshot) throws {
        let ctx = context()
        try ctx.delete(model: StoredBuilding.self)
        try ctx.delete(model: StoredCity.self)
        let city = StoredCity()
        ctx.insert(city)
        try city.apply(snapshot)
        try ctx.save()
    }

    public func loadCity() throws -> CitySnapshot? {
        try context().fetch(FetchDescriptor<StoredCity>()).first?.snapshot()
    }

    // MARK: - State log (StateLogStore)

    public func baseline() throws -> CityState {
        guard let row = try context().fetch(FetchDescriptor<StoredLogBaseline>()).first else { return CityState() }
        return try Coding.decode(CityState.self, row.payload)
    }

    public func entries(since: Date) throws -> [TimedChange] {
        try logEntries(since: since)
    }

    public func append(_ change: TimedChange) throws {
        try appendLog(change)
    }

    public func prune(before: Date, newBaseline: CityState) throws {
        try pruneLog(before: before, newBaseline: newBaseline)
    }

    public func appendLog(_ change: TimedChange) throws {
        let ctx = context()
        var last = FetchDescriptor<StoredLogEntry>(sortBy: [SortDescriptor(\.sequence, order: .reverse)])
        last.fetchLimit = 1
        let row = StoredLogEntry()
        row.sequence = (try ctx.fetch(last).first?.sequence ?? 0) + 1
        row.time = change.time
        row.kind = change.change.kind
        row.payload = try Coding.encode(change.change)
        ctx.insert(row)
        try ctx.save()
    }

    /// Entries at or after `since`, in the order they were appended.
    public func logEntries(since: Date = .distantPast) throws -> [TimedChange] {
        let descriptor = FetchDescriptor<StoredLogEntry>(
            predicate: #Predicate { $0.time >= since }, sortBy: [SortDescriptor(\.sequence)])
        return try context().fetch(descriptor).map {
            TimedChange(time: $0.time, change: try Coding.decode(StateChange.self, $0.payload))
        }
    }

    /// Deletes entries before `before` and stores the folded baseline.
    public func pruneLog(before: Date, newBaseline: CityState) throws {
        let ctx = context()
        try ctx.delete(model: StoredLogEntry.self, where: #Predicate { $0.time < before })
        try ctx.delete(model: StoredLogBaseline.self)
        let row = StoredLogBaseline()
        row.payload = try Coding.encode(newBaseline)
        ctx.insert(row)
        try ctx.save()
    }

    // MARK: - Paid progress and goals

    public func savePaid(_ paid: PaidProgress) throws {
        let ctx = context()
        try ctx.delete(model: StoredPaidProgress.self)
        for row in paid.rows {
            let stored = StoredPaidProgress()
            stored.apply(row)
            ctx.insert(stored)
        }
        try ctx.save()
    }

    public func loadPaid() throws -> PaidProgress {
        PaidProgress(rows: try context().fetch(FetchDescriptor<StoredPaidProgress>()).compactMap { $0.row() })
    }

    // MARK: - Feature data (R15.5)

    /// A feature keeps its data under its `featureId`, apart from the city.
    public func saveFeature(_ featureId: String, payload: Data) throws {
        let ctx = context()
        try ctx.delete(model: StoredFeatureData.self, where: #Predicate { $0.featureId == featureId })
        let row = StoredFeatureData()
        row.featureId = featureId
        row.payload = payload
        ctx.insert(row)
        try ctx.save()
    }

    public func loadFeature(_ featureId: String) throws -> Data? {
        try context().fetch(FetchDescriptor<StoredFeatureData>(
            predicate: #Predicate { $0.featureId == featureId })).first?.payload
    }

    /// Erases a feature's data. Called when its building is deleted (R10.8).
    public func deleteFeature(_ featureId: String) throws {
        let ctx = context()
        try ctx.delete(model: StoredFeatureData.self, where: #Predicate { $0.featureId == featureId })
        try ctx.save()
    }

    // MARK: - Hints and settings

    public func markHintSeen(_ hintID: String) throws {
        let ctx = context()
        guard try ctx.fetch(FetchDescriptor<StoredSeenHint>(predicate: #Predicate { $0.hintID == hintID })).isEmpty else { return }
        let row = StoredSeenHint()
        row.hintID = hintID
        ctx.insert(row)
        try ctx.save()
    }

    public func seenHints() throws -> Set<String> {
        Set(try context().fetch(FetchDescriptor<StoredSeenHint>()).map(\.hintID))
    }

    /// "Show all tips again".
    public func clearSeenHints() throws {
        let ctx = context()
        try ctx.delete(model: StoredSeenHint.self)
        try ctx.save()
    }

    /// The "Show tips" setting. True until it is turned off.
    public func showTips() throws -> Bool {
        try context().fetch(FetchDescriptor<StoredSettings>()).first?.showTips ?? true
    }

    public func setShowTips(_ on: Bool) throws {
        let ctx = context()
        let row = try ctx.fetch(FetchDescriptor<StoredSettings>()).first ?? {
            let new = StoredSettings()
            ctx.insert(new)
            return new
        }()
        row.showTips = on
        try ctx.save()
    }

    /// Seen hints and the tips switch as the Core `HintState`.
    public func hintState() throws -> HintState {
        HintState(seen: try seenHints(), tipsOn: try showTips())
    }
}
