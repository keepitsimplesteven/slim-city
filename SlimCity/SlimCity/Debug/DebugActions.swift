#if DEBUG
import Foundation
import SlimCityCore

/// Debug tools that need the fake Health feed (R29). DEBUG builds only.
///
/// Fake progress is debug income: it is added next to whatever the real feed
/// pays, ignores the daily cap, and flows through the same earn, replay and pull
/// path as a real sync. It never touches paid progress, rings or the overnight report.
@MainActor
struct DebugActions {
    let feed: FakeHealthProvider
    let viewModel: CityViewModel
    let clock: Clock
    let calendar: Calendar

    init(feed: FakeHealthProvider, viewModel: CityViewModel, clock: Clock = SystemClock(), calendar: Calendar = .current) {
        self.feed = feed
        self.viewModel = viewModel
        self.clock = clock
        self.calendar = calendar
    }

    /// Adds a fraction of each ring (0.25 = a quarter of every ring) as earn events
    /// stamped now. No daily cap.
    func addFakeProgress(_ fraction: Decimal, data: GameData) {
        let now = clock.now
        let events = EarningEngine.debugEvents(
            fraction: fraction, at: now, day: Days.today(clock, calendar: calendar),
            log: viewModel.log, data: data)
        viewModel.debugEarn(events)
    }

    /// Empties the fake feed.
    func clearFeed() { feed.clear() }
}
#endif
