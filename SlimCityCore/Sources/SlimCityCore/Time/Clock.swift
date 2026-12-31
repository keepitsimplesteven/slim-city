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

/// A debug-only scale on how fast workers build. Always 1 in release builds.
/// The debug menu moves it. It does not touch the clock, the log or earning.
public enum BuildSpeed {
    #if DEBUG
    nonisolated(unsafe) public static var scale: Decimal = 1
    #else
    public static let scale: Decimal = 1
    #endif
}
