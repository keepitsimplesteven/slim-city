import Foundation

/// The new state and the structural changes that produced it. The caller logs
/// the changes with a time. Wallet changes are in `state` only (D3 rule 2).
public struct ConstructionResult: Equatable, Sendable {
    public let state: CityState
    public let changes: [StateChange]
}

/// The construction state machine (D5). Every function is pure: it returns a
/// new state and the changes, or throws a `PlacementError`.
public enum ConstructionEngine {
    // MARK: Start

    /// Places a new building as a scaffold. In `.timed` mode it costs nothing now
    /// (the cost is fixed on the scaffold) and at most `maxOpenScaffolds` may be
    /// open (R1). In `.instant` mode the stockpile pays the full cost and the
    /// building is open at once (R9). A building with `instantBuild` (the road)
    /// always builds that way, whatever the mode (R4.2). With `ready: true` the
    /// building is placed already built and free, as the default Hall start (R16.3).
    public static func place(
        _ definitionID: String, anchor: GridPosition, rotation: Int = 0,
        in state: CityState, data: GameData, id: UUID = UUID(), ready: Bool = false,
        mode: ConstructionMode = .timed
    ) throws(PlacementError) -> ConstructionResult {
        guard let def = data.catalog.definition(for: definitionID) else { throw .unknownBuilding }
        let cost = ready ? ResourceBundle.zero : Pricing.cost(of: def, in: state, data: data)
        var probe = state
        if ready { probe.wallet = Pricing.cost(of: def, in: state, data: data) }
        // A free ready start skips the scaffold cap; the probe wallet already covers its cost.
        try Placement.check(def, anchor: anchor, rotation: rotation, in: probe, data: data,
                            mode: ready ? .instant : mode)

        let instant = (mode == .instant || def.instantBuild) && !ready
        let built = ready || instant
        let building = PlacedBuilding(
            id: id, definitionID: definitionID, anchor: anchor, rotation: ((rotation % 4) + 4) % 4,
            status: built ? .open : .scaffold, costPaid: instant ? cost : .zero,
            scaffold: built ? nil : Scaffold(target: .newBuilding, cost: cost))
        var next = state
        next.apply(.placed(building))
        if instant { next.wallet = next.wallet - cost }
        return ConstructionResult(state: next, changes: [.placed(building)])
    }

    /// Starts an upgrade. The building stays open and keeps working. Costs
    /// nothing in `.timed` mode; in `.instant` mode the stockpile pays and the
    /// scaffold is ready at once.
    public static func startUpgrade(
        _ id: UUID, node: String? = nil, in state: CityState, data: GameData,
        mode: ConstructionMode = .timed
    ) throws(PlacementError) -> ConstructionResult {
        let upgrade = try Placement.checkUpgrade(buildingID: id, nodeID: node, in: state, data: data, mode: mode)
        var changes = [StateChange.upgradeStarted(id: id, node: upgrade.id, cost: upgrade.cost)]
        if mode == .instant { changes.append(.ready(id: id)) }
        var next = state.applying(changes)
        if mode == .instant { next.wallet = next.wallet - upgrade.cost }
        return ConstructionResult(state: next, changes: changes)
    }

    // MARK: Finish

    /// All bars are full. Frees the workers and opens the building (R11). An upgrade
    /// scaffold turns ready and waits for the tap.
    public static func markReady(_ id: UUID, in state: CityState) throws(PlacementError) -> ConstructionResult {
        guard let b = state.building(id) else { throw .notFound }
        guard let scaffold = b.scaffold, !scaffold.ready, b.status != .ready else { throw .wrongStatus }
        return apply(.ready(id: id), to: state)
    }

    /// The "!" tap on a finished upgrade: its node is added. New buildings open on
    /// their own (R11), so they never wait for a tap.
    public static func open(_ id: UUID, in state: CityState) throws(PlacementError) -> ConstructionResult {
        guard let b = state.building(id) else { throw .notFound }
        let upgradeReady = b.status == .open && b.scaffold?.ready == true
        guard b.status == .ready || upgradeReady else { throw .wrongStatus }
        return apply(.opened(id: id), to: state)
    }

    // MARK: Cancel and delete

    /// Cancels a scaffold: refunds what was gathered on it (R8). A new
    /// building goes away. An upgrade scaffold clears and the building stays.
    public static func cancel(_ id: UUID, in state: CityState) throws(PlacementError) -> ConstructionResult {
        guard let b = state.building(id) else { throw .notFound }
        guard let scaffold = b.scaffold else { throw .wrongStatus }
        var next = state.applying([.cancelled(id: id)])
        next.wallet = next.wallet + scaffold.gathered
        return ConstructionResult(state: next, changes: [.cancelled(id: id)])
    }

