import Testing
import Foundation
@testable import SlimCityAppLogic
import SlimCityPersistence

private struct Record: Codable, Equatable {
    var count: Int
    var at: Date
}

@Suite("FeatureStore (R1.2)")
struct FeatureStoreTests {
    private func make() throws -> FeatureStore {
        FeatureStore(try PersistenceController(inMemory: true))
    }

    @Test("nothing saved loads as nil")
    func empty() throws {
        #expect(try make().load("dock", as: Record.self) == nil)
    }

    @Test("a record round-trips, dates included")
    func roundTrip() throws {
        let store = try make()
        let record = Record(count: 3, at: Date(timeIntervalSince1970: 1_773_576_000))
        try store.save(record, featureId: "dock")
        #expect(try store.load("dock", as: Record.self) == record)
    }

    @Test("saving again replaces the record")
    func replace() throws {
        let store = try make()
        let at = Date(timeIntervalSince1970: 0)
        try store.save(Record(count: 1, at: at), featureId: "dock")
        try store.save(Record(count: 2, at: at), featureId: "dock")
        #expect(try store.load("dock", as: Record.self)?.count == 2)
    }

    @Test("delete erases only that feature")
    func delete() throws {
        let store = try make()
        let at = Date(timeIntervalSince1970: 0)
        try store.save(Record(count: 1, at: at), featureId: "dock")
        try store.save(Record(count: 9, at: at), featureId: "marketplace")
        try store.delete("dock")
        #expect(try store.load("dock", as: Record.self) == nil)
        #expect(try store.load("marketplace", as: Record.self)?.count == 9)
    }

    @Test("the same record gives the same bytes")
    func stable() throws {
        let p = try PersistenceController(inMemory: true)
        let store = FeatureStore(p)
        try store.save(Record(count: 1, at: Date(timeIntervalSince1970: 5)), featureId: "a")
        let first = try p.loadFeature("a")
        try store.save(Record(count: 1, at: Date(timeIntervalSince1970: 5)), featureId: "a")
        #expect(try p.loadFeature("a") == first)
    }
}
