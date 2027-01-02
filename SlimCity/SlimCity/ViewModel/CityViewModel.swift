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
    public var id: String { definition.id }
}

/// The footprint being placed. Valid when `error` is nil.
public struct PlacementPreview: Equatable, Sendable {
    public var definitionID: String
    public var anchor: GridPosition
    public var rotation: Int
    public var error: PlacementError?
    /// Footprint cells on terrain the building may not stand on (R8.6). The view tints them.
    public var illegalTerrainCells: [GridPosition] = []
    /// For a producer: how many footprint cells are on its bonus terrain here (R8.6). Nil without one.
    public var matchingTiles: Int?
    public var isValid: Bool { error == nil }
}

/// The header numbers (R18.1, R18.4).
public struct HeaderModel: Equatable, Sendable {
    public let wallet: [ResourceType: Int]
    public let peopleUsed: Int
    public let peopleTotal: Int
    /// Food at or below 0 shows red.
    public let foodIsRed: Bool
    /// Resources at today's daily max: the header number changes color (R18.3).
    public let capReached: Set<ResourceType>
    public let lastSyncAt: Date?
    /// The floating "+N" of the minimal payout form (R19.3). Empty by default.
    public let floatingGains: ResourceBundle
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
    public private(set) var state: CityState {
        // A projection belongs to the state it was made from.
        didSet { projectedDisplay = nil }
    }
    /// The city as a sync with no new events would show it right now. Memory only, display only:
    /// never saved, never read by any rule, and cleared whenever `state` changes.
    private var projectedDisplay: CityState?
    /// What the screens draw for scaffold bars, rings and stockpile numbers. Rules, badges and
    /// the food warning keep reading `state`.
    public var displayState: CityState { projectedDisplay ?? state }
    public private(set) var log: StateLog
    public private(set) var paid: PaidProgress
    public private(set) var food: FoodState?
    public private(set) var lastSyncAt: Date?
    /// Newest Health sample seen by the latest read, nil until a read this launch (or none came back).
    public private(set) var newestSampleAt: Date?
    /// True once a read finished this launch, so `newestSampleAt` can be trusted.
    public private(set) var hasReadHealth = false
    /// True while the refresh icon's forced read is running.
    public private(set) var isRefreshing = false
    public private(set) var trackingStartedAt: Date?
    /// Where the last construction replay stopped (R7).
    public private(set) var lastPullAt: Date?
    public private(set) var lastOpenedDay: DayKey?
    /// Today's ring fractions as of the last sync (R11).
    public private(set) var todayRings: TodayRings?
    /// The "While you were away" content from the latest roll-over sync, until it is dismissed (R10).
    public private(set) var overnight: OvernightReport?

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
    /// Footer Edit was pressed: the next building tapped is the one to edit (R10.1).
    public private(set) var editPicking = false
    /// The floating "+N" gains, only with the minimal payout form (R19.3).
    public private(set) var floatingGains: ResourceBundle = .zero
    private var floatingSince: Date?
    private var collectedToday = CollectedToday()
    /// The debug stress scene is shown but never saved or logged (R25.9).
    private var ephemeral = false

    public let data: GameData
    public let router: Router
    /// Set by the app: asks the system for notification permission (R16.8).
    public var requestNotifications: (@MainActor () async -> Bool)?
    /// Set by the app: shows the system Health ask (R16.2). Skips itself when
    /// the system already has an answer.
    public var requestHealthAccess: (@MainActor () async -> Void)?
    /// Set by the app: runs a sync right after the first Hall is placed, which
    /// pays today's progress so far (R16.5).
    /// Set by the app: runs a full Health read now, waiting for one already running (the refresh icon).
    public var forceSync: (@MainActor () async -> Void)?
    public var onHallPlaced: (@MainActor () -> Void)?
    /// Set by the app: the screens' models for the three town buildings (town R1.1). Nil in tests
    /// and previews that never open those screens.
    public var marketplaceModel: MarketplaceModel?
    public var missionBoardModel: MissionBoardModel?
    public var dockModel: DockModel?
    private let store: PersistenceController?
    private let clock: Clock
    private let defaults: UserDefaults
    private let calendar: Calendar
    private static let notificationAskedKey = "slimcity.notificationAsked"
    private static let introSeenKey = "slimcity.introSeen"
    private static let collectedTodayKey = "slimcity.collectedToday"
    /// The debug "Instant build" switch lives here, not in the city (R9).
    private static let instantBuildKey = "slimcity.instantBuild"
    /// Syncs landing within this many seconds merge into one floating "+N".
    private static let floatingMergeSeconds: TimeInterval = 30

