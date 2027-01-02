import Testing
import Foundation
import simd
@testable import SlimCityAppLogic
import SlimCityCore
import SlimCityPersistence

// Tests for the UI slot models and behavior (tasks 5.3 to 5.12). Headless: they
// check what the views read and call, not how anything looks.

private let data: GameData = { try! GameData.loadAllPlains() }()
private let t0 = Date(timeIntervalSince1970: 1_773_576_000)   // 2026-03-15 12:00 UTC
private let today = DayKey(year: 2026, month: 3, day: 15)
private var utc: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

@MainActor
private func makeVM(
    data: GameData = data, store: PersistenceController? = nil, defaults: UserDefaults? = nil, now: Date = t0
) -> CityViewModel {
    CityViewModel(
        data: data, store: store, router: Router(), clock: FixedClock(now),
        defaults: defaults ?? UserDefaults(suiteName: UUID().uuidString)!, calendar: utc)
}

/// A VM with the Hall placed and opened, and plenty of resources.
@MainActor
private func vmWithHall(data: GameData = data, store: PersistenceController? = nil, defaults: UserDefaults? = nil) throws -> CityViewModel {
    let vm = makeVM(data: data, store: store, defaults: defaults)
    vm.beginPlacement(GameData.hallID)
    vm.confirmPlacement()
    vm.openBuilding(try #require(vm.state.buildings.first).id)
    for type in ResourceType.allCases { vm.debugAdd(type, amount: 500) }
    // Drop the hint the Hall raised, so tests see only the hints they raise.
    vm.turnTipsOff()
    vm.setTips(true)
    vm.router.dismiss()
    return vm
}

@MainActor
private func place(_ vm: CityViewModel, _ id: String, _ cell: GridPosition) {
    vm.beginPlacement(id)
    vm.tapCell(cell)
    vm.confirmPlacement()
    vm.router.dismiss()
}

/// A sync report built by hand, so the view model can be driven without Health.
@MainActor
private func report(
    _ vm: CityViewModel, payout: ResourceBundle = .zero, paid: PaidProgress? = nil, foodEaten: Decimal = 0,
    capReached: Set<ResourceType> = [], readyIDs: [UUID] = [], state: CityState? = nil, at: Date = t0,
    newestSampleAt: Date? = nil
) -> SyncReport {
    let s = state ?? vm.state
    let p = paid ?? vm.paid
    let result = SyncResult(events: [], paid: p, payout: payout, capReached: capReached, at: at)
    return SyncReport(
        state: s, paid: p, food: FoodState(lastFoodAt: at), foodReport: FoodReport(), result: result,
        readyIDs: readyIDs, log: vm.log, at: at,
        collected: CollectedPayload(gained: payout, foodEaten: foodEaten, capReached: capReached, sinceLast: 600),
        newestSampleAt: newestSampleAt)
}

// MARK: - 5.3, 5.4: header and popovers

@MainActor
@Suite("Header and popovers")
struct HeaderPopoverTests {
    @Test("the header shows four whole-number resources and people used/total")
    func header() throws {
        let vm = makeVM()
        vm.beginPlacement(GameData.hallID)
        vm.confirmPlacement()
        let h = vm.header
        #expect(h.wallet[.wood] == 30 && h.wallet[.gold] == 100 && h.wallet[.food] == 0 && h.wallet[.stone] == 0)
        #expect(h.peopleUsed == 0 && h.peopleTotal == 2)         // the open Hall gives one person
        #expect(h.foodIsRed)
    }

    @Test("a resource popover reads collected today and percent remaining")
    func popover() throws {
        let vm = try vmWithHall()
        var paid = PaidProgress()
        paid.paid[PaidKey(source: .move, day: today)] = Decimal(string: "0.5")!
        vm.handle(.synced(report(vm, payout: ResourceBundle(food: Decimal(string: "60.5")!), paid: paid)))
        let model = vm.resourcePopover(.food)
        #expect(model.collectedToday == 60)
        #expect(model.percentRemaining == 66)             // (1.5 - 0.5) / 1.5
        #expect(!model.maxReached)
        #expect(model.percentRemaining == 66)
        #expect(model.text.hasPrefix("Food: 60 collected (50%)"))   // the ring percent, not collected / total
        #expect(model.breakdown.total == 100)                       // food base 100, no food buildings yet
        #expect(model.text.contains("Closing your move ring gives 100 Food."))
        #expect(model.text.contains("100 base + 0 building bonus\nx 1 worker bonus"))
        #expect(!vm.header.capReached.contains(.food))
    }

    @Test("at the daily max the popover says so and the header marks the resource")
    func maxReached() throws {
        let vm = try vmWithHall()
        var paid = PaidProgress()
        paid.paid[PaidKey(source: .move, day: today)] = Decimal(string: "1.5")!
        vm.handle(.synced(report(vm, payout: ResourceBundle(food: 150), paid: paid, capReached: [.food])))
        let text = vm.resourcePopover(.food).text
        #expect(text.hasPrefix("Food: 150 collected (150%)"))   // past 100% is shown as is
        #expect(text.contains("Daily max reached"))
        #expect(vm.header.capReached == [.food])
        #expect(vm.capColorName == data.hud.capColor)
    }

    @Test("collected today carries over a relaunch with the same defaults, and resets on a new day")
    func collectedTodaySaved() throws {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let vm = try vmWithHall(defaults: defaults)
        vm.handle(.synced(report(vm, payout: ResourceBundle(wood: 12))))
        #expect(makeVM(defaults: defaults).resourcePopover(.wood).collectedToday == 12)
        let tomorrow = makeVM(defaults: defaults, now: t0.addingTimeInterval(86_400))
        #expect(tomorrow.resourcePopover(.wood).collectedToday == 0)
    }

    @Test("the people popover splits free and working people with their food")
    func people() throws {
        let vm = try vmWithHall()
        place(vm, "house", GridPosition(column: 2, row: -4))
        var s = vm.state
        let i = try #require(s.buildings.firstIndex { $0.definitionID == "house" })
        s.buildings[i].status = .open
        s.buildings.append(PlacedBuilding(definitionID: "farm", anchor: GridPosition(column: -4, row: -4), status: .open, stationed: 1))
        vm.handle(.synced(report(vm, state: s)))
        let m = vm.peoplePopover                         // Hall 1 + house 2 + base 1 = 4 people, 1 working
        #expect(m.workingPeople == 1 && m.freePeople == 3)
        #expect(m.foodPerInterval == 2)                  // 4 x 12 / 24
        #expect(m.workingFood == Decimal(string: "0.5")!)
        #expect(m.freeFood == Decimal(string: "1.5")!)
        #expect(!m.showBuildHouseHint)
    }

    @Test("with nobody free the popover says to build a house")
    func noFree() throws {
        let vm = makeVM()
        vm.beginPlacement(GameData.hallID)
        vm.confirmPlacement()
        var s = vm.state
        s.buildings.append(PlacedBuilding(definitionID: "farm", anchor: GridPosition(column: -4, row: -4), status: .open, stationed: 2))
        vm.handle(.synced(report(vm, state: s)))
        #expect(vm.peoplePopover.showBuildHouseHint)
        #expect(PeoplePopoverModel.buildHouseText == "Build a house for more people")
    }

    @Test("sync age text and fade")
    func syncAge() {
        #expect(SyncAge.text(last: nil, now: t0) == "Not synced yet")
        #expect(SyncAge.text(last: t0, now: t0) == "Last synced just now")
        #expect(SyncAge.text(last: t0, now: t0.addingTimeInterval(300)) == "Last synced 5 min ago")
        #expect(SyncAge.text(last: t0, now: t0.addingTimeInterval(7200)) == "Last synced 2 h ago")
        #expect(SyncAge.opacity(last: t0, now: t0.addingTimeInterval(60), fadeMinutes: 60) == 1)
        #expect(SyncAge.opacity(last: t0, now: t0.addingTimeInterval(3601), fadeMinutes: 60) < 1)
        #expect(SyncAge.opacity(last: nil, now: t0, fadeMinutes: 60) < 1)
    }

    @Test("data staleness follows the newest Health sample, not the last read")
    func dataStale() {
        #expect(SyncAge.isDataStale(newestSample: nil, now: t0, staleMinutes: 180))
        #expect(!SyncAge.isDataStale(newestSample: t0.addingTimeInterval(-179 * 60), now: t0, staleMinutes: 180))
        #expect(SyncAge.isDataStale(newestSample: t0.addingTimeInterval(-181 * 60), now: t0, staleMinutes: 180))
    }

    @Test("the stale note shows when a fresh read returns only an old sample")
    func staleNoteUsesSample() throws {
        let vm = try vmWithHall()
        vm.handle(.synced(report(vm, newestSampleAt: t0.addingTimeInterval(-4 * 3600))))
        #expect(vm.syncNote == data.hud.staleNote)
        vm.handle(.synced(report(vm, newestSampleAt: t0.addingTimeInterval(-600))))
        #expect(vm.syncNote == nil)
    }

    @Test("refreshNow runs the forced sync once and shows syncing meanwhile")
    func refreshNow() async throws {
        let vm = try vmWithHall()
        var calls = 0
        var sawSyncing = false
        vm.forceSync = { calls += 1; sawSyncing = vm.isRefreshing }
        await vm.refreshNow()
        #expect(calls == 1)
        #expect(sawSyncing)
        #expect(!vm.isRefreshing)
    }

    @Test("Settings opens from the router and nothing else is in it but the tips switch and show again")
    func settings() throws {
        let vm = try vmWithHall()
        vm.openSettings()
        #expect(vm.router.current == .settings)
        vm.setTips(false)
        #expect(!vm.hintState.tipsOn)
        vm.setTips(true)
        vm.gotIt(data.hints[0])
        vm.showAllTipsAgain()
        #expect(vm.hintState.seen.isEmpty)
    }
}

// MARK: - 5.5: collected modal

@MainActor
@Suite("Collected modal")
struct CollectedModalTests {
    @Test("the modal lists gains, food eaten, daily max and time since last, and nothing else")
    func content() {
        let payload = CollectedPayload(
            gained: ResourceBundle(food: Decimal(string: "60.9")!, wood: 15), foodEaten: 3, capReached: [.wood], sinceLast: 5400)
        let view = CollectedView.make(payload)
        #expect(view.gained.map(\.type) == [.food, .wood])
        #expect(view.gained.map(\.amount) == [60, 15])        // cut off, not rounded
        #expect(view.foodEaten == 3)
        #expect(view.maxReached == [.wood])
        #expect(CollectedView.maxReachedText == "Daily max reached")
        #expect(view.sinceLastText == "Since last collected: 1 h 30 min")
    }

    @Test("a first sync has no since-last line")
    func first() {
        let view = CollectedView.make(CollectedPayload(gained: ResourceBundle(gold: 1), foodEaten: 0, capReached: [], sinceLast: nil))
        #expect(view.sinceLastText == nil)
    }

    @Test("the default form is the modal; a sync with nothing new shows nothing")
    func defaultModal() throws {
        let vm = try vmWithHall()
        #expect(data.hud.payoutForm == "modal")
        vm.handle(.synced(report(vm)))
        #expect(vm.router.current == nil)
        vm.handle(.synced(report(vm, payout: ResourceBundle(gold: 5))))
        if case .collected = vm.router.current {} else { Issue.record("expected the collected modal") }
        #expect(vm.floatingGains.isEmpty)
    }

    private func minimalData() throws -> GameData {
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(data)) as? [String: Any])
        var hud = json["hud"] as! [String: Any]
        hud["payoutForm"] = "minimal"
        json["hud"] = hud
        return try GameData.decode(JSONSerialization.data(withJSONObject: json))
    }

    @Test("the minimal form floats +N instead of a modal, and merges syncs close together")
    func minimal() throws {
        let vm = try vmWithHall(data: try minimalData())
        vm.handle(.synced(report(vm, payout: ResourceBundle(food: 5), at: t0)))
        vm.handle(.synced(report(vm, payout: ResourceBundle(food: 7, gold: 1), at: t0.addingTimeInterval(10))))
        #expect(vm.router.current == nil)
        #expect(vm.floatingGains == ResourceBundle(food: 12, gold: 1))
        #expect(vm.header.floatingGains == vm.floatingGains)
        vm.handle(.synced(report(vm, payout: ResourceBundle(food: 2), at: t0.addingTimeInterval(500))))
        #expect(vm.floatingGains == ResourceBundle(food: 2))       // too far apart: starts over
        vm.clearFloating()
        #expect(vm.floatingGains.isEmpty)
    }
}

