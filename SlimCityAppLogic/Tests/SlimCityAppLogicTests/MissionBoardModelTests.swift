import Testing
import Foundation
@testable import SlimCityAppLogic
import SlimCityCore
import SlimCityPersistence

private let t0 = Date(timeIntervalSince1970: 1_773_576_000)   // 2026-03-15 12:00 UTC
private var utc: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}
private let day0 = DayKey(date: t0, calendar: utc)

/// All-plains data with the Mission board open from Hall level 1. Edited as text so
/// the exact decimals (1609.344 and so on) stay exact.
private let data: GameData = {
    var text = try! String(contentsOf: dataURL(), encoding: .utf8)
    let side = try! GameData.load().terrain.rows.count
    let plain = (0..<side).map { _ in "\"" + String(repeating: "P", count: side) + "\"" }.joined(separator: ",")
    let terrain = text.range(of: "\"terrain\"")!
    let open = text.range(of: "\"rows\": [", range: terrain.upperBound..<text.endIndex)!
    let close = text.range(of: "]", range: open.upperBound..<text.endIndex)!
    text.replaceSubrange(open.upperBound..<close.lowerBound, with: plain)
    let board = text.range(of: "\"id\": \"board\"")!
    let unlock = text.range(of: "\"unlockLevel\": 3", range: board.upperBound..<text.endIndex)!
    text.replaceSubrange(unlock, with: "\"unlockLevel\": 1")
    return try! GameData.decode(Data(text.utf8))
}()

private func dataURL(file: StaticString = #filePath) -> URL {
    URL(fileURLWithPath: "\(file)").deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("SlimCityCore/Sources/SlimCityCore/Resources/game-data.json")
}

private let allHigh = MissionTotals(steps: 100_000, runMeters: 100_000, strengthMinutes: 500, mindfulMinutes: 500)

@MainActor
private func makeCity(store: PersistenceController? = nil, board: Bool = true, now: Date = t0) -> CityViewModel {
    let vm = CityViewModel(
        data: data, store: store, router: Router(), clock: FixedClock(now),
        defaults: UserDefaults(suiteName: UUID().uuidString)!, calendar: utc)
    vm.beginPlacement(GameData.hallID)
    vm.confirmPlacement()
    vm.setWallet(ResourceBundle(food: 500, wood: 500, stone: 500, gold: 500))
    if board {
        vm.setInstantBuild(true)
        vm.beginPlacement("board")
        vm.tapCell(GridPosition(column: 2, row: -4))
        vm.confirmPlacement()
    }
    return vm
}

@MainActor
@Suite("MissionBoardModel (R3.4 to R3.15, R4.5)")
struct MissionBoardModelTests {
    private func model(
        _ city: CityViewModel, _ health: FakeMissionHealth, store: PersistenceController? = nil, now: Date = t0
    ) -> MissionBoardModel {
        MissionBoardModel(city: city, health: health, store: store, clock: FixedClock(now), calendar: utc)
    }