    /// - Parameter store: nil keeps everything in memory (previews, tests).
    public init(
        data: GameData, store: PersistenceController? = nil, router: Router,
        clock: Clock = SystemClock(), defaults: UserDefaults = .standard, calendar: Calendar = .current
    ) {
        self.data = data
        self.store = store
        self.router = router
        self.clock = clock
        self.defaults = defaults
        self.calendar = calendar
        self.state = CityState()
        self.log = StateLog()
        self.paid = PaidProgress()
        self.hintState = HintState()
        self.onboarding = OnboardingState(script: data.onboarding)
        self.collectedToday = defaults.data(forKey: Self.collectedTodayKey)
            .flatMap { try? JSONDecoder().decode(CollectedToday.self, from: $0) } ?? CollectedToday()
        reload()
        // The intro shows once per install, even for a wiped save (R16.1, R16.7).
        if needsFirstRun, defaults.bool(forKey: Self.introSeenKey) { skipToPlaceHall() }
    }

    private func skipToPlaceHall() {
        while let step = onboarding.current, step.kind != "placeHall" { onboarding.advance() }
    }

    /// Reads everything saved. No saved city means first run.
    public func reload() {
        guard let store else { return }
        if let city = try? store.loadCity() {
            state = city.state
            lastSyncAt = city.lastSyncAt
            trackingStartedAt = city.trackingStartedAt
            food = city.food
            lastPullAt = city.lastPullAt
            lastOpenedDay = city.lastOpenedDay
            todayRings = city.todayRings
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
            wallet: Dictionary(uniqueKeysWithValues: ResourceType.allCases.map { ($0, displayState.wallet.display($0)) }),
            peopleUsed: people.stationed + people.working,
            peopleTotal: people.total,
            foodIsRed: state.wallet[.food] <= 0,
            capReached: Set(ResourceType.allCases.filter { resourceMaxReached($0) }),
            lastSyncAt: lastSyncAt,
            floatingGains: floatingGains)
    }

    private var todayKey: DayKey { DayKey(date: clock.now, calendar: calendar) }

    /// `.timed` always in release builds. Debug builds can switch to `.instant` (R9).
    public var constructionMode: ConstructionMode {
        #if DEBUG
        return defaults.bool(forKey: Self.instantBuildKey) ? .instant : .timed
        #else
        return .timed
        #endif
    }

    #if DEBUG
    public func setInstantBuild(_ on: Bool) { defaults.set(on, forKey: Self.instantBuildKey) }
    #endif

    /// The header ring for a resource, nil for gold (R11).
    public func resourceRing(_ type: ResourceType) -> ResourceRingModel? {
        ResourceRingModel.make(type, rings: todayRings, today: todayKey, now: clock.now, data: data)
    }

    /// The status line for a scaffold: needs a worker, waiting on, or an hour count (R12).
    public func scaffoldStatus(_ scaffold: Scaffold) -> ScaffoldStatusModel {
        ScaffoldStatusModel.make(scaffold, stock: displayState.wallet, data: data)
    }

    /// The latest causes on a scaffold, from the log: earned from workouts, pulled from stock (R12).
    public func recentCauses(for id: UUID) -> [String] {
        CauseText.lines(log.entries, for: id, data: data)
    }

    public func dismissOvernight() { overnight = nil }

    /// The "While you were away" text for the daily summary sheet, or nil.
    public var overnightView: OvernightView? {
        overnight.map { OvernightView.make($0, data: data, calendar: calendar) }
    }

    /// True when no more scaffolds may open, so the build menu says why (R1).
    /// Never in instant mode, which has no cap.
    public var scaffoldCapReached: Bool {
        constructionMode == .timed && Placement.openScaffolds(in: state) >= data.construction.maxOpenScaffolds
    }

    private func resourceProgress(_ type: ResourceType) -> Decimal {
        guard let rule = data.rule(for: type) else { return 0 }
        return paid.paidAmount(rule.source, todayKey)
    }

    private func resourceMaxReached(_ type: ResourceType) -> Bool {
        guard let cap = data.dailyCap(for: type) else { return false }
        return resourceProgress(type) >= cap
    }