// MARK: - 5.6: build carousel

@MainActor
@Suite("Build carousel")
struct CarouselTests {
    @Test("locked entries stay with their Hall level; unlocked show current cost, no effort")
    func entries() throws {
        let vm = try vmWithHall()
        let farm = try #require(vm.menu.first { $0.id == "farm" })
        #expect(farm.lockedUntilLevel == nil)
        #expect(farm.cost == ResourceBundle(wood: 24, gold: 30))
        let mill = try #require(vm.menu.first { $0.id == "mill" })
        #expect(mill.lockedUntilLevel == 2)
        #expect(vm.menu.map(\.id) == ["house", "farm", "mill", "quarry", "carpenter", "board", "dock", "market", "bank", "records", "road"])
    }

    @Test("with nothing buildable the carousel is still all locked rows")
    func nothingBuildable() {
        let vm = makeVM()
        vm.beginPlacement(GameData.hallID)
        vm.confirmPlacement()                    // Hall is ready, not opened: level 1 still unlocks house and farm
        #expect(vm.menu.filter { $0.lockedUntilLevel != nil }.count == 9)
    }

    @Test("tapping an entry starts placement and closes the carousel; a locked one is refused")
    func start() throws {
        let vm = try vmWithHall()
        vm.router.present(.buildCarousel)
        vm.beginPlacement("house")
        #expect(vm.router.current == nil)
        #expect(vm.preview?.definitionID == "house")
        vm.cancelPlacement()
        vm.beginPlacement("bank")
        #expect(vm.preview == nil)
        #expect(vm.lastError == .locked(level: 4))
    }
}

