import Foundation
import Observation
import SlimCityCore
import SlimCityPersistence

/// One entry in the build carousel (R21): name, current cost, lock with level.
public struct BuildMenuEntry: Equatable, Sendable, Identifiable {
    public let definition: BuildingDefinition
    /// The price of the next copy (`baseCost x growth^copies`).
    public let cost: ResourceBundle
    /// The Hall level that unlocks it, when it is still locked.
    public let lockedUntilLevel: Int?
    public let affordable: Bool
    public var id: String { definition.id }
}

/// The footprint being placed. Valid when `error` is nil.
public struct PlacementPreview: Equatable, Sendable {
    public var definitionID: String
    public var anchor: GridPosition
    public var rotation: Int
    public var error: PlacementError?
    public var isValid: Bool { error == nil }
}

/// The header numbers (R18.1, R18.4).
public struct HeaderModel: Equatable, Sendable {
    public let wallet: [ResourceType: Int]
    public let peopleUsed: Int
    public let peopleTotal: Int
    /// Food at or below 0 shows red.
    public let foodIsRed: Bool
    public let lastSyncAt: Date?
}

/// The bridge between the UI and the Core engines for the city screen (D9).
///
/// NO GAME RULES LIVE HERE. Placement, upgrades, workers, edits and deletes all
/// go through `ConstructionEngine` and `Placement`. This type holds the
/// screen's state (selection, preview, edit mode, sheets, the collected payload,
/// the hint queue), forwards intents, and saves what the engines return. Every
/// structural change is appended to the state log with the current time, which
/// is what keeps pricing by start time correct.
@MainActor
@Observable
public final class CityViewModel {
    // MARK: City state
    public private(set) var state: CityState
    public private(set) var log: StateLog
    public private(set) var paid: PaidProgress
    public private(set) var food: FoodState?
    public private(set) var lastSyncAt: Date?
    public private(set) var trackingStartedAt: Date?

    // MARK: Screen state
    /// The building whose sheet is open.
    public private(set) var selectedBuildingID: UUID?
    /// The footprint being placed, if placement is under way.
    public private(set) var preview: PlacementPreview?
    /// The one building in edit mode. Every other building is locked (R10.2).
    public private(set) var editingID: UUID?
    /// The Delete button was pressed once; it needs a second confirm (R10.4).
    public private(set) var deleteArmed = false
    /// The latest sync payload shown in the collected modal.
    public private(set) var collected: CollectedPayload?
    /// Why the last intent was refused, for the UI to show and clear.
    public private(set) var lastError: PlacementError?
    public private(set) var blocked = false
    public private(set) var hintState: HintState
    /// Hints waiting for the dialog box.
    public private(set) var hintQueue: [HintRule] = []
    public private(set) var onboarding: OnboardingState

    public let data: GameData
    public let router: Router
    /// Set by the app: asks the system for notification permission (R16.8).
    public var requestNotifications: (@MainActor () async -> Bool)?
    private let store: PersistenceController?
    private let clock: Clock
    private let defaults: UserDefaults
    private static let notificationAskedKey = "slimcity.notificationAsked"

    /// - Parameter store: nil keeps everything in memory (previews, tests).
    public init(
        data: GameData, store: PersistenceController? = nil, router: Router,
        clock: Clock = SystemClock(), defaults: UserDefaults = .standard
    ) {
        self.data = data
        self.store = store
        self.router = router
        self.clock = clock
        self.defaults = defaults
        self.state = CityState()
        self.log = StateLog()
        self.paid = PaidProgress()
        self.hintState = HintState()
        self.onboarding = OnboardingState(script: data.onboarding)
        reload()
    }

    /// Reads everything saved. No saved city means first run.
    public func reload() {
        guard let store else { return }
        if let city = try? store.loadCity() {
            state = city.state
            lastSyncAt = city.lastSyncAt
            trackingStartedAt = city.trackingStartedAt
            food = city.food
        }
        paid = (try? store.loadPaid()) ?? PaidProgress()
        log = (try? StateLog(store: store)) ?? StateLog()
        hintState = (try? store.hintState()) ?? HintState()
        if !needsFirstRun { fastForwardOnboarding() }
    }

    /// The first-run steps up to the notification ask are done once a city exists.
    private func fastForwardOnboarding() {
        while let step = onboarding.current, step.kind != "notificationAsk" { onboarding.advance() }
    }

