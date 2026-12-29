import Foundation

extension CityState {
    /// Applies one change. A change that names a building that is not there is
    /// ignored, so a replay never traps. The wallet is never touched.
    public mutating func apply(_ change: StateChange) {
        switch change {
        case .placed(let building):
            buildings.append(building)
        case .upgradeStarted(let id, let node, let cost):
            update(id) { $0.scaffold = Scaffold(target: .upgrade(node), cost: cost) }
        case .ready(let id):
            update(id) { b in
                b.scaffold?.workers = 0
                if let cost = b.scaffold?.cost { b.scaffold?.gathered = cost }
                if case .upgrade = b.scaffold?.target {
                    b.scaffold?.ready = true
                } else {
                    // A finished new building opens on its own (R11): no ready state, no tap.
                    b.costPaid = b.scaffold?.cost ?? b.costPaid
                    b.status = .open
                    b.scaffold = nil
                }
            }
        case .opened(let id):
            update(id) { b in
                if case .upgrade(let node) = b.scaffold?.target, let scaffold = b.scaffold {
                    b.upgradesOwned.append(node)
                    b.costPaid = b.costPaid + scaffold.cost
                    b.scaffold = nil
                } else {
                    b.status = .open
                    b.scaffold = nil
                }
            }
        case .moved(let id, let anchor):
            update(id) { $0.anchor = anchor }
        case .rotated(let id, let rotation, let anchor):
            update(id) {
                $0.rotation = ((rotation % 4) + 4) % 4
                $0.anchor = anchor
            }
        case .deleted(let id):
            buildings.removeAll { $0.id == id }
        case .cancelled(let id):
            guard let b = building(id) else { return }
            if case .upgrade = b.scaffold?.target {
                update(id) { $0.scaffold = nil }
            } else {
                buildings.removeAll { $0.id == id }
            }
        case .stationedChanged(let id, let count):
            update(id) { $0.stationed = max(0, count) }
        case .workersChanged(let id, let count):
            update(id) { $0.scaffold?.workers = max(0, count) }
        case .pulled(let id, let amount), .earned(let id, let amount):
            update(id) { b in
                guard let scaffold = b.scaffold else { return }
                b.scaffold?.gathered = (scaffold.gathered + amount).clamped(toMax: scaffold.cost)
            }
        }
    }

    public func applying(_ changes: [StateChange]) -> CityState {
        var copy = self
        for change in changes { copy.apply(change) }
        return copy
    }

    private mutating func update(_ id: UUID, _ edit: (inout PlacedBuilding) -> Void) {
        guard let i = buildings.firstIndex(where: { $0.id == id }) else { return }
        edit(&buildings[i])
    }
}