// MARK: - 5.7: placement preview and edit controls

@MainActor
@Suite("Placement and edit controls")
struct EditControlTests {
    @Test("footer Edit enters a pick mode; the next building tapped is edited; empty ground leaves it")
    func picking() throws {
        let vm = try vmWithHall()
        place(vm, "house", GridPosition(column: 2, row: -4))
        let house = vm.state.buildings[1]
        vm.beginEditPicking()
        #expect(vm.editPicking)
        vm.tapCell(GridPosition(column: 2, row: -4))
        #expect(vm.editingID == house.id)
        #expect(!vm.editPicking)
        vm.endEdit()
        vm.beginEditPicking()
        vm.tapCell(GridPosition(column: -4, row: 2))     // empty ground
        #expect(!vm.editPicking)
        #expect(vm.editingID == nil)
        #expect(vm.router.current == nil)
    }

    @Test("picking does nothing on an empty city or during placement")
    func pickingGuards() throws {
        let empty = makeVM()
        empty.beginEditPicking()
        #expect(!empty.editPicking)
        let vm = try vmWithHall()
        vm.beginPlacement("house")
        vm.beginEditPicking()
        #expect(!vm.editPicking)
    }

    @Test("the Edit button in the sheet and the footer reach the same edit mode")
    func bothEntries() throws {
        let vm = try vmWithHall()
        place(vm, "house", GridPosition(column: 2, row: -4))
        let house = vm.state.buildings[1]
        vm.openSheet(house.id)
        vm.beginEdit(house.id)
        #expect(vm.editingID == house.id)
        #expect(vm.router.current == nil)
    }

