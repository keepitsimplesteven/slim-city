# Tasks: Slim City MVP

Read `requirements.md` and `design.md` first. Requirement numbers are `R<n>`. Design sections are `D<n>`.

## Delivery

Work ships as small stacked slices, each on its own branch `mvp/NN-short-name`, so the owner can review often without blocking progress. The slice table, branch layout, review-fix rule and command blocks are in [`delivery.md`](delivery.md). Each task below belongs to exactly one slice, listed in the slice table. Agents commit locally and never push. The owner pushes and opens the PRs.

## How to read the check tag

Each task ends with a **Check** tag.

- **Headless**: verified by `SlimCityCore/scripts/test.sh` (SwiftPM with `--disable-sandbox` and workspace-local caches). For SlimCityPersistence use the same flags (`--cache-path`, `--config-path`, `--security-path` under a workspace-local `.swiftpm-home`, and `--disable-sandbox`). A task marked Headless is done only when those tests pass.
- **Xcode / simulator / device**: cannot be verified headlessly. Say so in the report. Never claim a build or behavior that was not run. State what ran and what did not.
- **Docs**: read and review only.

Rules for every task:

- Work on a feature branch, not `main`. Commit small and per logical change, in Conventional Commits.
- Keep Core free of UIKit, SwiftUI, RealityKit, SceneKit, HealthKit, WatchConnectivity and SwiftData. Keep Persistence one-way on Core.
- After a feature or bug-fix task is committed and headless tests pass, run `scripts/deploy-device.sh` (steering file). Skip it for docs-only tasks. Report the real result. Never edit signing, bundle ID or the watch embed.
- Tasks that change public API are explicit. Task 0.1 lists them. Do not change a public API outside a task that names it.

---

## Phase 0: Prepare

- [ ] **0.1 Mark the API break and add the data resource.** In `SlimCityCore/Package.swift`, add `resources: [.process("Resources")]` to the Core target. Add an empty `Sources/SlimCityCore/Resources/` folder with a placeholder `game-data.json` (`{"schemaVersion": 1}`). Add a short note in `design.md` section 13 only if the Package change differs. (R5, D2, D13) **Check: Headless** (build passes).
- [ ] **0.2 Move `Clock` out of `LedgerService.swift`.** Put `Clock`, `SystemClock`, `FixedClock` in `Sources/SlimCityCore/Time/Clock.swift`. No behavior change. (R3.8, D3) **Check: Headless** (existing tests pass).

## Phase 1: Core model and the data file (tests first)

- [ ] **1.1 Write the real data file.** Create `game-data.json` from `docs/wayfinder/prototypes/11-economy/data.json` using the mapping table in D2. Include all sections (`foodIntervalMinutes` 60, `maxWorkersPerScaffold` 3), the ten buildings (add `records`), starter unlock levels, footprints (2x2 placeholders for Bank, Workshop, Records), hints (R23), badges (R20), onboarding script with both Hall starts, `done` as the default and `scaffold` as the written alternative (R16), and the `hooks` section, all false with notes (R30). (R2, R5, R11, R16, R20, R23, R30; D2) **Check: Headless** (loaded by 1.4 tests).
- [ ] **1.2 Resource types.** Change `ResourceType` to food, wood, stone, gold. Change `ResourceBundle` to four `Decimal` amounts with add, subtract, `canAfford`, scale, and a truncating `display`. Rewrite its tests: exact fractions, truncate not round, exact cost compare. (R1.6; D3) **Check: Headless.**
- [ ] **1.3 Catalog and effect types.** Add `BuildingDefinition`, `UpgradeNode`, `Effect`, `Footprint`, art fields, `BuildingCatalog`. Remove `score` and `production`. (R5, R6; D3) **Check: Headless.**
- [ ] **1.4 Data loader and validator.** Add `GameData` (`Codable`) and `GameData.load()` from `Bundle.module`. Validate: unknown building, resource, upgrade, stage-part or badge ids fail with a named error; `unlockLevel` is within the Hall levels; every Hall level has a node; hooks all present. Tests: the bundled file loads; a bad copy per rule fails. (R5.6, R30; D2) **Check: Headless.**
- [ ] **1.5 `BuildingCatalog.default` from the data file.** Replace the hardcoded catalog. (R5; D13) **Check: Headless.**
- [ ] **1.6 Effects engine.** `EffectsEngine.total(resource, state)` as `(sum of adds) x (product of multipliers)`, `perPerson` capped by stationed people and capacity, scope `self` and `type`, scope `neighbors` parsed and ignored, scaffolds and ready buildings contribute nothing. Tests: the ticket 02 worked example (adds 20, multiplier 1.584, food 31.68). (R6; D3) **Check: Headless.**
- [ ] **1.7 Grid and footprints.** Centered coordinates, rotation swap, corner anchor, bounds from Hall level (`start + 2 x growth x (L-1)`), overlap test. Tests: 3x3, 2x3 rotated to 3x2, negative cells, growth keeps cells. (R9.1 to R9.6; D3, D6) **Check: Headless.**
- [ ] **1.8 `CityState` and `apply(change)`.** Add `PlacedBuilding`, `Scaffold`, `StateChange`, and the single `apply` mutator. Tests: apply each change kind; applying a change list twice from the same baseline gives equal states. (R3.5; D3) **Check: Headless.**

