# Stack 2: engines and persistence

Branch `proto/2-engines-persistence`, cut from `proto/1-core-model`. Worktree: `/Users/stevenalbers/projects/kiro-workspace/slim-city-proto`. Nothing pushed.

## Tasks done

| Task | Result |
|---|---|
| 2.1 | `Placement.check` and `Placement.checkUpgrade`. `PlacementError` extended |
| 2.2 | `Pricing.cost` = base x growth^copies (shared default, per-building override) |
| 2.3 | `ConstructionEngine`: place, startUpgrade, markReady, open, cancel, delete, move, rotate, workers, stationed. Upgrade keeps the building open and working |
| 2.4 | `People.summary`, `People.shrinkChanges` (cap 3 with 2 people = 2 workers) |
| 2.5 | `StateLog`, `StateLogStore`, `InMemoryStateLogStore` (replay, prune, 7-day cutoff) |
| 2.6 | `EarningEngine`, `SyncInput`, `SourceReading`, `PaidProgress`, `SyncResult`. Hooks off by default |
| 2.7 | `RealLifeWork.left` |
| 2.8 | `Days.window`, `Days.prepare` (first goal wins, catch-up, retroactive window) |
| 2.9 | `FoodService`, `FoodState`, `FoodReport` (60 minute interval, gap replay, grace day, penalty hook off) |
| 2.10 | `BadgeEvaluator`, `HintEngine` + `HintState`, `OnboardingState` + `Onboarding.confirmHall` |
| 2.11 | Confirmed done in stack 1: grep finds no `LedgerService`, `DailyLedgerEntry`, `ClaimResult`, `BalanceConfig`, `EconomyRates`, `HealthMetrics`, `AntiCheat` or old `GameState` in Core |
| 3.1 | New SwiftData models and `CitySnapshot` mapping |
| 3.2 | `PersistenceController` calls, conforms to `StateLogStore` |
| 3.3 | `wipeIfSchemaChanged(expected:)`, run on init with the data file's version |
| 3.4 | Old models, snapshots, calls and tests removed |

Also added: `SlimCityPersistence/scripts/test.sh` (copy of Core's flags).

## Commits since stack 1

```
acef0ed feat(core): add placement checks, upgrade checks and copy cost growth
568f7d2 feat(core): add people pool and the construction state machine
365abf0 feat(core): add state log with replay, prune and a store protocol
674c886 feat(core): add earning engine with paid progress, bar fill and hooks
95796e5 feat(core): add real-life work left and day catch-up rules
9e857b2 feat(core): add food service with interval replay and grace day
4803ba3 feat(core): add badges, hints and onboarding state
ab58081 build(persistence): add scripts/test.sh with the sandbox-safe SwiftPM flags
1295c54 feat(persistence)!: new city, log, paid progress, hint and feature stores
c88e1f8 docs(prototype): log stack 2 implementation decisions
```

## Tests

| Package | Command | Result |
|---|---|---|
| SlimCityCore | `SlimCityCore/scripts/test.sh` | **180 tests in 16 suites, all passed** (70 after stack 1) |
| SlimCityPersistence | `SlimCityPersistence/scripts/test.sh` | **22 tests in 2 suites, all passed** (in-memory SwiftData) |

Both ran in the worktree with `--disable-sandbox` and workspace-local `.swiftpm-home`.

## What could not be verified

- App targets (`SlimCity/`, watch) still do not build. They use removed Core and Persistence API. Not built, not changed. `deploy-device.sh` not run.
- On-disk SwiftData: only in-memory stores were tested. The recovery path that deletes a store the new schema cannot open (a pre-MVP save) has no test.
- Core and Persistence were built for macOS only. iOS and watchOS were not built.
- CloudKit sync stays off and untested.
- `FoodService` prices every missed interval with today's people, not the log (shortcut noted in code).
- Nothing exercises the Health adapter or notifications (later stacks).

## Notes for later stacks

- The app should build one `SyncInput` per sync, run `Days.prepare`, then `EarningEngine.apply`. Append `result.changes` to the log at `result.at`, then save city, paid progress and log.
- Placement and every construction action return `ConstructionResult { state, changes }`. The caller logs `changes` with a time.
- All choices are in `docs/prototype/implementation-decisions.md` (section "stack 2").