    @Test("a scaffold can be moved, turned and cancelled in edit mode")
    func scaffoldEdit() throws {
        let vm = try vmWithHall()
        place(vm, "farm", GridPosition(column: -4, row: -4))
        let farm = vm.state.buildings[1]
        vm.beginEdit(farm.id)
        vm.tapCell(GridPosition(column: -4, row: 1))
        #expect(vm.state.building(farm.id)?.anchor == GridPosition(column: -4, row: 1))
        vm.editRotate()
        #expect(vm.state.building(farm.id)?.rotation == 1)
        vm.endEdit()
        vm.cancelConstruction(farm.id)
        #expect(vm.state.building(farm.id) == nil)
    }

    @Test("a square building turns in place and keeps its corner")
    func turnKeepsCorner() throws {
        let vm = try vmWithHall()
        place(vm, "farm", GridPosition(column: -4, row: 0))
        let farm = vm.state.buildings[1]
        vm.beginEdit(farm.id)
        vm.tapCell(GridPosition(column: -4, row: 1))
        vm.editRotate()
        #expect(vm.state.building(farm.id)?.rotation == 1)
        #expect(vm.state.building(farm.id)?.anchor == GridPosition(column: -4, row: 1))
    }

    @Test("a turn that would leave the grid is refused")
    func turnRefused() throws {
        let vm = try vmWithHall()
        // A 2x3 mill at column 3 turns into 3 wide and runs off the 8x8 grid.
        var s = vm.state
        let mill = PlacedBuilding(definitionID: "mill", anchor: GridPosition(column: 3, row: 0), status: .open)
        s.buildings.append(mill)
        vm.handle(.synced(report(vm, state: s)))
        vm.beginEdit(mill.id)
        vm.editRotate()
        #expect(vm.lastError == .outOfBounds)
        #expect(vm.state.building(mill.id)?.rotation == 0)
    }

    @Test("a placement preview uses the camera: screen and ground round-trip")
    func cameraProjection() {
        var rig = CameraRig(gridSpan: 8)
        rig.pan(dx: 30, dy: -20, viewWidth: 400)
        let ground = SIMD2<Double>(1.5, -2.5)
        let screen = rig.screenPoint(ground: ground, viewWidth: 400, viewHeight: 800)
        let back = rig.groundPoint(screenX: Double(screen.x), screenY: Double(screen.y), viewWidth: 400, viewHeight: 800)
        #expect(simd_length(back - ground) < 1e-9)
    }
}

// MARK: - 5.8: building sheet

@MainActor
@Suite("Building sheet")
struct BuildingSheetTests {
    @Test("one sheet, a body per state")
    func bodies() throws {
        let vm = try vmWithHall()
        place(vm, "farm", GridPosition(column: -4, row: -4))
        let farm = vm.state.buildings[1]
        #expect(vm.sheetModel(for: farm).kind == .scaffold)
        #expect(vm.sheetModel(for: PlacedBuilding(definitionID: "farm", anchor: GridPosition(column: 0, row: 0), status: .ready)).kind == .ready)
        #expect(vm.sheetModel(for: PlacedBuilding(definitionID: "farm", anchor: GridPosition(column: 0, row: 0), status: .open)).kind == .open)
        #expect(vm.sheetModel(for: PlacedBuilding(definitionID: "board", anchor: GridPosition(column: 0, row: 0), status: .open)).kind == .open)
        #expect(vm.sheetModel(for: PlacedBuilding(definitionID: "market", anchor: GridPosition(column: 0, row: 0), status: .open)).kind == .open)
        #expect(vm.sheetModel(for: PlacedBuilding(definitionID: "board", anchor: GridPosition(column: 0, row: 0), status: .ready)).kind == .ready)
        #expect(FeatureRegistry.registered == ["marketplace", "missionBoard", "dock"])
    }