## Phase 2: Core engines

- [ ] **2.1 Placement checks.** `Placement.check` and `PlacementError` cases: locked, resources, bounds, overlap, one Hall, needs buildings, upgrade in progress. Tests per case. (R9, R11.3, R11.5; D6) **Check: Headless.**
- [ ] **2.2 Cost growth.** `baseCost x growth^copies`, shared default and per-building override. Test: deleting a copy lowers the next price. (R5.2) **Check: Headless.**
- [ ] **2.3 Construction engine.** Start (charge, scaffold, log), cancel (refund, drop progress), ready, open, delete (refund copy and upgrades), Hall rules (one upgrade at a time, not deletable, top level has none), workers assign and remove with caps. An upgrade keeps the building open and working: tests that it keeps producing and keeps its people during the upgrade, that new effects start only at open, and that cancelling an upgrade refunds and leaves the building as it was. Tests for every arrow in the D5 diagram. (R10.7 to R10.10, R11, R12.1 to R12.2, R12.7, R12.9, R13, R14.3, R14.5; D5, D7) **Check: Headless.**
- [ ] **2.4 People and the worker pool.** Total people, free pool, construction cap, effective workers, shrink on house delete (most recent assignment first). Tests including cap 3 with 2 people. (R7, R13.1 to R13.3; D7) **Check: Headless.**
- [ ] **2.5 State log and replay.** `StateLog` with baseline, entries, `state(at:)`, `prune`; `StateLogStore` protocol; `InMemoryStateLogStore`. Tests: price at start time, a later delete still counts earlier, prune folds into baseline, 7-day retention. (R3.1, R3.2, R3.5, R3.6, R3.8; D3) **Check: Headless.**
- [ ] **2.6 Earning engine.** `SyncInput`, `SourceReading`, `EarningEngine.apply`. Paid progress per source and day, cap, split by sample size, no-sample fallback, pricing by `state(at: sampleStart)`, bar fill by the construction rule, ready events, typed-in filter hook, ring overflow hook. Tests: ticket 03 example (60.5), repeat sync pays 0, progress never goes down, cap with multiplier passes the cap amount, workout spanning a change uses the old state, bar fill example (30 capped at 24), 0 workers fills nothing, hooks off by default. (R1, R2, R3, R12.4 to R12.8; D4) **Check: Headless.**
- [ ] **2.7 Real-life work left.** Pure function from bar, worker count and goal to a display amount in the source unit. Tests with 0, 1, 2 workers. (R12.10; D4) **Check: Headless.**
- [ ] **2.8 Days and catch-up.** `DailyGoalStore` rule (first goal seen wins), catch-up over `catchUpDays` oldest first, retroactive window with earlier days marked paid without credit. Tests with `FixedClock` and a time zone change at midnight. (R2.4, R2.5, R4, R16.5; D4) **Check: Headless.**
- [ ] **2.9 Food service.** Interval walk, floor at 0, shortage and grace day, penalty hook off (does nothing), replay on a gap, free-people rate. Tests with a 60 minute default, and a gap that replays each missed interval in order. (R8; D4) **Check: Headless.**
- [ ] **2.10 Badges, hints, onboarding state.** `BadgeEvaluator` (`ready`, `needsWorkers`, `needsFood`), `HintEngine` (once, "Got it", tips off, show again), `OnboardingState` over the script. Tests per rule and a script swap between the `done` and `scaffold` Hall starts by data only. (R16.6, R20, R23; D8) **Check: Headless.**
- [ ] **2.11 Remove the old once-per-day code.** Delete `LedgerService`, `DailyLedgerEntry`, `ClaimResult`, `BalanceConfig`, `Economy`, `EconomyRates`, `HealthMetrics`, `GameState` (old), their tests, and `AntiCheat` (replaced by the filter in 2.6). Keep `DayKey` and its tests. Delivery: done in slice 1, so Core compiles after `ResourceType` changes. (R1.7; D11, D13) **Check: Headless** (Core builds and tests pass).

