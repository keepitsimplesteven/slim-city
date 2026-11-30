#if DEBUG
import Foundation
import SlimCityCore

/// Debug tools that need the fake Health feed (R29). DEBUG builds only.
///
/// They fake PROGRESS inside today, never whole days, and they never touch paid
/// progress: the normal sync reads the fake feed and pays from it, exactly as it
/// would from Health. Add-resources, reset and reset-hints live on `CityViewModel`.
struct DebugActions {
    let feed: FakeHealthProvider
    let clock: Clock
    let calendar: Calendar

    init(feed: FakeHealthProvider, clock: Clock = SystemClock(), calendar: Calendar = .current) {
        self.feed = feed
        self.clock = clock
        self.calendar = calendar
    }

    /// Adds a fraction of each ring to today (0.25 = a quarter of every ring),
    /// stamped now, so the next sync pays it.
    func addFakeProgress(_ fraction: Decimal) {
        feed.addRingProgress(fraction, on: Days.today(clock, calendar: calendar), at: clock.now)
    }

    /// Empties the fake feed.
    func clearFeed() { feed.clear() }
}
#endif