    @Test("an open building with an upgrade running uses the open body plus the upgrade part")
    func upgradePart() {
        let vm = makeVM()
        let running = PlacedBuilding(
            definitionID: "farm", anchor: GridPosition(column: 0, row: 0), status: .open,
            scaffold: Scaffold(target: .upgrade("farm.1"), cost: ResourceBundle(wood: 24), workers: 1))
        let m = vm.sheetModel(for: running)
        #expect(m.kind == .open && m.upgradeInProgress && !m.upgradeReady)
        var ready = running
        ready.scaffold?.ready = true
        let r = vm.sheetModel(for: ready)
        #expect(r.kind == .open && !r.upgradeInProgress && r.upgradeReady)
    }

    @Test("the Upgrade menu lists what is left and why a choice is blocked")
    func upgradeMenu() throws {
        let vm = try vmWithHall()
        place(vm, "farm", GridPosition(column: -4, row: -4))
        let farm = vm.state.buildings[1]
        #expect(vm.upgradeChoices(for: farm.id).first?.blockedBy == .wrongStatus)   // still a scaffold
        var s = vm.state
        s.buildings[1].status = .open
        s.buildings[1].scaffold = nil
        vm.handle(.synced(report(vm, state: s)))
        let choices = vm.upgradeChoices(for: farm.id)
        #expect(choices.map(\.id) == ["farm.1"])
        #expect(choices[0].blockedBy == nil)
        let hall = vm.state.buildings[0]
        let hallChoices = vm.upgradeChoices(for: hall.id)
        #expect(hallChoices.map(\.id) == ["hall.2", "hall.3", "hall.4", "hall.5"])
        #expect(hallChoices[0].blockedBy == .needsBuildings(["house"]))
        #expect(hallChoices[1].blockedBy != nil)
    }

    @Test("effect text")
    func effectText() {
        #expect(EffectText.describe(Effect(kind: .add, target: "food", amount: 10)) == "+10 food")
        #expect(EffectText.describe(Effect(kind: .multiply, target: "food", amount: Decimal(string: "1.1")!, perPerson: true)) == "x1.1 food per person")
        #expect(EffectText.describe(Effect(kind: .add, target: "constructionWorkers", amount: 1)) == "+1 construction workers")
    }

    @Test("build progress is gathered over cost across resources")
    func progress() throws {
        let vm = try vmWithHall()
        let s = Scaffold(target: .newBuilding, cost: ResourceBundle(wood: 24, gold: 30), gathered: ResourceBundle(wood: 24), workers: 1)
        #expect(vm.buildProgress(s) == Decimal(24) / 54)
    }

    @Test("the upgrade starts from a chosen node and keeps the building open")
    func chooseUpgrade() throws {
        let vm = try vmWithHall()
        place(vm, "farm", GridPosition(column: -4, row: -4))
        var s = vm.state
        s.buildings[1].status = .open
        s.buildings[1].scaffold = nil
        vm.handle(.synced(report(vm, state: s)))
        let farm = vm.state.buildings[1]
        vm.startUpgrade(farm.id, node: "farm.1")
        #expect(vm.state.building(farm.id)?.status == .open)
        #expect(vm.sheetModel(for: vm.state.building(farm.id)!).upgradeInProgress)
    }
}

// MARK: - 5.9: badges and rings

@MainActor
@Suite("Badges and rings")
struct BadgeRingTests {
    @Test("badges come from data, several at once, in priority order; a locked building has none")
    func badges() throws {
        let vm = try vmWithHall()
        let hungry = PlacedBuilding(
            definitionID: "farm", anchor: GridPosition(column: -4, row: -4), status: .open,
            scaffold: Scaffold(target: .upgrade("farm.1"), cost: .zero, workers: 0), stationed: 1)
        var s = vm.state
        s.wallet = .zero
        s.buildings.append(hungry)
        vm.handle(.synced(report(vm, state: s)))
        let list: [BadgeInstance] = try #require(vm.badges[hungry.id])
        #expect(list.map { $0.id } == ["needsWorkers", "needsFood"])
        #expect(list.map { $0.opens } == ["workers", "people"])
        #expect(vm.badges[vm.state.buildings[0].id] == nil)
    }

    @Test("a badge tap opens the sheet at its part")
    func badgeTap() throws {
        let vm = try vmWithHall()
        place(vm, "farm", GridPosition(column: -4, row: -4))
        let farm = vm.state.buildings[1]
        vm.openSheet(farm.id, part: SheetPart(rawValue: "workers"))
        #expect(vm.router.current == .buildingSheet(id: farm.id, part: .workers))
    }

