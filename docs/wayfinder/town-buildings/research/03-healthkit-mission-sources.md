# 03 HealthKit sources for missions

Sources: Apple Developer Documentation JSON (developer.apple.com/documentation/healthkit/...), fetched 2026-12-29. Only Apple primary docs used.

NOTES.md n2: Patrol 1000/2500/7500 steps; Courier run 1/3/5 miles; Town repairs 5/10/15 min strength ("functional strength training", "HIIT", "core training" etc.); Reflection 1/3/5 min "breathe" session.
NOTES.md q7: "Add the mindful-minutes permission. Courier counts running workouts only."

## Summary table

| Mission | Read type | Unit | Watch vs phone | Delay | Gaps |
|---|---|---|---|---|---|
| Patrol (steps) | `HKQuantityTypeIdentifier.stepCount` (cumulative quantity) | `HKUnit.count()` | System records automatically on iPhone and Apple Watch | Not documented as a number. Background delivery via `HKObserverQuery` + `enableBackgroundDelivery`, hourly max on iOS (see below) | Samples may be condensed/coalesced. Phone and Watch both write, so use `HKStatisticsCollectionQuery` / `HKStatisticsQuery` (cumulativeSum), which de-duplicates, not a raw sample sum |
| Courier (run miles, workouts only) | `HKObjectType.workoutType()` filtered to `HKWorkoutActivityType.running`; distance from the workout's distance statistics (`HKQuantityTypeIdentifier.distanceWalkingRunning`) | `HKUnit.mile()` or meter (length) | Watch records running workouts with sensors. Phone-only workouts depend on the recording app. Distance samples are recorded by both | Same as above, workout appears when saved | `HKWorkout.totalDistance` is marked deprecated in the docs (message: use `statistics(for:)` with the distance quantity type). Use `workout.statistics(for: distanceWalkingRunning)`. Plain `distanceWalkingRunning` samples include walking, so they cannot be used for "running only" |
| Town repairs (minutes) | `HKWorkout` with `workoutActivityType` `.functionalStrengthTraining`, `.highIntensityIntervalTraining`, `.coreTraining` | `HKWorkout.duration` (TimeInterval, seconds) | Docs: calorie calculations optimized from Apple Watch sensors. Workouts can also come from third-party apps | Same as above | `duration` is the active duration, which can exclude paused time (docs: depends on init method and workout events). Sum durations across matching workouts. "etc." types are an open list: each type needs listing. Multi-activity workouts (`HKWorkoutActivity`) have per-activity types, so check activities too |
| Reflection (Breathe) | `HKCategoryTypeIdentifier.mindfulSession` (category sample, value `HKCategoryValue.notApplicable`) | Minutes = `endDate - startDate` (category sample has no unit) | Type available on iOS 10+, watchOS 3+ | Same as above | New read permission needed. Apple's HealthKit docs do not name the Breathe app as a writer of mindfulSession; that link is not verified here. Any mindfulness app writes this type, so Breathe sessions are not distinguishable by type alone. Source filtering uses `sourceRevision` |

## Details and quotes

- stepCount: "A quantity sample type that measures the number of steps the user has taken. These samples use count units and measure cumulative values. The system automatically records samples on iPhone and Apple Watch. Sample data may be condensed and/or coalesced by HealthKit."
- distanceWalkingRunning: "measures the distance the user has moved by walking or running... length units... cumulative... automatically records distance samples on iPhone and Apple Watch."
- Activity types: `functionalStrengthTraining` "strength training, primarily with free weights and body weight"; `highIntensityIntervalTraining` "high intensity interval training"; `coreTraining` "core training"; `running` "running and jogging". All four: "optimized calorie calculations ... based on the data from Apple Watch's sensors".
- mindfulSession: "A category sample type for recording a mindful session. Use a notApplicable value with these samples." iOS 10+, watchOS 3+.
- HKWorkout.totalDistance: deprecated per the docs metadata (deprecatedAt "27.3" for all platforms, as listed), "Use statisticsForType: passing the HKQuantityType for the desired distance type". `allStatistics` holds per-type statistics for the workout.
- HKStatisticsCollectionQuery: only for quantity samples, not workouts. "If you want to calculate statistics over workouts ... you must perform the appropriate query and process the data yourself." So steps use a statistics collection query (per-day buckets from midnight, matching q4). Workouts and mindful sessions need `HKSampleQuery`/`HKAnchoredObjectQuery` with a date predicate.
- Delivery: `HKObserverQuery` "alerts you when the store saves or removes matching data", and sees data from "other apps and devices". `enableBackgroundDelivery(for:frequency:)`: wakes the app at most once per frequency, "some sample types have a maximum frequency of [hourly]... on iOS, [a type's] samples have an hourly maximum frequency" (type name lost in extraction). iOS 15+ needs the HealthKit background delivery entitlement (`com.apple.developer.healthkit.background-delivery`). Not supported on the Simulator. The app may not read the store in the background while the device is locked (store is encrypted).
- Watch to phone sync latency: not stated in the Apple docs consulted. Gap. Test on device.
- Permissions: the user grants read access per type. "an app isn't aware when the user denies permission to read data. From the app's point of view, no data of that type exists." So a denied mindfulSession permission looks identical to zero minutes. Needs `NSHealthShareUsageDescription` in Info.plist. Request read for: stepCount, distanceWalkingRunning, workoutType (plus workout route/series only if needed), mindfulSession (new, per q7).
- Purpose rule: HealthKit data cannot be used for advertising; use must be for health/fitness and clear in the UI and marketing text.

## Open gaps for the ticket
1. Numeric Watch-to-phone sync delay: undocumented.
2. Breathe-specific identification: undocumented; use mindfulSession from any source, or filter by source bundle ID after on-device testing.
3. Need the full list for "etc." workout types in n2.
4. Denied-permission state is invisible, so the UI needs a hint to check Settings > Health.
