# Town buildings, slice d: Missions, Health and screen model

Branch `town/d-missions-health`, cut from `town/c-missions-core` at `42a3510`. Tasks 4.1 to 4.4 of `.kiro/specs/town-buildings/tasks.md`, plus the slice c note that `validate()` accepted fewer than three mission kinds.

## What changed

- `validate()`: `GameDataError.tooFewMissionKinds` (`GameData+Loading.swift`, `GameDataError.swift`).
- 4.1 `MissionHealthProviding`, `UnavailableHealthProvider` conformance (empty), `FakeMissionHealth` (`SlimCity/SlimCity/Health/HealthDataProviding.swift`, `FakeHealthProvider.swift`).
- 4.2 `SlimCity/SlimCity/Health/HealthKitMissionProvider.swift`; `mindfulSession` and `distanceWalkingRunning` added to the read set in `HealthKitService.swift`.
- 4.3 `SlimCity/SlimCity/ViewModel/MissionBoardModel.swift` (symlinked into AppLogic): cards, hours left, Reflection note, multipliers line, `refresh()`, `collect(_:)`.
- 4.4 `FeatureRegistry.registered` has `missionBoard`; `CityViewModel.eraseFeature` keeps today's flags on board delete.
- Decisions 26 to 36 in `implementation-decisions.md`.

## Tests

| Package | Result |
|---|---|
| SlimCityCore | 358 pass, 0 fail (357 before; 1 new) |
| SlimCityPersistence | 30 pass, 0 fail (unchanged) |
| SlimCityAppLogic | 216 pass, 0 fail (203 before; 13 new in `MissionBoardModelTests`, `UISlotsTests` expectation changed) |

Other checks run:
- `swiftc -typecheck` (macOS SDK, arm64-macos14) of `HealthKitMissionProvider.swift` and `HealthKitService.swift`: clean.
- `scripts/deploy-device.sh 00008160-000640611ED0000A` worked unattended: `BUILD SUCCEEDED`, installed on the paired iPhone, launched. `HealthKitMissionProvider.o` and `MissionBoardModel.o` were built. Log: `$KIROCREW_SCRATCH/deploy-d.log`.

## Not verified

- `HealthKitMissionProvider` was never run against Health data: no steps, run distance, strength or Mindful read was compared with real numbers. The typed-in NOT predicate and the `HKQuery.predicateForObjects(from:)` run distance are untested on a device.
- The first-run Health permission sheet (with Mindful Minutes) was not seen. The app was launched, not driven.
- The multiplier above 1 path (the "multipliers included" line and a scaled reward) is not tested: the tests run with no producer, so every multiplier is 1.
- No screen exists and nothing calls `refresh()` or builds a `HealthKitMissionProvider` yet (slice g).