    @Test("the board is registered")
    func registered() { #expect(FeatureRegistry.isRegistered("missionBoard")) }

    @Test("without a finished board there are no cards and the empty line shows")
    func noBoard() async {
        let health = FakeMissionHealth()
        health.set(allHigh, on: day0)
        let m = model(makeCity(board: false), health)
        await m.refresh()
        #expect(!m.isBuilt)
        #expect(m.cards.isEmpty)
        #expect(m.emptyText == MissionBoardModel.emptyText)
        #expect(m.record == MissionRecord())
    }

    @Test("a built board shows three cards, easy to hard, with the table rewards")
    func cards() async throws {
        let health = FakeMissionHealth()
        health.set(MissionTotals(steps: 500), on: day0)
        let m = model(makeCity(), health)
        await m.refresh()
        #expect(m.isBuilt)
        #expect(m.emptyText == nil)
        #expect(m.cards.map(\.tierTag) == ["Easy", "Medium", "Hard"])
        #expect(Set(m.cards.map(\.id)).count == 3)
        let table: [ResourceType: [Int]] = [
            .gold: [25, 63, 150], .food: [25, 63, 150], .wood: [8, 20, 48], .stone: [3, 8, 18],
        ]
        for (tier, card) in m.cards.enumerated() { #expect(card.reward == table[card.resource]?[tier]) }
        #expect(m.multipliersLine == nil)
        #expect(m.allDoneLine == nil)
    }

    @Test("progress is read live and shown as progress / target with a unit")
    func progressText() async throws {
        let health = FakeMissionHealth()
        health.set(MissionTotals(steps: 500, runMeters: 804.672, strengthMinutes: 2, mindfulMinutes: 1), on: day0)
        let m = model(makeCity(), health)
        await m.refresh()
        for card in m.cards {
            #expect(card.progressText.contains(" / "))
            #expect(["steps", "mi", "min"].contains { card.progressText.hasSuffix($0) })
        }
        let patrol = m.cards.first { $0.id == "patrol" }
        if let patrol { #expect(patrol.progressText.hasPrefix("500 / ")) }
    }

    @Test("a reached target is done, Collect pays once, and the record and wallet are saved")
    func collectOnce() async throws {
        let store = try PersistenceController(inMemory: true)
        let city = makeCity(store: store)
        let health = FakeMissionHealth()
        health.set(allHigh, on: day0)
        let m = model(city, health, store: store)
        await m.refresh()
        #expect(m.cards.allSatisfy { $0.state == .done })

        let first = try #require(m.cards.first)
        let before = city.state.wallet[first.resource]
        #expect(m.collect(first.id))
        #expect(city.state.wallet[first.resource] == before + Decimal(first.reward))
        #expect(m.cards.first?.state == .collected)
        #expect(!m.collect(first.id))
        #expect(city.state.wallet[first.resource] == before + Decimal(first.reward))
        #expect(try store.loadCity()?.state.wallet[first.resource] == before + Decimal(first.reward))

        for card in m.cards { m.collect(card.id) }
        #expect(m.allDoneLine == MissionBoardModel.allDoneText)

        let reloaded = model(city, health, store: store)
        #expect(reloaded.record == m.record)
    }

    @Test("an active card cannot be collected")
    func activeNotCollectable() async throws {
        let health = FakeMissionHealth()
        let m = model(makeCity(), health)
        await m.refresh()
        let card = try #require(m.cards.first)
        #expect(card.state == .active)
        #expect(!m.collect(card.id))
        #expect(!m.collect("nonsense"))
    }

    @Test("done stays when Health data later falls")
    func doneSticks() async {
        let health = FakeMissionHealth()
        health.set(allHigh, on: day0)
        let m = model(makeCity(), health)
        await m.refresh()
        health.set(MissionTotals(), on: day0)
        await m.refresh()
        #expect(m.cards.allSatisfy { $0.state == .done })
    }

    @Test("a failed read shows zero progress, keeps Reflection in, and the next refresh recovers")
    func failedRead() async {
        let health = FakeMissionHealth()
        health.set(allHigh, on: day0)
        health.setFailing(true)
        let m = model(makeCity(), health)
        await m.refresh()
        #expect(m.readFailed)
        #expect(m.readFailedLine == MissionBoardModel.readFailedText)
        #expect(m.reflectionAvailable)
        #expect(m.cards.allSatisfy { $0.state == .active && $0.fraction == 0 })
        health.setFailing(false)
        await m.refresh()
        #expect(!m.readFailed)
        #expect(m.readFailedLine == nil)
        #expect(m.cards.allSatisfy { $0.state == .done })
    }

    @Test("Reflection drops out, with the note, when Health has no Mindful Minutes")
    func reflectionDrops() async {
        let health = FakeMissionHealth()
        health.setHasMindful(false)
        let m = model(makeCity(), health)
        await m.refresh()
        #expect(m.cards.count == 3)
        #expect(!m.cards.contains { $0.id == "reflection" })
        #expect(m.reflectionNoteText == MissionBoardModel.reflectionNote)
        health.setHasMindful(true)
        await m.refresh()
        #expect(m.reflectionNoteText == nil)
    }

    @Test("the hours-left text counts to local midnight")
    func hoursLeft() {
        let health = FakeMissionHealth()
        let city = makeCity()
        #expect(model(city, health).hoursLeftText == "12 h left")
        #expect(model(city, health, now: t0.addingTimeInterval(11.5 * 3600)).hoursLeftText == "30 min left")
    }

    @Test("a new day starts fresh: yesterday's flags do not carry over")
    func newDay() async {
        let store = try! PersistenceController(inMemory: true)
        let city = makeCity(store: store)
        let health = FakeMissionHealth()
        health.set(allHigh, on: day0)
        let m = model(city, health, store: store)
        await m.refresh()
        let tomorrow = model(city, health, store: store, now: t0.addingTimeInterval(86_400))
        await tomorrow.refresh()
        #expect(tomorrow.cards.allSatisfy { $0.state == .active })
    }

    @Test("deleting the board keeps today's flags and drops older days")
    func deleteKeepsToday() async throws {
        let store = try PersistenceController(inMemory: true)
        let city = makeCity(store: store)
        let health = FakeMissionHealth()
        health.set(allHigh, on: day0)
        let m = model(city, health, store: store)
        await m.refresh()
        let card = try #require(m.cards.first)
        #expect(m.collect(card.id))

        // An older day sits in the record too.
        var record = m.record
        record.set(MissionFlag(done: true, collected: true), kind: "patrol", day: DayKey(year: 2026, month: 3, day: 13))
        try FeatureStore(store).save(record, featureId: "missionBoard")

        let board = try #require(city.state.buildings.first { $0.definitionID == "board" })
        city.beginEdit(board.id)
        city.requestDelete()
        city.confirmDelete()
        #expect(city.state.building(board.id) == nil)

        let kept = try #require(try FeatureStore(store).load("missionBoard", as: MissionRecord.self))
        #expect(kept.flag(kind: card.id, day: day0).collected)
        #expect(kept.days.keys.sorted() == ["2026-03-15"])

        // A rebuild the same day cannot collect again.
        let rebuilt = model(city, health, store: store)
        city.setInstantBuild(true)
        city.beginPlacement("board")
        city.tapCell(GridPosition(column: 2, row: -4))
        city.confirmPlacement()
        await rebuilt.refresh()
        #expect(rebuilt.cards.first { $0.id == card.id }?.state == .collected)
        #expect(!rebuilt.collect(card.id))
    }

    @Test("deleting the board with nothing for today erases the record")
    func deleteErasesWhenEmpty() async throws {
        let store = try PersistenceController(inMemory: true)
        let city = makeCity(store: store)
        var record = MissionRecord()
        record.set(MissionFlag(done: true, collected: true), kind: "patrol", day: DayKey(year: 2026, month: 3, day: 13))
        try FeatureStore(store).save(record, featureId: "missionBoard")
        let board = try #require(city.state.buildings.first { $0.definitionID == "board" })
        city.beginEdit(board.id)
        city.requestDelete()
        city.confirmDelete()
        #expect(try store.loadFeature("missionBoard") == nil)
    }
}
