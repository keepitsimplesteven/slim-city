# Tasks: Stockpile construction

Read `design.md` in this folder first, then `docs/prototype/construction-model-overview.md` sections 1 and 2. Rule numbers are `R<n>` from `design.md`.

## Delivery

- Base branch: `proto/6-feedback-1`. Work ships as small stacked slices, each cut from the one before: `proto/7a-...`, `proto/7b-...` and so on (table below).
- Agents commit locally and never push. The owner pushes and opens PRs. Give the owner the push and PR commands per slice, as in `.kiro/specs/slim-city-mvp/delivery.md`. Building never waits for review.
- Conventional Commits. Small commits, one logical change each. Stage only files you changed. Do not commit stray changes to `project.pbxproj` or other files you did not edit.
- Log every open detail you decide in `docs/prototype/implementation-decisions.md` under a heading `Stockpile construction`.
- Write one report per slice in `docs/prototype/stockpile-<slice>.md`: what changed, tests run and counts, what was not verified.

## Check tags

- **Headless**: `SlimCityCore/scripts/test.sh`. For `SlimCityPersistence` and `SlimCityAppLogic`, the same flags (`--disable-sandbox`, workspace-local `.swiftpm-home` paths for `--cache-path`, `--config-path`, `--security-path`).
- **Xcode / simulator / device**: not verifiable headlessly. Say so in the report. Do not claim a build you did not run.
- **Docs**: read and review.

## Rules for every task

- Core stays pure: no UIKit, SwiftUI, SceneKit, HealthKit, WatchConnectivity or SwiftData. Persistence depends one way on Core. Rendering, HealthKit and WatchConnectivity stay in app targets.
- Change public API only where `design.md` section 4 allows.
- Tests first for Core logic. Keep tests deterministic with `FixedClock`.
- No effort metric. Costs are resources only.
- Do not re-add the watch embed or dependency. Do not touch signing or the bundle ID. Keep the `SCNLookAtConstraint` camera.
- After a feature slice is committed and headless tests pass, run `scripts/deploy-device.sh`. Skip it for docs-only slices. Report the real result. If it fails with "No Accounts", the owner must sign in under Xcode > Settings > Accounts and unlock the phone. Do not retry in a loop.

## Slices

| Slice | Branch | Tasks | Check |
|---|---|---|---|
| a | `proto/7a-construction-data` | 1.1, 1.2 | Headless |
| b | `proto/7b-core-construction` | 2.1 to 2.5 | Headless |
| c | `proto/7c-core-earning-replay` | 3.1 to 3.4 | Headless |
| d | `proto/7d-persistence` | 4.1, 4.2 | Headless |
| e | `proto/7e-app-logic` | 5.1 to 5.4 | Headless |
| f | `proto/7f-app-views` | 6.1 to 6.6 | Xcode / simulator |
| g | `proto/7g-sim-verify` | 7.1 to 7.3 | Headless, then device |

Slices a to c break the app target build (it uses the changed Core API) until slice e fixes `AppLogic` and slice f fixes the views. Say so in each report. Do not hide it with stubs in the app.

---

## Phase 1: Decisions and data (slice a)

