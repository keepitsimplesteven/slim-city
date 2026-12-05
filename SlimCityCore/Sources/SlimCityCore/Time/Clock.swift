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
    public var now: Date { Date() }
}

/// A clock fixed at a specific instant, for tests.
public struct FixedClock: Clock {
    public let now: Date
    public init(_ now: Date) { self.now = now }
}