    /// True until the first Hall is placed (R16.3).
    public var needsFirstRun: Bool { state.buildings.isEmpty && trackingStartedAt == nil }

    // MARK: Derived UI data

    public var header: HeaderModel {
        let people = People.summary(state, data: data)
        return HeaderModel(
            wallet: Dictionary(uniqueKeysWithValues: ResourceType.allCases.map { ($0, state.wallet.display($0)) }),
            peopleUsed: people.stationed + people.working,
            peopleTotal: people.total,
            foodIsRed: state.wallet[.food] <= 0,
            lastSyncAt: lastSyncAt)
    }

    public var badges: [UUID: [BadgeInstance]] {
        BadgeEvaluator.all(in: state, hungry: state.wallet[.food] <= 0, data: data)
    }

    public var menu: [BuildMenuEntry] {
        data.buildings.map { def in
            let cost = Pricing.cost(of: def, in: state, data: data)
            let locked = def.id != GameData.hallID && def.unlockLevel > state.hallLevel
            return BuildMenuEntry(
                definition: def, cost: cost, lockedUntilLevel: locked ? def.unlockLevel : nil,
                affordable: state.wallet.canAfford(cost))
        }
        // The Hall is placed once, in the first run, never from the carousel.
        .filter { $0.definition.id != GameData.hallID }
    }

    public var selectedBuilding: PlacedBuilding? { selectedBuildingID.flatMap { state.building($0) } }

    public func definition(of building: PlacedBuilding) -> BuildingDefinition? {
        data.catalog.definition(for: building.definitionID)
    }

    public func cells(of building: PlacedBuilding) -> [GridPosition] {
        guard let def = definition(of: building) else { return [] }
        return Grid.cells(def.footprint, anchor: building.anchor, rotation: building.rotation)
    }

    public var bounds: GridBounds { Grid.bounds(data.grid, hallLevel: state.hallLevel) }

    public func isLockedByEdit(_ id: UUID) -> Bool { editingID != nil && editingID != id }

    // MARK: Build and placement (R9, R21)

    /// Starts placement of a building from the carousel.
    public func beginPlacement(_ definitionID: String) {
        guard editingID == nil, let def = data.catalog.definition(for: definitionID) else { return }
        if def.id != GameData.hallID, def.unlockLevel > state.hallLevel {
            lastError = .locked(level: def.unlockLevel)
            return
        }
        lastError = nil
        router.dismiss()
        selectedBuildingID = nil
        let size = Grid.size(def.footprint, rotation: 0)
        movePreview(definitionID: def.id, anchor: GridPosition(column: -size.w / 2, row: -size.h / 2), rotation: 0)
    }

    private func movePreview(definitionID: String, anchor: GridPosition, rotation: Int) {
        guard let def = data.catalog.definition(for: definitionID) else { return }
        var probe = state
        if state.buildings.isEmpty { probe.wallet = Pricing.cost(of: def, in: state, data: data) }  // the first Hall is free
        var error: PlacementError?
        do { try Placement.check(def, anchor: anchor, rotation: rotation, in: probe, data: data) } catch let e { error = e }
        preview = PlacementPreview(definitionID: definitionID, anchor: anchor, rotation: rotation, error: error)
    }

    /// A tap on a cell. It moves the preview or the edited footprint, or opens
    /// the building under it. The preview is never dragged (R9.5).
    public func tapCell(_ cell: GridPosition) {
        if let p = preview {
            movePreview(definitionID: p.definitionID, anchor: cell, rotation: p.rotation)
        } else if let id = editingID {
            editMove(to: cell, id: id)
        } else if let b = state.buildings.first(where: { cells(of: $0).contains(cell) }) {
            openSheet(b.id)
        }
    }

    public func rotatePreview() {
        guard let p = preview else { return }
        movePreview(definitionID: p.definitionID, anchor: p.anchor, rotation: (p.rotation + 1) % 4)
    }

    public func cancelPlacement() { preview = nil }