    /// Deletes a building and refunds the cost paid for the copy and for each
    /// open upgrade (`costPaid`), plus what is gathered on a scaffold in
    /// progress (R8). The Hall cannot be deleted.
    public static func delete(
        _ id: UUID, in state: CityState, data: GameData
    ) throws(PlacementError) -> ConstructionResult {
        guard let b = state.building(id) else { throw .notFound }
        if b.definitionID == GameData.hallID { throw .hallNotDeletable }
        var refund = b.costPaid
        if let scaffold = b.scaffold {
            // A finished new building has costPaid == cost already; do not count it twice.
            if case .upgrade = scaffold.target { refund = refund + scaffold.gathered }
            else if b.status == .scaffold { refund = refund + scaffold.gathered }
        }
        var next = state.applying([.deleted(id: id)])
        next.wallet = next.wallet + refund
        let shrink = People.shrinkChanges(next, data: data)
        return ConstructionResult(state: next.applying(shrink), changes: [.deleted(id: id)] + shrink)
    }

    // MARK: Edit

    public static func move(
        _ id: UUID, to anchor: GridPosition, in state: CityState, data: GameData
    ) throws(PlacementError) -> ConstructionResult {
        let (b, def) = try lookup(id, state, data)
        try Placement.check(def, anchor: anchor, rotation: b.rotation, in: state, data: data, ignoring: id)
        return apply(.moved(id: id, anchor: anchor), to: state)
    }

    /// A quarter turn. Keeps the corner cell, or refuses if it does not fit.
    public static func rotate(
        _ id: UUID, in state: CityState, data: GameData
    ) throws(PlacementError) -> ConstructionResult {
        let (b, def) = try lookup(id, state, data)
        let turned = (b.rotation + 1) % 4
        try Placement.check(def, anchor: b.anchor, rotation: turned, in: state, data: data, ignoring: id)
        return apply(.rotated(id: id, rotation: turned, anchor: b.anchor), to: state)
    }

    // MARK: Workers and people

    public static func addWorker(_ id: UUID, in state: CityState, data: GameData) throws(PlacementError) -> ConstructionResult {
        guard let b = state.building(id) else { throw .notFound }
        guard let scaffold = b.scaffold, !scaffold.ready, b.status != .ready else { throw .wrongStatus }
        let people = People.summary(state, data: data)
        guard scaffold.workers < data.construction.maxWorkersPerScaffold else { throw .workerLimit }
        guard people.free > 0, people.working < people.effectiveConstructionWorkers else { throw .noWorkersFree }
        return apply(.workersChanged(id: id, count: scaffold.workers + 1), to: state)
    }

    public static func removeWorker(_ id: UUID, in state: CityState) throws(PlacementError) -> ConstructionResult {
        guard let b = state.building(id) else { throw .notFound }
        guard let scaffold = b.scaffold, scaffold.workers > 0 else { throw .workerLimit }
        return apply(.workersChanged(id: id, count: scaffold.workers - 1), to: state)
    }

    /// Stations one person in an open building, up to its capacity.
    public static func addStationed(_ id: UUID, in state: CityState, data: GameData) throws(PlacementError) -> ConstructionResult {
        guard let b = state.building(id) else { throw .notFound }
        guard b.status == .open else { throw .wrongStatus }
        guard b.stationed < EffectsEngine.capacity(
            of: b, in: state, catalog: data.catalog, layout: CityLayout.make(state, data: data)) else { throw .workerLimit }
        guard People.summary(state, data: data).free > 0 else { throw .noWorkersFree }
        return apply(.stationedChanged(id: id, count: b.stationed + 1), to: state)
    }

    public static func removeStationed(_ id: UUID, in state: CityState) throws(PlacementError) -> ConstructionResult {
        guard let b = state.building(id) else { throw .notFound }
        guard b.stationed > 0 else { throw .workerLimit }
        return apply(.stationedChanged(id: id, count: b.stationed - 1), to: state)
    }

    // MARK: helpers

    private static func lookup(
        _ id: UUID, _ state: CityState, _ data: GameData
    ) throws(PlacementError) -> (PlacedBuilding, BuildingDefinition) {
        guard let b = state.building(id) else { throw .notFound }
        guard let def = data.catalog.definition(for: b.definitionID) else { throw .unknownBuilding }
        return (b, def)
    }

    private static func apply(_ change: StateChange, to state: CityState) -> ConstructionResult {
        ConstructionResult(state: state.applying([change]), changes: [change])
    }
}