    /// The popover under a resource number (R18.2).
    public func resourcePopover(_ type: ResourceType) -> ResourcePopoverModel {
        let cap = data.dailyCap(for: type)
        let progress = cap.map { min(resourceProgress(type), $0) } ?? resourceProgress(type)
        let remaining = cap.map { $0 > 0 ? ($0 - progress) / $0 * 100 : 0 } ?? 0
        let rule = data.rule(for: type)
        // Ring progress as the ring itself shows it. An overflow resource (gold) pays less past 100%,
        // so its paid progress is turned back into the raw ring fraction.
        var ringFraction = progress
        if let rate = rule?.overflowRate, rate > 0, progress > 1 { ringFraction = 1 + (progress - 1) / rate }
        return ResourcePopoverModel(
            resource: type,
            name: rule?.displayName ?? type.rawValue.capitalized,
            icon: rule?.icon ?? "",
            ring: rule.map { RingText.label($0.source) } ?? "",
            ringPercent: (ringFraction * 100).truncatedInt,
            maxPercent: ((cap ?? 0) * 100).truncatedInt,
            collectedToday: collectedToday.amounts(on: todayKey).display(type),
            breakdown: EarningEngine.breakdown(type, in: state, data: data),
            percentRemaining: remaining.truncatedInt,
            maxReached: cap.map { progress >= $0 } ?? false)
    }

    /// The daily summary: each resource with the ring that feeds it (feedback 1).
    public var dailySummary: DailySummaryModel {
        DailySummaryModel(rows: ResourceType.allCases.map { type in
            let p = resourcePopover(type)
            return DailySummaryRow(
                resource: type, resourceName: p.name, icon: p.icon, ring: p.ring, ringPercent: p.ringPercent,
                maxPercent: p.maxPercent, collectedToday: p.collectedToday, maxReached: p.maxReached)
        })
    }

    public func openDailySummary() { router.present(.dailySummary) }

    /// The note shown when Health data looks old, or nil. Threshold and text are data.
    public var syncNote: String? {
        let stale = hasReadHealth
            ? SyncAge.isDataStale(newestSample: newestSampleAt, now: clock.now, staleMinutes: data.hud.staleSyncMinutes)
            : SyncAge.isStale(last: lastSyncAt, now: clock.now, staleMinutes: data.hud.staleSyncMinutes)
        return stale ? data.hud.staleNote : nil
    }