    @Test("every badge row's opens value is a sheet part")
    func partsMatch() {
        for badge in data.badges { #expect(SheetPart(rawValue: badge.opens) != nil) }
    }

    @Test("one ring per cost resource, one head per worker")
    func ringsAndHeads() throws {
        let vm = try vmWithHall()
        place(vm, "farm", GridPosition(column: -4, row: -4))
        let farm = vm.state.buildings[1]
        vm.addWorker(farm.id)
        let s = try #require(vm.state.building(farm.id)?.scaffold)
        let rings = ResourceType.allCases.filter { s.cost[$0] > 0 }
        #expect(rings == [.wood, .gold])
        #expect(s.workers == 1)
    }

    @Test("the ready ! shows after a sync fills an upgrade, and the first-ready hint is raised")
    func readyBang() throws {
        let vm = try vmWithHall()
        place(vm, "farm", GridPosition(column: -4, row: -4))
        let farm = vm.state.buildings[1]
        var s = vm.state
        s.buildings[1].status = .open
        s.buildings[1].scaffold = Scaffold(target: .upgrade("farm.1"), cost: ResourceBundle(wood: 1), ready: true)
        vm.turnTipsOff()                 // drop the hints the placement queued
        vm.setTips(true)
        vm.router.dismiss()
        vm.handle(.synced(report(vm, readyIDs: [farm.id], state: s)))
        #expect(vm.badges[farm.id]?.map(\.id).contains("ready") == true)
        #expect(vm.router.current == .dialog(data.hints.first { $0.id == "bang" }!))
    }

    @Test("a new building that fills opens on its own: no ! badge and no ! hint (R11)")
    func newBuildingNoBang() throws {
        let vm = try vmWithHall()
        place(vm, "farm", GridPosition(column: -4, row: -4))
        let farm = vm.state.buildings[1]
        var s = vm.state
        s.buildings[1].status = .open
        s.buildings[1].scaffold = nil
        vm.turnTipsOff()
        vm.setTips(true)
        vm.router.dismiss()
        vm.handle(.synced(report(vm, readyIDs: [farm.id], state: s)))
        #expect(vm.badges[farm.id]?.map(\.id).contains("ready") != true)
        #expect(vm.router.current != .dialog(data.hints.first { $0.id == "bang" }!))
    }
}

// MARK: - 5.10: dialog, drawer, hints, Settings

@MainActor
@Suite("Dialog, drawer and hints")
struct HintFlowTests {
    @Test("every hint target is an element id the views register")
    func targets() {
        let known: Set<String> = ["header.resources", "building.rings", "building.badge", "building.readyBadge", "header.food"]
        for hint in data.hints { #expect(known.contains(hint.target)) }
    }

    @Test("hints queue behind an open presentation and show one at a time")
    func queue() throws {
        let vm = try vmWithHall()
        vm.router.present(.settings)
        vm.raise("hallPlaced")
        #expect(vm.router.current == .settings)
        #expect(vm.hintQueue.count == 1)
        vm.router.dismiss()
        vm.raise("firstScaffold")
        #expect(vm.hintQueue.count == 2)
        #expect(vm.router.current == .dialog(data.hints.first { $0.id == "start" }!))
        vm.gotIt(data.hints.first { $0.id == "start" }!)
        #expect(vm.router.current == .dialog(data.hints.first { $0.id == "rings" }!))
    }

    @Test("Got it is saved and survives a reload")
    func saved() throws {
        let store = try PersistenceController(inMemory: true)
        let vm = try vmWithHall(store: store)
        vm.gotIt(data.hints.first { $0.id == "rings" }!)
        #expect(try store.seenHints() == ["rings"])
        vm.turnTipsOff()
        let fresh = makeVM(store: store)
        #expect(fresh.hintState == HintState(seen: ["rings"], tipsOn: false))
    }

    @Test("the notification drawer opens once, after the first scaffold, and does not come back")
    func drawerOnce() throws {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let vm = try vmWithHall(defaults: defaults)
        vm.beginPlacement("farm")
        vm.tapCell(GridPosition(column: -4, row: -4))
        vm.confirmPlacement()
        #expect(vm.router.current == .drawer(.notificationAsk))
        vm.notificationAskAnswered()
        let again = try vmWithHall(defaults: defaults)
        again.beginPlacement("farm")
        again.tapCell(GridPosition(column: -4, row: -4))
        again.confirmPlacement()
        #expect(again.router.current != .drawer(.notificationAsk))
    }
}

// MARK: - 5.11: first run

@MainActor
@Suite("First run")
struct FirstRunTests {
    final class Calls: @unchecked Sendable {
        var health = 0
        var hallPlaced = 0
    }

