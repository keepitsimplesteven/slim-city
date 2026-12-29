import Foundation

/// Day rules: fixed goals, catch-up window and the first-run retroactive window
/// (R2.4, R2.5, R4, R16.5). Days end at local midnight on the phone clock.
public enum Days {
    public static func today(_ clock: Clock, calendar: Calendar) -> DayKey {
        DayKey(date: clock.now, calendar: calendar)
    }

    /// The last `count` days ending today, oldest first.
    public static func window(now: Date, count: Int, calendar: Calendar) -> [DayKey] {
        let start = calendar.startOfDay(for: now)
        return (0..<max(1, count)).reversed().compactMap { back in
            calendar.date(byAdding: .day, value: -back, to: start).map { DayKey(date: $0, calendar: calendar) }
        }
    }

    /// Readies readings for `EarningEngine.apply`:
    /// - keeps only days inside the catch-up window, oldest first;
    /// - swaps in the goal fixed for each source and day (first one seen wins);
    /// - when `retroactiveDays` is given (a new or wiped save), marks every
    ///   earlier day paid in full without credit, so only that window pays.
    public static func prepare(
        _ readings: [SourceReading], now: Date, calendar: Calendar, paid: PaidProgress,
        data: GameData, retroactiveDays: Int? = nil
    ) -> (readings: [SourceReading], paid: PaidProgress) {
        var paid = paid
        let window = self.window(now: now, count: data.earning.catchUpDays, calendar: calendar)
        let retroStart = retroactiveDays.map { self.window(now: now, count: $0, calendar: calendar).first }
        var prepared: [SourceReading] = []
        for reading in readings.sorted(by: { $0.day < $1.day }) where window.contains(reading.day) {
            let goal = paid.recordGoal(reading.goal, source: reading.source, day: reading.day)
            if let start = retroStart, let first = start, reading.day < first, goal > 0 {
                let rule = ResourceType.allCases.compactMap { data.rule(for: $0) }.first { $0.source == reading.source }
                let raw = reading.total / goal
                paid.paid[PaidKey(source: reading.source, day: reading.day)] =
                    rule.map { EarningEngine.progress(raw: raw, rule: $0, data: data) } ?? min(raw, data.earning.cap)
                continue
            }
            prepared.append(SourceReading(
                source: reading.source, day: reading.day, total: reading.total, goal: goal, samples: reading.samples))
        }
        return (prepared, paid)
    }
}