- [ ] **1.1 Record decisions.** Copy design section 8 (the author's defaults) and the owner's rules R1 to R11 summary into `docs/prototype/implementation-decisions.md` under `Stockpile construction`. List section 8 items as "default, owner may change". (R1 to R11) **Check: Docs.**
- [ ] **1.2 Data file.** Update `game-data.json` as in design section 3: add the new `construction` fields (including `pullPerDay` per resource) and `art.buildingScale`, remove `assemble` and `hooks.alternativeFillRules`, bump `schemaVersion`. Update `GameData` types and validation (rules in design section 3). Fix `GameDataTests`, `DataResourceTests`, `HooksTests`. New tests: each new validation rule fails with a named error on a bad copy. (R1, R3, R6; design 3) **Check: Headless.**

## Phase 2: Core construction (slice b)

- [ ] **2.1 Allocator.** `Game/Allocator.swift`, per R4. Tests: even split; weighted split 2:1:0; a cap forces a redistribution; every item capped gives leftover; zero weights give all to leftover; rounding remainders by largest remainder with ties by placement order; the sum of shares plus leftover equals the input; the result is the same when run twice. Add a property-style test over many random cases (seeded). (R4) **Check: Headless.**
- [ ] **2.2 Free placement and the scaffold cap.** `ConstructionMode` enum (`.timed`, `.instant`). `ConstructionEngine.place` and `startUpgrade` take `mode: ConstructionMode = .timed`. In `.timed`: no wallet check or debit, `costPaid` stays 0, throw `.tooManyScaffolds` past `maxOpenScaffolds` (count scaffolds that are not ready; includes upgrades and the Hall). Update `Placement.check` and `checkUpgrade`. Add `PlacementError.tooManyScaffolds`. Fix `PlacementTests`, `ConstructionEngineTests`. (R1, R9) **Check: Headless.**
- [ ] **2.3 Instant mode.** In `.instant`: require `wallet.canAfford(cost)` else `.notEnoughResources`; take the cost; set the building `ready` (upgrade: `scaffold.ready`); `costPaid = cost`; the scaffold cap does not apply; workers are not required. Tests: design example D, an upgrade in instant mode, a short wallet. (R9) **Check: Headless.**
- [ ] **2.4 Cancel and delete refunds.** `cancel` refunds `scaffold.gathered`. Finishing a build sets `costPaid = cost`. `delete` of a finished building keeps refunding `costPaid`. Delete of a scaffold or upgrade in progress refunds `gathered`. Tests for each. (R8) **Check: Headless.**
- [ ] **2.5 State change cases.** Add `StateChange.pulled(id:amount:)` and `.earned(id:amount:)`. `CityState.apply` adds the amount to `scaffold.gathered`, clamped to `cost`. Old encoded logs still decode (add a test with a fixture). Applying a change list twice from the same baseline gives equal states. (R7; design 4) **Check: Headless.**

## Phase 3: Core earning and replay (slice c)

- [ ] **3.1 Food step.** Add `FoodService.step(interval end:, state:, food:, data:)` for one interval. `consume(to:...)` calls it. `FoodServiceTests` pass unchanged. (R7) **Check: Headless.**
- [ ] **3.2 Earning returns events.** Change `EarningEngine.apply` to return `[EarnEvent]` (time, resource, amount, source day) and the updated `PaidProgress`. Remove `rawFills`, `barFills` and the `assemble` fill. It no longer credits the wallet. Keep caps, overflow hook, typed-in filter, `capReached` and the day-cap fix. New timestamp rule: progress with no samples is stamped at `max(lastSyncAt, start of reading.day)` and never later than `now`. Tests: samples priced at their start time; the no-samples midnight case (example F); a workout split across two days pays each day its ring total. Update `EarningEngineTests`, `DaysTests`. (R7, R11 data) **Check: Headless.**
- [ ] **3.3 Replay.** `Game/ConstructionReplay.swift` per R7 and R6, using the allocator (R3, R4), the pull rate, the food reserve and `FoodService.step` for ticks. Late events apply at `from`. Emit aggregated `.pulled` and `.earned` per scaffold and `.ready` at the true fill time. Tests: design examples A, B, C, E, G; a scaffold that fills mid-gap frees its share for the next; the food reserve is never pulled or funneled below the interval need; 0 workers pull nothing; a stock-limited split by worker weight; the property test (stock is never negative, `gathered <= cost`, resources in equals resources out). (R3 to R7) **Check: Headless.**
- [ ] **3.4 Badges and display helpers.** Add badge `starved` (open scaffold, workers > 0, a needed resource has zero stock and no pull is possible). Add pure helpers: `ScaffoldStatus.waitingOn` and `ScaffoldStatus.etaHours` (nil when unknown). Replace `RealLifeWork.left`/`WorkLeft` with these. Update `RulesTests` and badge data. (R12) **Check: Headless.**

## Phase 4: Persistence (slice d)

- [ ] **4.1 Stored fields and migration.** Add `lastPullAt: Date?`, `lastOpenedDay`, and `todayRings` (day, move, exercise, stand fractions, `asOf`) to `CitySnapshot` and the stored models. Bump the schema version. Migration for old saves: keep each in-flight scaffold's `gathered`, and credit the unpulled part (`cost - gathered`) back to the wallet once, because it was paid at placement. First read how the controller handles a schema change today. If it wipes instead of migrating, implement the migration as a pure Core function `LegacyScaffoldMigration` that the loader calls. If that cannot be done without breaking an existing test or changing a public API, stop and ask the owner. Tests: round trip; an old snapshot fixture migrates; the controller loads new fields as nil. Fix `SnapshotMappingTests`, `PersistenceControllerTests`. (design 4) **Check: Headless** (Persistence flags).
- [ ] **4.2 Log storage.** The state log store keeps the new change cases. Test a saved and reloaded log with `.pulled` and `.earned`. (R7) **Check: Headless.**

## Phase 5: App logic (slice e)

- [ ] **5.1 Sync coordinator.** `LiveSyncCoordinator.apply` follows design section 5: earning -> replay (food included) -> log -> save. The separate `FoodService.consume` call goes away. `SyncReport` and `CollectedPayload` report, per scaffold, earned and pulled amounts, and the stockpile gain. Fix `AppLogicTests`. (R7, design 5) **Check: Headless.**
- [ ] **5.2 Overnight sync.** Track `lastOpenedDay`. On the first sync of a new local day set `rolledOver`, and build `OvernightReport` (design R10). Tests with `FixedClock`: first open of the day produces a report; a second open the same day does not; an open after a long gap (a 30 hour gap, a 3 day gap) reports every scaffold's gains and when builds became ready; nothing happened gives no report. (R10) **Check: Headless.**
- [ ] **5.3 Today's rings model.** `TodayRings` filled from the readings in each sync: fraction = `total / goal` for move, exercise and stand, plus `asOf`. Pure `ResourceRingModel` for food, wood and stone (lap 1, lap 2 up to `earning.cap`, `dailyMax` flag, stale). Gold gets no ring model. Tests: 40%, 100%, 130%, 150% and above, goal 0, a new day resets. (R11) **Check: Headless.**
- [ ] **5.4 View model.** `CityViewModel`: remove the affordability grey-out for build and upgrade; show `tooManyScaffolds` as a message; pass `ConstructionMode` from a debug setting (default `.timed`); `sheetModel` and `buildProgress` use gathered-over-cost, the status line (waiting on, ETA, needs a worker) and the last causes log; `cancelConstruction` uses the new refund. Update `PresentationModels` (`CollectedView`: earned vs stock, `ResourcePopoverModel` unchanged). Fix `UISlotsTests`, `ArtTests` if they break. (R1, R8, R9, R12) **Check: Headless.**

## Phase 6: App views (slice f)

All Xcode / simulator. Say so in the report. Do not claim a successful run you did not do. Styling is not decided here. Use plain controls and the existing look. The owner will react in prototype rounds.

- [ ] **6.1 Build menu and scaffold sheet.** Build menu no longer greys out unaffordable items; it shows the scaffold cap message. `BuildingSheetView.scaffoldPart` shows per-resource progress rings, the status line, the causes log, and the worker +/- as today. `SceneOverlays.BuildingMarkers` show `starved`. (R1, R12) **Check: Xcode / simulator.**
- [ ] **6.2 Resource rings in the header.** A ring around the food, wood and stone icons from `ResourceRingModel`; two laps; Daily max; the stale note. Slot only: default colors red, green, blue; no gold ring. (R11) **Check: Xcode / simulator.**
- [ ] **6.3 While you were away card.** Show `OvernightReport` on open using the Daily summary sheet. Nothing shown when empty. (R10) **Check: Xcode / simulator.**
- [ ] **6.4 Debug toggle.** In `Debug/DebugPanel.swift`, a switch "Instant build" that sets `ConstructionMode.instant`. Off by default. Debug builds only. Stored as an app debug setting, not in the city. (R9) **Check: Xcode / simulator.**
- [ ] **6.5 Copy.** Update hint and badge text in `game-data.json` for the new model (the `rings` hint, `scaffoldNoWorkers`, `starved`). Wording is plain and short. List each changed string in the report for the owner to review. (R12) **Check: Docs.**
- [ ] **6.6 Draw buildings 10% smaller.** Read `art.buildingScale` (default 0.9) and scale each building model uniformly about the center of its footprint. Apply it in `BuildingEntityFactory`, the scaffold stages in `SharedScaffold`, the placement ghost and the marker position. Do not change footprints, grid math or placement tests. Tap and drag hit areas keep the full footprint. Take simulator screenshots of a dense block, before and after, and put them in the report. Keep the screenshots out of git if they match `sim-screenshot*.png`. (R13) **Check: Xcode / simulator.**

## Phase 7: Simulation and verification (slice g)

- [ ] **7.1 Scenario tests.** One Core test file `StockpileScenarioTests` that runs the owner's story end to end with `FixedClock` and fake readings: place 3 scaffolds with 2, 1 and 0 workers; earn at a time during the gap; open the app after the gap; check the bars, the stockpile, ready times and the overnight report. A second scenario runs in `.instant`. A third runs a midnight-crossing workout split across two days. (R3, R7, R9, R10) **Check: Headless.**
- [ ] **7.2 Economy sim.** Find the economy sim that produced `docs/wayfinder/prototypes/11-economy/data.json` and update it for pull and earn rules. Rerun the personas. Report stalls, spam of scaffolds, hoarding (stock grows without use) and any resource that is never a bottleneck. If the sim is not in the repo, say where it lives and what is needed. Do not tune `pullPerDay`. (design 7) **Check: Docs and headless where the sim runs.**
- [ ] **7.3 Verify and deploy.** Run all package tests, the simulator build, and `scripts/deploy-device.sh`. Report the real result of each. Write the final report `docs/prototype/stockpile-report.md`. Include a list of what the owner must check on the phone: header rings against the watch, the overnight card after a night, a workout that crosses midnight (compare each day's ring total with the sample sums), the instant toggle, and frame rate with 3 scaffolds. (all) **Check: Xcode / simulator / device. Not verifiable headless.**

## Owner questions to carry forward

If the implementer needs a ruling, put it in the slice report and keep going with the stated default. Open items are in design section 8.
