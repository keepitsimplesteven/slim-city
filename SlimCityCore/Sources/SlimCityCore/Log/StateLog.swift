import Foundation

/// Where the state log is kept. Core ships an in-memory one; Persistence ships
/// the SwiftData one (R3.8).
public protocol StateLogStore: Sendable {
    func baseline() throws -> CityState
    func entries(since: Date) throws -> [TimedChange]
    func append(_ change: TimedChange) throws
    /// Deletes entries before `before` and stores the folded baseline.
    func prune(before: Date, newBaseline: CityState) throws
}

/// An append-only log of structural changes with a baseline (D3).
///
/// `state(at:)` replays the entries up to a time onto the baseline. A building
/// deleted later still exists in `state(at:)` for earlier times (R3.1).
public struct StateLog: Equatable, Sendable {
    public private(set) var baseline: CityState
    public private(set) var entries: [TimedChange]

    /// Entries are kept in time order. Equal times keep their given order.
    public init(baseline: CityState = CityState(), entries: [TimedChange] = []) {
        self.baseline = baseline
        self.entries = entries.enumerated()
            .sorted { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }
            .map(\.element)
    }

    public init(store: StateLogStore) throws {
        self.init(baseline: try store.baseline(), entries: try store.entries(since: .distantPast))
    }

    /// The structure after every entry at or before `date`.
    public func state(at date: Date) -> CityState {
        baseline.applying(entries.filter { $0.time <= date }.map(\.change))
    }

    /// How many entries are at or before `date`. Entries are in time order, so this is a binary search.
    public func entryCount(upTo date: Date) -> Int {
        var low = 0, high = entries.count
        while low < high {
            let mid = (low + high) / 2
            if entries[mid].time <= date { low = mid + 1 } else { high = mid }
        }
        return low
    }

    /// The structure after the first `count` entries.
    public func state(afterEntries count: Int) -> CityState {
        baseline.applying(entries.prefix(count).map(\.change))
    }

    /// The structure after every entry.
    public var latest: CityState { baseline.applying(entries.map(\.change)) }

    public mutating func append(_ change: StateChange, at time: Date) {
        append(TimedChange(time: time, change: change))
    }

    public mutating func append(_ timed: TimedChange) {
        // Insert after the last entry that is not later, so order stays stable.
        let index = entries.lastIndex { $0.time <= timed.time }.map { $0 + 1 } ?? 0
        entries.insert(timed, at: index)
    }

    /// Folds entries before `cutoff` into the baseline.
    public func pruned(before cutoff: Date) -> StateLog {
        let old = entries.filter { $0.time < cutoff }
        let keep = entries.filter { $0.time >= cutoff }
        return StateLog(baseline: baseline.applying(old.map(\.change)), entries: keep)
    }

    /// The oldest time the log keeps: `retentionDays` before `now` (R3.6).
    public static func cutoff(now: Date, retentionDays: Int) -> Date {
        now.addingTimeInterval(-Double(retentionDays) * 86_400)
    }

    /// Prunes this log and the store together. Returns the pruned log.
    public func prune(before cutoff: Date, in store: StateLogStore) throws -> StateLog {
        let result = pruned(before: cutoff)
        try store.prune(before: cutoff, newBaseline: result.baseline)
        return result
    }
}

/// A store in memory, for tests and previews.
public final class InMemoryStateLogStore: StateLogStore, @unchecked Sendable {
    private let lock = NSLock()
    private var base: CityState
    private var items: [TimedChange]

    public init(baseline: CityState = CityState(), entries: [TimedChange] = []) {
        self.base = baseline
        self.items = entries
    }

    public func baseline() throws -> CityState { lock.withLock { base } }

    public func entries(since: Date) throws -> [TimedChange] {
        lock.withLock { items.filter { $0.time >= since } }
    }

    public func append(_ change: TimedChange) throws { lock.withLock { items.append(change) } }

    public func prune(before: Date, newBaseline: CityState) throws {
        lock.withLock {
            items.removeAll { $0.time < before }
            base = newBaseline
        }
    }
}
