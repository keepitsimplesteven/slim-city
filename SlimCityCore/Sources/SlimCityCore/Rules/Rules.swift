import Foundation

// MARK: - Badges (R20)

/// A badge on one building, taken from a data row.
public struct BadgeInstance: Equatable, Sendable, Identifiable {
    public let id: String
    public let icon: String
    public let priority: Int
    public let reason: String
    /// The building sheet part a tap opens.
    public let opens: String
}

/// Maps a building and the food state to its badges. A badge row in the data
/// picks a named predicate by its `id`. A new row for an existing predicate
/// needs no code. A new predicate needs code (D8).
public enum BadgeEvaluator {
    /// Badges for one building, highest priority first. Several can show.
    /// `stock` is the stockpile; without it the `starved` badge never shows.
    public static func badges(
        for b: PlacedBuilding, hungry: Bool, stock: ResourceBundle? = nil, layout: CityLayout? = nil, data: GameData
    ) -> [BadgeInstance] {
        data.badges
            .filter { applies($0.id, b, hungry: hungry, stock: stock, layout: layout, data: data) }
            .sorted { $0.priority > $1.priority }
            .map { BadgeInstance(id: $0.id, icon: $0.icon, priority: $0.priority, reason: $0.reason, opens: $0.opens) }
    }

    /// Badges for every building that has any.
    public static func all(in state: CityState, hungry: Bool, data: GameData) -> [UUID: [BadgeInstance]] {
        var result: [UUID: [BadgeInstance]] = [:]
        let layout = CityLayout.make(state, data: data)
        for b in state.buildings {
            let list = badges(for: b, hungry: hungry, stock: state.wallet, layout: layout, data: data)
            if !list.isEmpty { result[b.id] = list }
        }
        return result
    }

    private static func applies(
        _ id: String, _ b: PlacedBuilding, hungry: Bool, stock: ResourceBundle?, layout: CityLayout?, data: GameData
    ) -> Bool {
        switch id {
        case "ready":
            return b.status == .ready || b.scaffold?.ready == true
        case "needsWorkers":
            guard let s = b.scaffold else { return false }
            return !s.ready && b.status != .ready && s.workers == 0
        case "starved":
            guard let s = b.scaffold, let stock, b.status != .ready else { return false }
            return !ScaffoldStatus.waitingOn(s, stock: stock).isEmpty
        case "needsFood":
            return hungry && b.status == .open && b.stationed > 0
        case "connected":
            // Only buildings that gain something from connection show it (R8.5).
            guard let layout, let def = data.catalog.definition(for: b.definitionID), !def.connectedEffects.isEmpty else { return false }
            return layout.connected.contains(b.id)
        default:
            return false
        }
    }
}

// MARK: - Hints (R23)

/// Which hints were seen, and whether tips are on. Saved by Persistence.
public struct HintState: Equatable, Codable, Sendable {
    public var seen: Set<String>
    public var tipsOn: Bool

    public init(seen: Set<String> = [], tipsOn: Bool = true) {
        self.seen = seen
        self.tipsOn = tipsOn
    }

    /// "Got it": close this hint for good.
    public mutating func gotIt(_ id: String) { seen.insert(id) }
    /// "Don't show tips": turn every tip off.
    public mutating func turnTipsOff() { tipsOn = false }
    /// Settings: "Show tips" switch.
    public mutating func setTips(_ on: Bool) { tipsOn = on }
    /// Settings: "Show all tips again" clears the seen list.
    public mutating func showAllAgain() { seen = [] }
}

public enum HintEngine {
    /// The hint to show for an event: the first row with that trigger that is
    /// not seen, and only while tips are on. A hint is a plain event, not a
    /// tutorial mode.
    public static func next(event: String, state: HintState, data: GameData) -> HintRule? {
        guard state.tipsOn else { return nil }
        return data.hints.first { $0.trigger == event && !state.seen.contains($0.id) }
    }
}

// MARK: - Onboarding (R16)

/// A pure state machine over the first-run script. The app maps each step
/// `kind` to a screen. A step with an `after` event waits for that event.
public struct OnboardingState: Equatable, Sendable {
    public let script: OnboardingScript
    public private(set) var index: Int
    public private(set) var events: Set<String>

    public init(script: OnboardingScript, index: Int = 0, events: Set<String> = []) {
        self.script = script
        self.index = index
        self.events = events
    }

    public var isDone: Bool { index >= script.steps.count }

    /// The step to show now. Nil when done or waiting on an event.
    public var current: OnboardingStep? {
        guard !isDone, waitingFor == nil else { return nil }
        return script.steps[index]
    }

    /// The event the next step waits for, if it has not happened yet.
    public var waitingFor: String? {
        guard !isDone, let after = script.steps[index].after, !events.contains(after) else { return nil }
        return after
    }

    public mutating func advance() {
        if current != nil { index += 1 }
    }

    public mutating func handle(event: String) { events.insert(event) }

    /// The Hall start the script picks, from its `placeHall` step.
    public var hallStart: (name: String, start: HallStart)? {
        guard let step = script.steps.first(where: { $0.kind == "placeHall" }),
              let name = step.hallStart, let start = script.hallStarts[name] else { return nil }
        return (name, start)
    }

    /// The `start` step: wallet, people, cap, retroactive days.
    public var startStep: OnboardingStep? { script.steps.first { $0.kind == "start" } }
}

public enum Onboarding {
    /// Confirm on the ghost Hall: builds the first city from the script. The
    /// `done` start places the Hall free with its ribbon ready. The `scaffold`
    /// start charges the Hall cost and auto-assigns its workers.
    public static func confirmHall(
        at anchor: GridPosition, script: OnboardingScript, data: GameData
    ) throws(PlacementError) -> ConstructionResult {
        let state = OnboardingState(script: script)
        guard let hall = state.hallStart else { throw .unknownBuilding }
        let wallet = state.startStep?.wallet ?? .zero
        var result = try ConstructionEngine.place(
            GameData.hallID, anchor: anchor, in: CityState(wallet: wallet), data: data,
            ready: hall.start.hallStatus == "open")
        guard case .placed(let placed) = result.changes[0] else { return result }
        for _ in 0..<hall.start.autoAssignWorkers {
            let next = try ConstructionEngine.addWorker(placed.id, in: result.state, data: data)
            result = ConstructionResult(state: next.state, changes: result.changes + next.changes)
        }
        return result
    }
}