    /// Confirms a valid preview. On an empty city it places the first Hall from
    /// the onboarding script.
    public func confirmPlacement() {
        guard let p = preview, p.isValid else { return }
        do {
            if state.buildings.isEmpty, p.definitionID == GameData.hallID {
                let result = try Onboarding.confirmHall(at: p.anchor, script: data.onboarding, data: data)
                trackingStartedAt = clock.now
                commit(result)
                fastForwardOnboarding()
                raise("hallPlaced")
            } else {
                let result = try ConstructionEngine.place(
                    p.definitionID, anchor: p.anchor, rotation: p.rotation, in: state, data: data)
                commit(result)
                afterPlacement()
            }
            preview = nil
            lastError = nil
        } catch {
            lastError = error
        }
    }

    // MARK: Building sheet intents (R15, R22)

    public func openSheet(_ id: UUID, part: SheetPart? = nil) {
        guard !isLockedByEdit(id), state.building(id) != nil else { return }
        selectedBuildingID = id
        router.present(.buildingSheet(id: id, part: part))
    }

    public func closeSheet() {
        selectedBuildingID = nil
        router.dismiss()
    }

    public func addWorker(_ id: UUID) { run { try ConstructionEngine.addWorker(id, in: self.state, data: self.data) } }
    public func removeWorker(_ id: UUID) { run { try ConstructionEngine.removeWorker(id, in: self.state) } }
    public func addStationed(_ id: UUID) { run { try ConstructionEngine.addStationed(id, in: self.state, data: self.data) } }
    public func removeStationed(_ id: UUID) { run { try ConstructionEngine.removeStationed(id, in: self.state) } }
    public func startUpgrade(_ id: UUID) {
        run { try ConstructionEngine.startUpgrade(id, in: self.state, data: self.data) }
        afterPlacement()
    }
    /// Cancels a scaffold. The UI warns first (R12.9).
    public func cancelConstruction(_ id: UUID) { run { try ConstructionEngine.cancel(id, in: self.state) } }
    /// The "!" tap: cut the ribbon.
    public func openBuilding(_ id: UUID) { run { try ConstructionEngine.open(id, in: self.state) } }

    // MARK: Edit mode (R10)

    public func beginEdit(_ id: UUID) {
        guard editingID == nil, state.building(id) != nil else { return }
        editingID = id
        deleteArmed = false
        preview = nil
        selectedBuildingID = nil
        router.dismiss()
    }

    public func editRotate() {
        guard let id = editingID else { return }
        run { try ConstructionEngine.rotate(id, in: self.state, data: self.data) }
    }

    public func endEdit() {
        editingID = nil
        deleteArmed = false
    }

    private func editMove(to cell: GridPosition, id: UUID) {
        run { try ConstructionEngine.move(id, to: cell, in: self.state, data: self.data) }
    }

    /// First press of Delete. The second press, `confirmDelete`, does it (R10.4).
    public func requestDelete() { if editingID != nil { deleteArmed = true } }
    public func cancelDeleteRequest() { deleteArmed = false }

    public func confirmDelete() {
        guard deleteArmed, let id = editingID, let b = state.building(id) else { return }
        let featureId = definition(of: b)?.featureId
        let before = state
        run { try ConstructionEngine.delete(id, in: before, data: self.data) }
        if lastError == nil {
            if let featureId { try? store?.deleteFeature(featureId) }   // R10.8
            endEdit()
        }
        deleteArmed = false
    }

    // MARK: Sync results

    /// Takes the outcome of a live sync. Returns the notification kinds the app
    /// may send (it applies the per-day limit and the app-active rule).
    @discardableResult
    public func handle(_ outcome: SyncOutcome) -> [NotificationKind] {
        switch outcome {
        case .noCity, .failed:
            return []
        case .blocked:
            blocked = true
            router.present(.blocked)
            return []
        case .synced(let report):
            if blocked {
                blocked = false
                router.dismissBlocked()
            }
            state = report.state
            paid = report.paid
            food = report.food
            lastSyncAt = report.at
            log = report.log
            if !report.collected.isEmpty {
                collected = report.collected
                if !router.isBlocked { router.present(.collected(report.collected)) }
            }
            if !report.result.readyIDs.isEmpty { raise("firstReady") }
            if state.wallet[.food] <= 0 { raise("foodZero") }
            return NotificationPlanner.kinds(for: report)
        }
    }

    public func dismissCollected() {
        collected = nil
        router.dismiss()
    }

    // MARK: Hints and the notification ask (R23, R16.8)