    /// The refresh icon: read Health again now and show "syncing" meanwhile. This is a re-read of
    /// what the phone's Health already holds. It cannot make the watch send newer data.
    public func refreshNow() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        await forceSync?()
    }

    /// The popover under the people count (R18.5).
    public var peoplePopover: PeoplePopoverModel { PeoplePopover.make(state: state, data: data) }

    /// The sync-icon text and fade (R18.6).
    public func syncAgeText(now: Date) -> String { SyncAge.text(last: lastSyncAt, now: now) }
    public func syncAgeOpacity(now: Date) -> Double {
        SyncAge.opacity(last: lastSyncAt, now: now, fadeMinutes: data.hud.syncFadeMinutes)
    }

    /// The color name for a resource at its daily max, from data (R18.3).
    public var capColorName: String { data.hud.capColor }

    public var badges: [UUID: [BadgeInstance]] {
        BadgeEvaluator.all(in: state, hungry: state.wallet[.food] <= 0, data: data)
    }

    public var menu: [BuildMenuEntry] {
        data.buildings.map { def in
            let cost = Pricing.cost(of: def, in: state, data: data)
            let locked = def.id != GameData.hallID && def.unlockLevel > state.hallLevel
            return BuildMenuEntry(
                definition: def, cost: cost, lockedUntilLevel: locked ? def.unlockLevel : nil)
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
        do { try Placement.check(def, anchor: anchor, rotation: rotation, in: probe, data: data, mode: constructionMode) } catch let e { error = e }
        let cells = Grid.cells(def.footprint, anchor: anchor, rotation: rotation)
        let map = data.terrainMap
        let illegal = cells.filter { cell in map.terrain(at: cell).map { !def.allowedTerrain.contains($0) } ?? false }
        let matching = def.terrainBonus.map { bonus in cells.filter { map.terrain(at: $0) == bonus.terrain }.count }
        preview = PlacementPreview(
            definitionID: definitionID, anchor: anchor, rotation: rotation, error: error,
            illegalTerrainCells: illegal, matchingTiles: matching)
    }

    /// A tap on a cell. It moves the preview or the edited footprint, or opens
    /// the building under it. The preview is never dragged (R9.5).
    public func tapCell(_ cell: GridPosition) {
        if let p = preview {
            movePreview(definitionID: p.definitionID, anchor: cell, rotation: p.rotation)
        } else if let id = editingID {
            editMove(to: cell, id: id)
        } else if let b = state.buildings.first(where: { cells(of: $0).contains(cell) }) {
            if editPicking { beginEdit(b.id) } else { openSheet(b.id) }
        } else if editPicking {
            editPicking = false     // a tap on empty ground leaves the pick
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
                onHallPlaced?()
            } else {
                settle()
                let result = try ConstructionEngine.place(
                    p.definitionID, anchor: p.anchor, rotation: p.rotation, in: state, data: data, mode: constructionMode)
                commit(result)
                afterPlacement()
            }
            // A building that builds at once (the road) keeps placement on, so a line can be laid (R4.5).
            // The preview stays where it is, now blocked by the road just placed, until the next tap.
            if data.catalog.definition(for: p.definitionID)?.instantBuild == true, !state.buildings.isEmpty {
                movePreview(definitionID: p.definitionID, anchor: p.anchor, rotation: p.rotation)
            } else {
                preview = nil
            }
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
    public func startUpgrade(_ id: UUID, node: String? = nil) {
        run { try ConstructionEngine.startUpgrade(id, node: node, in: self.state, data: self.data, mode: self.constructionMode) }
        afterPlacement()
    }
    /// Cancels a scaffold. The UI warns first (R12.9).
    public func cancelConstruction(_ id: UUID) { run { try ConstructionEngine.cancel(id, in: self.state) } }
    /// The "!" tap: cut the ribbon.
    public func openBuilding(_ id: UUID) { run { try ConstructionEngine.open(id, in: self.state) } }

    // MARK: Building sheet models (R22)

    /// Which body the sheet shows, and the upgrade parts (R22.1, R22.5).
    public func sheetModel(for b: PlacedBuilding) -> SheetModel {
        let upgrade: Bool = { if case .upgrade = b.scaffold?.target { return true } else { return false } }()
        let kind: SheetBodyKind
        switch b.status {
        case .scaffold: kind = .scaffold
        case .ready: kind = .ready
        case .open:
            let feature = definition(of: b)?.featureId
            kind = (feature != nil && !FeatureRegistry.isRegistered(feature!)) ? .stub : .open
        }
        let def = definition(of: b)
        let layout = CityLayout.make(state, data: data)
        let isConnected = (def?.connectedEffects.isEmpty ?? true) ? nil : layout.connected.contains(b.id)
        let terrainLine: String? = {
            guard let bonus = def?.terrainBonus, let tiles = layout.matchingTiles[b.id] else { return nil }
            return "\(tiles) of \(cells(of: b).count) tiles on \(bonus.terrain.rawValue)"
        }()
        return SheetModel(
            kind: kind, upgradeInProgress: upgrade && b.status == .open && b.scaffold?.ready == false,
            upgradeReady: upgrade && b.scaffold?.ready == true, isConnected: isConnected, terrainLine: terrainLine)
    }

    /// The Upgrade menu: every upgrade not yet owned, with why it cannot start
    /// (R22.4). Menu content beyond the data is a later ticket (R22.6).
    public func upgradeChoices(for id: UUID) -> [UpgradeChoice] {
        guard let b = state.building(id), let def = definition(of: b) else { return [] }
        return def.upgrades.filter { !b.upgradesOwned.contains($0.id) }.map { node in
            do {
                try Placement.checkUpgrade(buildingID: id, nodeID: node.id, in: state, data: data, mode: constructionMode)
                return upgradeChoice(node, of: def, blockedBy: nil)
            } catch {
                return upgradeChoice(node, of: def, blockedBy: error as? PlacementError ?? .wrongStatus)
            }
        }
    }

    private func upgradeChoice(_ node: UpgradeNode, of def: BuildingDefinition, blockedBy: PlacementError?) -> UpgradeChoice {
        UpgradeChoice(
            node: node, blockedBy: blockedBy,
            unlocks: UpgradeText.unlocks(node, of: def, state: state, data: data),
            needs: node.requiredBuildings.compactMap { id in data.buildings.first { $0.id == id }?.displayName })
    }

    /// What the renderer draws for a building: the shared scaffold, a stage
    /// node, or the finished model (R25).
    public func visual(for b: PlacedBuilding) -> BuildVisual {
        guard let def = definition(of: b) else { return .finished }
        let progress = b.status == .scaffold ? (b.scaffold.map(buildProgress) ?? 0) : 1
        return ArtPlan.visual(status: b.status, scaffold: b.scaffold, art: def.art, progress: progress)
    }

    /// Build progress for the art stages: gathered over cost (R25.1).
    public func buildProgress(_ scaffold: Scaffold) -> Decimal {
        let cost = ResourceType.allCases.reduce(Decimal(0)) { $0 + scaffold.cost[$1] }
        guard cost > 0 else { return 0 }
        return ResourceType.allCases.reduce(Decimal(0)) { $0 + scaffold.gathered[$1] } / cost
    }

    // MARK: Edit mode (R10)

    /// The footer Edit button: pick the building to edit by tapping it.
    public func beginEditPicking() {
        guard editingID == nil, preview == nil, !state.buildings.isEmpty else { return }
        editPicking = true
        router.dismiss()
    }

    public func cancelEditPicking() { editPicking = false }

    public func beginEdit(_ id: UUID) {
        guard editingID == nil, state.building(id) != nil else { return }
        editPicking = false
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
            if let featureId { eraseFeature(featureId) }   // R10.8
            endEdit()
        }
        deleteArmed = false
    }

    /// Erases a feature's record when its building is deleted. The Mission board keeps
    /// today's flags, so a rebuild the same day cannot collect again (town R3.12).
    private func eraseFeature(_ featureId: String) {
        guard let store else { return }
        if featureId == MissionBoardModel.featureId {
            let features = FeatureStore(store)
            if let record = try? features.load(featureId, as: MissionRecord.self) {
                let kept = record.keepingOnly(day: todayKey)
                if !kept.days.isEmpty {
                    try? features.save(kept, featureId: featureId)
                    return
                }
            }
        }
        try? store.deleteFeature(featureId)
    }

    // MARK: First run (R16)

    /// What the first-run flow shows now. Driven by the onboarding script.
    public var firstRunPhase: FirstRunPhase {
        guard needsFirstRun else { return .done }
        switch onboarding.current?.kind {
        case "intro":
            let step = onboarding.current
            return .intro(text: step?.text ?? "", button: step?.button ?? "Continue")
        case "healthAsk": return .healthAsk
        default: return .ghostHall
        }
    }

    /// The intro button: ask for Health access, then show the ghost Hall.
    public func continueFromIntro() async {
        guard case .intro = firstRunPhase else { return }
        defaults.set(true, forKey: Self.introSeenKey)
        onboarding.advance()                 // intro -> healthAsk
        await requestHealthAccess?()
        onboarding.advance()                 // healthAsk -> placeHall
        beginPlacement(GameData.hallID)
    }

    /// Shows the ghost Hall when the first run has reached it.
    public func ensureGhostHall() {
        if firstRunPhase == .ghostHall, preview == nil { beginPlacement(GameData.hallID) }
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
            newestSampleAt = report.newestSampleAt
            hasReadHealth = true
            lastPullAt = report.lastPullAt
            lastOpenedDay = report.lastOpenedDay
            if let rings = report.todayRings { todayRings = rings }
            if report.rolledOver { overnight = report.overnight }
            let showOvernight = report.rolledOver && report.overnight != nil
            log = report.log
            noteCollected(report)
            if showOvernight {
                // The overnight card already lists everything earned, so it replaces the collected modal.
                collected = nil
                if !router.isBlocked { router.present(.dailySummary) }
            } else if !report.collected.isEmpty {
                if data.hud.payoutForm == "minimal" {
                    mergeFloating(report.collected.gained, at: report.at)
                } else {
                    collected = report.collected
                    if !router.isBlocked { router.present(.collected(report.collected)) }
                }
            }
            // New buildings open on their own (R11). Only a finished upgrade waits for the "!" tap.
            if report.readyIDs.contains(where: { state.building($0)?.scaffold?.ready == true }) { raise("firstReady") }
            if state.wallet[.food] <= 0 { raise("foodZero") }
            return NotificationPlanner.kinds(for: report)
        }
    }

    /// Adds this sync to "x collected today" and saves it.
    private func noteCollected(_ report: SyncReport) {
        let day = DayKey(date: report.at, calendar: calendar)
        collectedToday = collectedToday.adding(report.result.payout, on: day)
        if let encoded = try? JSONEncoder().encode(collectedToday) {
            defaults.set(encoded, forKey: Self.collectedTodayKey)
        }
    }

    /// Syncs close together merge into one floating "+N" (R19.3).
    private func mergeFloating(_ gained: ResourceBundle, at time: Date) {
        if let since = floatingSince, time.timeIntervalSince(since) <= Self.floatingMergeSeconds {
            floatingGains = floatingGains + gained
        } else {
            floatingGains = gained
        }
        floatingSince = time
    }

    /// The view calls this when the "+N" has been shown.
    public func clearFloating() {
        floatingGains = .zero
        floatingSince = nil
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

    public func openSettings() { router.present(.settings) }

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
        settle()
        do {
            commit(try action())
            lastError = nil
        } catch {
            lastError = error as? PlacementError ?? .wrongStatus
        }
    }

    /// Brings the construction timeline up to now before the player changes anything.
    /// Workers and scaffolds can change while the app is open, so a replay must not
    /// run across such a change (R7): every intent settles first, then acts.
    private func settle() {
        guard !ephemeral, !needsFirstRun else { return }
        let now = clock.now
        let from = min(lastPullAt ?? lastSyncAt ?? trackingStartedAt ?? now, now)
        guard from < now else { return }
        let foodStart = food ?? FoodState(lastFoodAt: trackingStartedAt ?? now)
        let replay = ConstructionReplay.run(
            state, events: [], food: foodStart, from: from, to: now, data: data, mode: constructionMode)
        state = replay.state
        food = replay.food
        lastPullAt = replay.lastPullAt
        for change in replay.changes {
            log.append(change)
            try? store?.appendLog(change)
        }
        persistCity()
    }

    public func clearProjection() { projectedDisplay = nil }

    /// One live-progress tick (every 2 seconds while the app is active). Fills `displayState` from a
    /// replay on a copy and writes nothing else. Returns true when the projection shows a scaffold
    /// finishing, so the app can run one real sync. Nothing is marked ready here.
    @discardableResult
    public func tickProjection() -> Bool {
        guard !ephemeral, !needsFirstRun, ConstructionProjection.hasOpenScaffold(state, mode: constructionMode) else {
            if projectedDisplay != nil { projectedDisplay = nil }
            return false
        }
        let now = clock.now
        let from = min(lastPullAt ?? lastSyncAt ?? trackingStartedAt ?? now, now)
        let foodStart = food ?? FoodState(lastFoodAt: trackingStartedAt ?? now)
        guard let result = ConstructionProjection.project(
            state, food: foodStart, from: from, to: now, data: data, mode: constructionMode) else { return false }
        projectedDisplay = result.display(over: state)
        return !result.finishing.isEmpty
    }

    private func commit(_ result: ConstructionResult) {
        state = result.state
        let now = clock.now
        for change in result.changes {
            let timed = TimedChange(time: now, change: change)
            log.append(timed)
            if !ephemeral { try? store?.appendLog(timed) }
        }
        persistCity()
    }

    private func persistCity() {
        guard !ephemeral else { return }
        try? store?.saveCity(CitySnapshot(
            schemaVersion: data.schemaVersion, state: state, trackingStartedAt: trackingStartedAt,
            lastSyncAt: lastSyncAt, food: food, lastPullAt: lastPullAt, lastOpenedDay: lastOpenedDay,
            todayRings: todayRings))
    }

    public func clearError() { lastError = nil }

    /// Replaces the stockpile and saves the city. For a feature that moves resources
    /// itself, such as the Marketplace (R2.5). Workers see the new stock at once.
    func setWallet(_ wallet: ResourceBundle) {
        state.wallet = wallet
        persistCity()
    }

    // MARK: Debug intents (DEBUG builds only, R29)
    //
    // They go through the same state and store as real play. None of them edits
    // paid progress or the log's pricing history.
    #if DEBUG

    /// Adds resources as an earn event, so open scaffolds fill first and the rest
    /// goes to the stockpile, as real earnings do. No cap, and never paid progress.
    /// A non-positive amount is a no-op.
    public func debugAdd(_ type: ResourceType, amount: Decimal) {
        guard amount > 0 else { return }
        let now = clock.now
        debugEarn([EarnEvent(time: now, resource: type, amount: amount, day: DayKey(date: now, calendar: calendar))])
    }

    /// Runs debug earn events through the same replay as a real sync (earn, pull,
    /// food), logs the changes and saves. They are not paid progress: they skip
    /// the cap, the ring fractions, the overnight report and the collected totals.
    public func debugEarn(_ events: [EarnEvent]) {
        guard !events.isEmpty else { return }
        guard !ephemeral, !needsFirstRun else {
            // No timeline yet (first run, or the stress scene): credit the stockpile.
            for e in events { state.wallet = state.wallet + ResourceBundle([e.resource: e.amount]) }
            persistCity()
            return
        }
        let now = clock.now
        let from = min(lastPullAt ?? lastSyncAt ?? trackingStartedAt ?? now, now)
        let foodStart = food ?? FoodState(lastFoodAt: trackingStartedAt ?? now)
        let replay = ConstructionReplay.run(
            state, events: events.map { EarnEvent(time: max(from, min($0.time, now)), resource: $0.resource, amount: $0.amount, day: $0.day) },
            food: foodStart, from: from, to: now, data: data, mode: constructionMode)
        state = replay.state
        food = replay.food
        lastPullAt = replay.lastPullAt
        for change in replay.changes {
            log.append(change)
            try? store?.appendLog(change)
        }
        persistCity()
    }

    /// Wipes everything: a fresh game, a cleared log and seen hints.
    public func debugReset() {
        try? store?.deleteAll()
        state = CityState()
        log = StateLog()
        paid = PaidProgress()
        food = nil
        lastPullAt = nil
        lastOpenedDay = nil
        todayRings = nil
        overnight = nil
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
        defaults.removeObject(forKey: Self.introSeenKey)
        defaults.removeObject(forKey: Self.collectedTodayKey)
        collectedToday = CollectedToday()
        floatingGains = .zero
        editPicking = false
        router.dismiss()
    }

    /// Fills the city with 30 buildings at mixed build stages, to measure the frame
    /// rate on a device (R25.9). It is shown, never saved or logged. One Hall,
    /// then houses, farms, lumber mills and quarries, packed first-fit on the
    /// level 5 grid. Every fifth building is finished, the rest are scaffolds
    /// at about 10, 35, 60 and 85 percent. Returns how many were placed.
    @discardableResult
    public func debugLoadStressScene() -> Int {
        ephemeral = true
        let hallNodes = (2...5).map { "hall.\($0)" }
        let order = ["hall"] + Array(repeating: "house", count: 8) + Array(repeating: "farm", count: 7)
            + Array(repeating: "mill", count: 7) + Array(repeating: "quarry", count: 7)
        let bounds = Grid.bounds(data.grid, hallLevel: 5)
        var placed: [PlacedBuilding] = []
        var taken = Set<GridPosition>()
        for (index, id) in order.enumerated() {
            guard let def = data.catalog.definition(for: id) else { continue }
            let fractions: [Decimal] = [0.1, 0.35, 0.6, 0.85]
            var b = PlacedBuilding(definitionID: id, anchor: GridPosition(column: 0, row: 0), status: .open)
            if id == "hall" { b.upgradesOwned = hallNodes }
            else if index % 5 != 0 {
                let cost = ResourceBundle(wood: 100)
                b.status = .scaffold
                b.scaffold = Scaffold(
                    target: .newBuilding, cost: cost, gathered: cost.scaled(by: fractions[index % 4]), workers: 1)
            }
            search: for row in bounds.minRow...bounds.maxRow {
                for column in bounds.minColumn...bounds.maxColumn {
                    let cells = Grid.cells(def.footprint, anchor: GridPosition(column: column, row: row), rotation: 0)
                    if Grid.isInside(cells, bounds), taken.isDisjoint(with: cells) {
                        b.anchor = GridPosition(column: column, row: row)
                        taken.formUnion(cells)
                        placed.append(b)
                        break search
                    }
                }
            }
        }
        state = CityState(wallet: ResourceBundle(food: 500, wood: 500, stone: 500, gold: 500), buildings: placed)
        log = StateLog()
        preview = nil
        editingID = nil
        router.dismiss()
        return placed.count
    }

    /// Clears the seen-hints list only.
    public func debugResetHints() {
        showAllTipsAgain()
    }

    #endif
}