    private func firstRunVM(defaults: UserDefaults? = nil, data: GameData = data, calls: Calls = Calls()) -> (CityViewModel, Calls) {
        let vm = makeVM(data: data, defaults: defaults)
        vm.requestHealthAccess = { calls.health += 1 }
        vm.onHallPlaced = { calls.hallPlaced += 1 }
        return (vm, calls)
    }

    @Test("a new install shows the intro from the script, with no ghost Hall yet")
    func intro() {
        let (vm, _) = firstRunVM()
        guard case .intro(let text, let button) = vm.firstRunPhase else { Issue.record("expected intro"); return }
        #expect(text.contains("read"))                 // all Health data is read only
        #expect(button == "Allow Health access")
        #expect(vm.preview == nil)
        vm.ensureGhostHall()
        #expect(vm.preview == nil)
    }

    @Test("the button runs the Health ask once, then shows the ghost Hall; Confirm places it and starts a sync")
    func flow() async {
        let (vm, calls) = firstRunVM()
        await vm.continueFromIntro()
        #expect(calls.health == 1)
        #expect(vm.firstRunPhase == .ghostHall)
        #expect(vm.preview?.definitionID == "hall")
        vm.confirmPlacement()
        #expect(vm.firstRunPhase == .done)
        #expect(calls.hallPlaced == 1)
        #expect(vm.trackingStartedAt == t0)
        #expect(vm.state.buildings[0].status == .open)
        #expect(vm.state.wallet == ResourceBundle(wood: 30, gold: 100))
        // The button cannot run twice.
        await vm.continueFromIntro()
        #expect(calls.health == 1)
    }

    @Test("the intro shows once per install: a wiped save goes straight to the ghost Hall")
    func introOnce() async throws {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let (first, _) = firstRunVM(defaults: defaults)
        await first.continueFromIntro()
        let (again, _) = firstRunVM(defaults: defaults)       // new VM, no saved city, same install
        #expect(again.firstRunPhase == .ghostHall)
        again.ensureGhostHall()
        #expect(again.preview?.definitionID == "hall")
    }

    @Test("the notification ask waits for the first scaffold, then asks once")
    func notificationStep() async throws {
        let (vm, _) = firstRunVM()
        await vm.continueFromIntro()
        vm.confirmPlacement()
        #expect(vm.onboarding.waitingFor == "firstScaffold")
        #expect(vm.router.current != .drawer(.notificationAsk))
    }

    @Test("the scaffold Hall start works by changing the data script only")
    func scaffoldStart() async throws {
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(data)) as? [String: Any])
        var onboarding = json["onboarding"] as! [String: Any]
        var steps = onboarding["steps"] as! [[String: Any]]
        let i = steps.firstIndex { $0["kind"] as? String == "placeHall" }!
        steps[i]["hallStart"] = "scaffold"
        onboarding["steps"] = steps
        json["onboarding"] = onboarding
        let swapped = try GameData.decode(JSONSerialization.data(withJSONObject: json))
        let (vm, _) = firstRunVM(data: swapped)
        await vm.continueFromIntro()
        vm.confirmPlacement()
        let hall = try #require(vm.state.buildings.first)
        #expect(hall.status == .scaffold)
        #expect(hall.scaffold?.workers == 1)
        #expect(vm.state.wallet == ResourceBundle(wood: 30, gold: 100))   // placing is free
    }

    @Test("a returning player with a saved city skips the whole first run")
    func returning() async throws {
        let store = try PersistenceController(inMemory: true)
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let first = makeVM(store: store, defaults: defaults)
        first.requestHealthAccess = {}
        await first.continueFromIntro()
        first.confirmPlacement()
        let back = makeVM(store: store, defaults: defaults)
        #expect(back.firstRunPhase == .done)
        #expect(!back.needsFirstRun)
    }

    @Test("debug reset brings the first run back, intro included")
    func debugReset() async {
        let (vm, _) = firstRunVM()
        await vm.continueFromIntro()
        vm.confirmPlacement()
        vm.debugReset()
        guard case .intro = vm.firstRunPhase else { Issue.record("expected intro"); return }
    }
}

// MARK: - 5.12: sync wired to the screen

@MainActor
@Suite("Sync wired to the screen")
struct SyncWiringTests {
    @Test("a sync updates wallet, sync time and the collected modal, and returns notification kinds")
    func wiring() throws {
        let vm = try vmWithHall()
        var s = vm.state
        s.wallet = ResourceBundle(food: 0, wood: 5)
        let farmID = UUID()
        s.buildings.append(PlacedBuilding(
            id: farmID, definitionID: "farm", anchor: GridPosition(column: -4, row: -4), status: .ready,
            scaffold: Scaffold(target: .newBuilding, cost: ResourceBundle(wood: 24))))
        var r = report(vm, payout: ResourceBundle(wood: 5), readyIDs: [farmID], state: s)
        r = SyncReport(state: r.state, paid: r.paid, food: r.food, foodReport: r.foodReport, result: r.result,
                       readyIDs: r.readyIDs, log: r.log, at: r.at, collected: r.collected)
        let kinds: [NotificationKind] = vm.handle(.synced(r))
        #expect(kinds == [.buildReady])
        #expect(vm.lastSyncAt == t0)
        #expect(vm.state.wallet[.wood] == 5)
        #expect(vm.badges[farmID]?.map(\.id) == ["ready"])
        #expect(vm.header.foodIsRed)
    }