## Phase 3: Persistence

- [ ] **3.1 New models and snapshots.** `StoredCity`, `StoredBuilding` (with scaffold), `StoredPaidProgress`, `StoredLogEntry`, `StoredLogBaseline`, `StoredFeatureData`, `StoredSeenHint`, `StoredSettings`, CloudKit-shaped (defaults, no unique constraints). Round-trip snapshot tests. (R28; D10) **Check: Headless** (Persistence tests, same flags).
- [ ] **3.2 `PersistenceController` calls.** Add the calls in D10; keep `init(inMemory:)`; conform to `StateLogStore`. Tests: save then load equals; log append, read, prune; feature data erased on delete; seen hints; settings. (R3.8, R28, R10.8; D10) **Check: Headless.**
- [ ] **3.3 Wipe on schema change.** If the stored `schemaVersion` differs from the data file's, delete the store and start clean. Test with an in-memory store holding an old version. (R16.9; D10) **Check: Headless.**
- [ ] **3.4 Remove old persistence.** (Delivery: done in slice 1.) Delete `StoredLedgerEntry`, `upsertLedgerEntry`, `loadLedgerEntries`, `saveGameState`, `loadGameState` and their tests. (D11, D13) **Check: Headless.**

## Phase 4: Live sync (app target)

- [ ] **4.1 Extend HealthKit reads.** Move, Exercise and Stand goals; workouts; quantity samples with start and end dates; steps; the user-entered flag. Keep `HealthDataProviding` as the seam; add a fake for tests. (R27.1, R2.2, R2.3; D9) **Check: Xcode / device** (HealthKit does not run headless). The fake and the `SyncInput` adapter's pure mapping MAY be unit tested in an Xcode test target; say whether that ran.
- [ ] **4.2 Background delivery and entitlement.** Enable background delivery on the sample types, add `com.apple.developer.healthkit.background-delivery` to `SlimCity/SlimCity.entitlements`, observe and re-read the summary on wake. Do not edit signing settings. (R27.2, R27.3; D9) **Check: Device only.** Report that wake behavior (about hourly, locked phone) was or was not observed.
- [ ] **4.3 Rewrite `HealthKitResourceSync` into the `SyncInput` adapter.** Keep "pay only the difference". Remove `ActivityGrant.target`, `GrantRecordStore`, `UserDefaultsGrantRecordStore`. (R27.4; D9, D11) **Check: Xcode** (compiles); logic is covered by Core tests in 2.6.
- [ ] **4.4 `LiveSyncCoordinator`.** On open, foreground and wake: read, build input, call the engine, save, run food, emit the result. Replace `DailyClaimCoordinator`, `LedgerReconciler` use, the claim HUD, `ResourceMode`, and the two wallets. (R1.7, R4, R27; D9) **Check: Xcode / simulator.** Use the debug fake feed; state that real Health was not used.
- [ ] **4.5 Notification service.** Protocol plus a `UserNotifications` implementation. Build ready and food short, one per kind per day, off if the app is active, no second permission ask. (R26, R16.8; D9) **Check: Device.** The limit rule MAY have a unit test on a fake service.
- [ ] **4.6 Debug tools.** Fake progress (not fake days), add resources, reset, reset seen hints; all under `#if DEBUG`; they never change paid progress. (R29; D9) **Check: Xcode / simulator.**
- [ ] **4.7 Blocked state.** Treat "no data after the ask" as blocked, re-check on foreground, debug builds may use the fake feed. (R17; D9) **Check: Device.** Health prompts cannot be checked headlessly.

