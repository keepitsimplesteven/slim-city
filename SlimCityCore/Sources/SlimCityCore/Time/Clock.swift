import Foundation

/// Provides "now" to the game so day-boundary logic is testable.
///
/// Production uses `SystemClock`; tests inject a fixed instant to exercise
/// timezone and backfill behavior deterministically.
public protocol Clock: Sendable {
    var now: Date { get }
}

/// A clock backed by the real system time.
public struct SystemClock: Clock {
    public init() {}
    #if DEBUG
    public var now: Date { Date().addingTimeInterval(DebugTimeOffset.seconds) }
    #else
    public var now: Date { Date() }
    #endif
}

#if DEBUG
/// A debug-only forward shift of `SystemClock`, so a tester can fast forward the
/// game clock. Always zero unless the debug menu moves it. Never goes backwards.
public enum DebugTimeOffset {
    nonisolated(unsafe) public static var seconds: TimeInterval = 0
}
#endif

/// A clock fixed at a specific instant, for tests.
public struct FixedClock: Clock {
    public let now: Date
    public init(_ now: Date) { self.now = now }
}