    /// Raises a hint event. The hint shows once, only while tips are on, and
    /// only when nothing else is open.
    public func raise(_ event: String) {
        guard let hint = HintEngine.next(event: event, state: hintState, data: data),
              !hintQueue.contains(hint) else { return }
        hintQueue.append(hint)
        showNextHint()
    }

    private func showNextHint() {
        guard router.current == nil, let hint = hintQueue.first else { return }
        router.present(.dialog(hint))
    }

    /// "Got it": the hint is closed for good.
    public func gotIt(_ hint: HintRule) {
        hintState.gotIt(hint.id)
        try? store?.markHintSeen(hint.id)
        hintQueue.removeAll { $0.id == hint.id }
        router.dismiss()
        showNextHint()
    }

    /// "Don't show tips".
    public func turnTipsOff() {
        hintState.turnTipsOff()
        try? store?.setShowTips(false)
        hintQueue = []
        router.dismiss()
    }

    /// Settings: the "Show tips" switch.
    public func setTips(_ on: Bool) {
        hintState.setTips(on)
        try? store?.setShowTips(on)
    }

    /// Settings: "Show all tips again".
    public func showAllTipsAgain() {
        hintState.showAllAgain()
        try? store?.clearSeenHints()
    }

    /// Called after the notification drawer is answered. Asked once, never again.
    public func notificationAskAnswered() {
        defaults.set(true, forKey: Self.notificationAskedKey)
        onboarding.advance()
        router.dismiss()
    }

    private var notificationAsked: Bool { defaults.bool(forKey: Self.notificationAskedKey) }

    /// After a scaffold is placed: first-scaffold hint, no-workers hint, and the
    /// one-time notification ask in the drawer.
    private func afterPlacement() {
        let scaffolds = state.buildings.filter { $0.scaffold != nil }
        guard !scaffolds.isEmpty else { return }
        onboarding.handle(event: "firstScaffold")
        if !notificationAsked, onboarding.current?.kind == "notificationAsk", router.current == nil {
            router.present(.drawer(.notificationAsk))
        } else {
            raise("firstScaffold")
        }
        if scaffolds.contains(where: { $0.scaffold?.workers == 0 && $0.scaffold?.ready == false }) {
            raise("scaffoldNoWorkers")
        }
    }

    // MARK: Plumbing

    /// Runs an engine call, commits its result, and records why it failed.
    private func run(_ action: () throws -> ConstructionResult) {
        do {
            commit(try action())
            lastError = nil
        } catch {
            lastError = error as? PlacementError ?? .wrongStatus
        }
    }

    private func commit(_ result: ConstructionResult) {
        state = result.state
        let now = clock.now
        for change in result.changes {
            let timed = TimedChange(time: now, change: change)
            log.append(timed)
            try? store?.appendLog(timed)
        }
        persistCity()
    }

    private func persistCity() {
        try? store?.saveCity(CitySnapshot(
            schemaVersion: data.schemaVersion, state: state, trackingStartedAt: trackingStartedAt,
            lastSyncAt: lastSyncAt, food: food))
    }

    public func clearError() { lastError = nil }

    // MARK: Debug intents (DEBUG builds only, R29)
    //
    // They go through the same state and store as real play. None of them edits
    // paid progress or the log's pricing history.
    #if DEBUG

    /// Adds resources straight to the wallet. A non-positive amount is a no-op.
    public func debugAdd(_ type: ResourceType, amount: Decimal) {
        guard amount > 0 else { return }
        state.wallet = state.wallet + ResourceBundle([type: amount])
        persistCity()
    }

    /// Wipes everything: a fresh game, a cleared log and seen hints.
    public func debugReset() {
        try? store?.deleteAll()
        state = CityState()
        log = StateLog()
        paid = PaidProgress()
        food = nil
        lastSyncAt = nil
        trackingStartedAt = nil
        preview = nil
        editingID = nil
        selectedBuildingID = nil
        collected = nil
        hintState = HintState()
        hintQueue = []
        onboarding = OnboardingState(script: data.onboarding)
        defaults.removeObject(forKey: Self.notificationAskedKey)
        router.dismiss()
    }

    /// Clears the seen-hints list only.
    public func debugResetHints() {
        showAllTipsAgain()
    }

    #endif
}