## Phase 5: UI slots (app target)

Slots and behavior only. No styling choices. The owner shapes the look by hand afterwards. The layout reference is `docs/wayfinder/prototypes/14-round2.html`; hints reference `17-hints.html`.

- [ ] **5.1 Router.** One `Router` with the `Route` enum from D9; `fullScreen` has no cases. The city view opens nothing directly. (R24; D9) **Check: Xcode / simulator.**
- [ ] **5.2 View model.** One wallet, edit mode, placement preview, selection, sheet state, collected payload, hint queue. Replace the claim fields. (R9, R10, R19; D9) **Check: Xcode.** Pure parts MAY be tested in an Xcode test target.
- [ ] **5.3 City screen frame.** Header slots (four resources, people `used/total`, sync icon), footer Build and Edit, gear, debug corner button in debug builds. (R18.1, R24.3, R24.4; D9) **Check: Xcode / simulator.**
- [ ] **5.4 Popovers.** Resource popover under its number, people popover, sync-age popover, daily-max text and cap color from data, red food at or below 0, empty state for no free people. (R18; D9) **Check: Xcode / simulator.**
- [ ] **5.5 Collected modal.** Gains, food eaten, daily max marks, time since last, nothing on an empty sync, optional minimal "+N" form behind the data option. (R19; D9) **Check: Xcode / simulator.**
- [ ] **5.6 Build carousel.** Locked entries with level, current cost, tap to start placement. (R21; D9) **Check: Xcode / simulator.**
- [ ] **5.7 Placement preview and edit controls.** Tap a cell to move, rotate, valid or blocked, confirm and cancel; edit mode from both entry points, one building at a time, others locked, delete with a second confirm. In 3D the controls sit on the building. (R9.5, R10; D9) **Check: Simulator / device** (gestures, 3D).
- [ ] **5.8 Building sheet.** One sheet, bodies for scaffold, ready, open, stub, and open plus upgrade progress (the normal card with the upgrade rings below it, per D9); plus and minus for workers; cancel with warning; Upgrade menu from data; Edit button; shared stub sheet and empty `featureId` registry. (R15, R22.1 to R22.5; D9) **Check: Simulator.**
- [ ] **5.9 Badges and rings on buildings.** Render data-driven badges from `BadgeEvaluator`, rings per cost resource, worker heads, "!" hover; badge tap opens the sheet part. (R20; D8, D9) **Check: Simulator / device.**
- [ ] **5.10 Dialog box, drawer, hints, Settings.** Reusable dialog with target highlight; drawer for the notification ask; five hints wired to triggers; Settings sheet with "Show tips" and "Show all tips again". (R23, R24.5, R16.8; D8, D9) **Check: Simulator.** Run the hint prototype beside it for comparison.
- [ ] **5.11 First-run flow.** Intro screen, Health ask, ghost Hall, Confirm places the Hall done with its "!" ready (default `done` start; the `scaffold` start also works from data), retroactive payout, notification ask after the first scaffold, all driven by the onboarding script. (R16; D8) **Check: Device** (Health prompts, retroactive payout).
- [ ] **5.12 Wire sync to the screen.** Payout to modal, ready events to badges and notifications, food to header and badges. (R14, R19, R20; D9) **Check: Simulator** with the fake feed; real Health on a device.

## Phase 6: Art