    @Test("blocked covers the screen and a failed or empty sync changes nothing")
    func blockedAndFailed() throws {
        let vm = try vmWithHall()
        let before = vm.state
        vm.handle(.failed("boom"))
        vm.handle(.noCity)
        #expect(vm.state == before && vm.router.current == nil)
        vm.handle(.blocked)
        #expect(vm.router.current == .blocked)
    }

    @Test("a hungry sync raises the food hint")
    func foodHint() throws {
        let vm = try vmWithHall()
        var s = vm.state
        s.wallet = .zero
        vm.handle(.synced(report(vm, state: s)))
        #expect(vm.router.current == .dialog(data.hints.first { $0.id == "food" }!))
    }
}

// MARK: - Feedback 1

@Suite("Feedback 1 UI models")
@MainActor
struct Feedback1Tests {
    @Test("a resource popover names the resource and the ring that feeds it")
    func popoverNames() throws {
        let vm = try vmWithHall()
        var paid = PaidProgress()
        paid.paid[PaidKey(source: .exercise, day: today)] = Decimal(string: "0.5")!
        vm.handle(.synced(report(vm, payout: ResourceBundle(wood: 12), paid: paid)))
        let m = vm.resourcePopover(.wood)
        #expect(m.name == "Wood")
        #expect(m.ring == "Exercise ring")
        #expect(m.ringPercent == 50)
        #expect(m.maxPercent == 150)
        #expect(m.text.contains("Wood"))
        #expect(m.text.contains("exercise ring"))
        #expect(vm.resourcePopover(.wood).icon == "res_wood")
    }

    @Test("at the daily max the popover still names the resource")
    func maxNamed() throws {
        let vm = try vmWithHall()
        var paid = PaidProgress()
        paid.paid[PaidKey(source: .move, day: today)] = Decimal(string: "1.5")!
        vm.handle(.synced(report(vm, paid: paid, capReached: [.food])))
        #expect(vm.resourcePopover(.food).text.contains("Daily max reached"))
    }

    @Test("the daily summary lists every resource with its ring, progress and max")
    func dailySummary() throws {
        let vm = try vmWithHall()
        var paid = PaidProgress()
        paid.paid[PaidKey(source: .move, day: today)] = Decimal(string: "0.5")!
        vm.handle(.synced(report(vm, payout: ResourceBundle(food: 60), paid: paid)))
        let rows = vm.dailySummary.rows
        #expect(rows.map(\.resourceName) == ["Food", "Wood", "Stone", "Gold"])
        #expect(rows[0].ring == "Move ring")
        #expect(rows[0].ringPercent == 50)
        #expect(rows[0].collectedToday == 60)
        #expect(rows[0].maxPercent == 150)
        vm.openDailySummary()
        #expect(vm.router.current == .dailySummary)
    }

    @Test("an upgrade shows its display name, effects, unlocked buildings and a bigger area")
    func upgradeText() throws {
        let vm = try vmWithHall()
        let hall = try #require(vm.state.buildings.first)
        let choice = try #require(vm.upgradeChoices(for: hall.id).first)
        #expect(choice.title == "Village Hall Lv 2")
        #expect(choice.unlocks.contains("Unlocks: Lumber mill, Quarry, Carpenter's Workshop, Road"))  // from unlockLevel in data
        #expect(choice.unlocks.contains("Build area: 12 x 12 (now 10 x 10)"))
        let lv3 = try #require(vm.upgradeChoices(for: hall.id).first { $0.node.id == "hall.3" })
        #expect(lv3.unlocks.contains("Unlocks: Mission board, Dock"))
        #expect(lv3.needs == ["Lumber mill", "Quarry"])
    }

    @Test("stale data shows the note from the data file")
    func stale() throws {
        let vm = try vmWithHall()
        #expect(vm.syncNote == data.hud.staleNote)                      // never synced
        vm.handle(.synced(report(vm, at: t0, newestSampleAt: t0)))
        #expect(vm.syncNote == nil)
        #expect(SyncAge.isStale(last: t0, now: t0.addingTimeInterval(Double(data.hud.staleSyncMinutes) * 60 + 1),
                                staleMinutes: data.hud.staleSyncMinutes))
        #expect(!SyncAge.isStale(last: t0, now: t0.addingTimeInterval(60), staleMinutes: data.hud.staleSyncMinutes))
    }
}