- [ ] **6.1 Stage renderer.** Show `stage1` to `stage4` nodes by build progress; shared scaffold sized to the footprint; plain box fallback; keep the camera as is. Replace `BuildingEntityFactory` and `CitySceneView` parts as needed. (R25.1 to R25.4, R25.7; D12) **Check: Simulator / device.**
- [ ] **6.2 Layout script that builds buildings from data.** Write `scripts/build_building.py`: read `art/layouts/<id>.json` (parts, positions, which parts belong to which stage), take Kenney OBJ pieces, join one merged mesh per stage, call `scripts/obj_to_usdz.swift`. Extend `scripts/build_house.py`; keep it working. Output: `<modelName>.usdz` with `stage1..stage4` nodes. (R25.2, R25.6, R25.8; D12) **Check: Headless for the script run, file output and face counts** (the script runs in a shell). **Check: Xcode / simulator for whether the USDZ keeps node names and renders.** Report both separately.
- [ ] **6.3 Hall and House art.** Write layouts for the Village Hall and House, build their USDZ, set `art.stages` in data, at 2 pieces per tile side. (R25.5, R25.6; D12) **Check: Headless** (script output); **Simulator / device** (look).
- [ ] **6.4 Farm, Lumber mill, Quarry art.** Same method after 6.3. Others stay a box plus the shared scaffold. (R25.5) **Check: as 6.3.**
- [ ] **6.5 Parts limit check.** Add a data check that fails when a stage lists more parts than `partsLimit` (about 40). (R25.6; D2) **Check: Headless.**
- [ ] **6.6 Measure frame rate with 30 staged buildings.** Build a debug scene with 30 buildings at mixed stages on the paired iPhone. Record frames per second (Instruments or an on-screen counter), device model, iOS version, pieces per tile side, parts per building. Write the result in `docs/wayfinder/research/` or `.kiro/specs/slim-city-mvp/notes.md`. Raise the detail number only if the result supports it. (R25.9; D12) **Check: Device only.** Do not claim a number that was not measured.

## Phase 7: Wrap-up

- [ ] **7.1 Update the steering file.** Rewrite the "Frozen public API" section of `.kiro/steering/slim-city-constraints.md` to the list in D13. Fix the SceneKit mentions to RealityKit where the app uses RealityKit. Keep the architecture, build, current-state and device-deploy rules. Do this after the API tasks (1.x to 3.x) land, in the same branch or the next. (D13, D15) **Check: Docs.** Core and Persistence tests MUST pass first.
- [ ] **7.2 Check the hooks.** Confirm every hook in R30 (the Hall start is a script choice, not a hook) exists in the data file as false, has a one-line note, and has a test that proves the off behavior. (R30) **Check: Headless.**
- [ ] **7.3 Full headless pass.** Run `SlimCityCore/scripts/test.sh` and the Persistence tests with the same flags. Report the counts. (all) **Check: Headless.**
- [ ] **7.4 Device pass.** Run `scripts/deploy-device.sh`, then walk the first run, a sync, a build to "!", an open, an edit, and a delete on the phone. Report what worked and what failed, per step. (R14, R16, R17, R19, R27) **Check: Device only.**
- [ ] **7.5 Tune from play tests.** Update numbers in `game-data.json` only (Hall costs, Workshop, food interval, worker curve). Re-run the sim in `docs/wayfinder/prototypes/11-economy/` if useful. (D15) **Check: Headless** for data checks; play feel needs a device.

## Coverage map

| Requirement | Tasks |
|---|---|
| R1 to R4 | 1.2, 2.6, 2.8, 2.11 |
| R5, R6 | 1.1, 1.3 to 1.6, 2.2 |
| R7, R13 | 2.4, 2.3 |
| R8 | 2.9 |
| R9, R10 | 1.7, 2.1, 2.3, 5.7 |
| R11 | 1.1, 2.1, 2.3 |
| R12, R14 | 2.3, 2.6, 2.7, 5.8 |
| R15 | 5.8 |
| R16, R17 | 1.1, 2.10, 3.3, 4.7, 5.11 |
| R18, R19 | 5.3 to 5.5 |
| R20 | 2.10, 5.9 |
| R21, R22 | 5.6, 5.8 |
| R23 | 2.10, 5.10 |
| R24 | 5.1, 5.3, 5.10 |
| R25 | 6.1 to 6.6 |
| R26 | 4.5 |
| R27 | 4.1 to 4.4 |
| R28 | 3.1 to 3.4 |
| R29 | 4.6 |
| R30 | 1.1, 1.4, 7.2 |
