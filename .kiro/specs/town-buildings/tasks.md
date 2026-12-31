# Tasks: Town buildings (Marketplace, Mission board, Dock)

Read `design.md` and `requirements.md` in this folder first. Rule numbers are `R<n>` from `requirements.md`. Section numbers are from `design.md`.

## Delivery

- Base branch: `prototype`. Work ships as small stacked slices, each cut from the one before: `town/a-data`, `town/b-marketplace` and so on (table below).
- Follow the Delivery section of `.kiro/specs/stockpile-construction/tasks.md` for commits, pushes and PRs. Commit as `kiss-agent[bot]`. Conventional Commits. Never commit to `main`. One logical change per commit. The owner merges. Do not merge.
- Log every open detail you decide in `docs/prototype/implementation-decisions.md` under a heading `Town buildings` (design section 8).
- Write one report per slice in `docs/prototype/town-<slice>.md`: what changed, tests run and counts, what was not verified.
- Dispatch at most one or two background agents at a time. The owner's Mac has limited memory.

## Check tags

- **Headless**: `SlimCityCore/scripts/test.sh`, `SlimCityPersistence/scripts/test.sh`, `SlimCityAppLogic/scripts/test.sh`. Plain `swift test` fails in the sandbox here; the scripts add `--disable-sandbox`.
- **Xcode / simulator / device**: not verifiable headlessly. Say so in the report. Do not claim a build you did not run.
- **Docs**: read and review.

## Rules for every task

- Core stays pure: Foundation only. No UIKit, SwiftUI, RealityKit, SceneKit, HealthKit, WatchConnectivity, UserNotifications or SwiftData. Persistence depends one way on Core.
- Every tunable number lives in `game-data.json`. Slots and behavior only in the UI. No styling, theming or art direction beyond the existing Kenney skin.
- Tests first for Core logic. Keep them deterministic with `FixedClock` and fixed seeds.
- Seeded things come from `SeededRandom` (design 2.1), never `Hasher`, `Date()` or system random.
- Do not re-add the watch embed or dependency. Do not touch signing or the bundle ID. Keep the RealityKit look-at camera.
- Do not add Marketplace or Dock upgrades, a buy cap, "Collect all", filters, streaks, or any real-player code (requirements, out of scope).
- After a feature slice is committed and headless tests pass, run `scripts/deploy-device.sh`. Skip it for docs-only slices. Report the real result.

## Slices

| Slice | Branch | Tasks | Check |
|---|---|---|---|
| a | `town/a-data` | 1.1 to 1.4 | Headless |
| b | `town/b-marketplace` | 2.1 to 2.3 | Headless |
| c | `town/c-missions-core` | 3.1 to 3.3 | Headless |
| d | `town/d-missions-health` | 4.1 to 4.4 | Headless, then device |
| e | `town/e-dock-placement` | 5.1 to 5.4 | Headless, then Xcode |
| f | `town/f-dock-core` | 6.1 to 6.5 | Headless |
| g | `town/g-views` | 7.1 to 7.5 | Xcode / simulator |
| h | `town/h-verify` | 8.1 to 8.3 | Headless, then device |

## 1. Data and shared code (slice a)

- [ ] 1.1 Add `SeededRandom` (design 2.1) in `Core/Random/`. Tests pin the output of three seeds and check `shuffle` is a permutation. (R3.2, R6.2, R8.4)
- [ ] 1.2 Add the data types `MissionRules`, `MarketplaceRules`, `DockRules`, `CityRule`, `TermRule` and the `missions`, `marketplace` and `dock` blocks in `game-data.json` (design 2.3), decoded with `decodeIfPresent` and defaults. A data file without them still loads. Bump `schemaVersion` 3 to 4. (R10.6)
- [ ] 1.3 Extend `GameData.validate()` with every case in R12 except the dock-spot rule (that one is 5.4). One test per rejection. (R12)
- [ ] 1.4 Add the `FeatureStore` helper in AppLogic: load, save, delete a `Codable` record by `featureId` through `PersistenceController`. Tests use the in-memory store. (R1.2)

## 2. Marketplace (slice b)

- [ ] 2.1 `Marketplace.goldCost` and `Marketplace.buy` and `MarketLog` (design 3). Tests: cost per resource at rate 5, round up, buy debits gold and credits the resource, short gold throws, gold cannot be bought, `n = 0` throws. (R2.1 to R2.7)
- [ ] 2.2 `MarketplaceModel` in AppLogic: pick, count, cost line, Buy, the "Bought today" lines. It saves the city and the `marketplace` record, and prunes entries past `logRetentionDays`. (R2.4 to R2.7)
- [ ] 2.3 Register `marketplace` in `FeatureRegistry`. Deleting the building erases the record (existing path). Tests. (R1.1, R1.2)

## 3. Missions: Core (slice c)

- [ ] 3.1 `MissionTotals`, `MissionSlot`, `MissionRecord` and `MissionEngine.roll` (design 4.1). Tests: three different kinds, same for the same day, different across days, Reflection excluded when unavailable, never fewer than three kinds. (R3.2, R3.13)
- [ ] 3.2 `MissionEngine.slots`, `settle` and `collect`. Tests: states `active`, `done`, `collected`; `done` sticks when progress falls; reward at multiplier 1 matches the table in R3.7 (halves up); a multiplier of 2 doubles it; collecting twice throws; a new day starts fresh. (R3.4 to R3.9)
- [ ] 3.3 `MissionRecord` pruning to the log retention and the board-delete rewrite that keeps only today's flags. Tests. (R3.11, R3.12)

## 4. Missions: Health and screen model (slice d)

- [ ] 4.1 `MissionHealthProviding` and an empty `UnavailableHealthProvider` conformance. A fake for tests. (design 4.2)
- [ ] 4.2 `HealthKitMissionProvider` in the app target: steps, run distance from running workouts via workout statistics, strength minutes by type, mindful minutes, `hasMindfulSamples`. Add `HKCategoryType(.mindfulSession)` to the read set so the first-run ask includes it. Honor the typed-in switch. **Xcode / device only.** (R4, R3.14)
- [ ] 4.3 `MissionBoardModel` in AppLogic: refresh on sync and on open, build the three cards, the hours-left text, the Reflection note, the "multipliers included" line. Read the multipliers from the building breakdown (**confirm** the call, design 4.1). Collect adds the reward to the wallet and saves city and record. A failed read gives zero and a retry. Tests with the fake provider. (R3.4 to R3.15, R4.5)
- [ ] 4.4 Register `missionBoard`. Make the board delete keep today's flags (3.3). Tests. (R1.1, R3.12)

## 5. Dock: building, placement, map, look (slice e)

- [ ] 5.1 Add `TerrainShare` and `terrainRequired` to `BuildingDefinition` (decode with `decodeIfPresent`) and the share check in `Placement.checkTerrain`. Tests: 3 of 6 water passes, 2 of 6 fails, a non-plains land cell fails, rotation, a non-dock building on water still fails. (R5.2, design 5.1)
- [ ] 5.2 Add the `dock` building to `game-data.json`: id, model, 2x3, unlock level 3, `featureId` `dock`, cost, `allowedTerrain` water and plains, `terrainRequired`. Copy the `art` parts from `art/layouts/dock.json` (**confirm** how the other buildings' parts get into the data file). Register the model `dock.usdz` where the others are listed. (R5.1, R5.7, R10.3)
- [ ] 5.3 Widen the east-edge water in `terrain.rows` (design 5.1, R5.5). Keep the water one body that touches the edge. All existing terrain tests, including the cluster tests, still pass.
- [ ] 5.4 Add the `DockPlacementTests` and the validation rule from R12: at Hall level 3 a legal dock spot exists, with two water tiles none does. (R5.5, R12)
- [ ] 5.5 `TerrainLayer.setWaterOverride` and its calls from the scene, for placed docks and the placement ghost (design 5.1). **Xcode / simulator only.** Check a half-on-water dock looks like it stands in water, and the map is restored when the dock is moved or deleted. (R5.4)

## 6. Dock: Core and service (slice f)

- [ ] 6.1 `FakePartnerSource` and `PartnerSource` (design 5.2). Tests: wobble inside 0.8 to 1.2, nothing earned outside 06:00 to 22:00, a 24 hour window from 15:00 sums two partial days, same seed gives the same answer. (R6)
- [ ] 6.2 `Offer`, `Contract`, `ContractEngine.record` and `settle` (design 5.3). Tests: only events inside the window count, a late sample with an old time counts when synced after the end, payout is `round(earned x share)` for each of the three terms, pending holds the payout, a contract before its end returns `nil`. (R7.1 to R7.10)
- [ ] 6.3 `Negotiation`, `NegotiationSource`, `FakeNegotiationSource` and `OfferScheduler` (design 5.4). Tests: the fake accepts after the delay, the same date gives the same offers, one to two offers a day, active hours respected, city gives its strongest resource and asks its weakest. (R8.3, R8.4)
- [ ] 6.4 `DockRecord` and `DockService.afterSync` (design 5.5) in AppLogic. Tests: accept voids the others, slots cap at three in both directions, an offer expires after 24 hours, incoming offers only with no contract and a free slot, a catch-up over several days, a settle after the app was closed, cancel pays nothing, delete erases the record and drops a pending payout. (R7.11 to R7.16, R8)
- [ ] 6.5 Hook `DockService.afterSync` after `LiveSyncCoordinator.apply`, pass `SyncReport.result.events`, and add the settled lines to `OvernightReport`. Tests. (R7.14)

## 7. Screens and notifications (slice g)

- [ ] 7.1 Register `dock` in `FeatureRegistry` and route the three features from `BuildingSheetView` (**confirm** where it picks stub or feature). (R1.1)
- [ ] 7.2 `MissionBoardView`: variant A from the prototype `docs/wayfinder/town-buildings/prototypes/05-mission-board.html`. No "Collect all". (R3.15)
- [ ] 7.3 `MarketplaceView`: pick, stepper, cost line, Buy, "Bought today". (R2.4, R2.7)
- [ ] 7.4 `DockView` and its `DockModel`: the city list, the offer form of three rows with no amounts, the waiting and counter screens, the contract screen, incoming offers with a timer, the open count out of three, the log. A short timer while the screen is open runs `afterSync` so the five second reply shows. Built from `docs/wayfinder/town-buildings/prototypes/08-dock-v2.html`. (R9)
- [ ] 7.5 Add `dockOffer` and `contractEnded` to `NotificationKind`, their text, and the calls from `DockService`. Add the daily summary lines for settled contracts to `DailySummaryView`. Tests for the limiter use. (R11, R7.14)

Every UI task is **Xcode / simulator only**. Say so in the report.

## 8. Verify (slice h)

- [x] 8.1 Run all three headless test scripts. Report the real counts.
- [x] 8.2 Check the specs for drift: every R number in `requirements.md` has a task and a test or a stated reason it has none. Write the table in the slice report.
- [ ] 8.3 (build and install ran; launch refused, phone locked; owner play-test pending) Run `scripts/deploy-device.sh` and report the real result. Then the owner plays a day: the three missions, a Marketplace buy, a 24 hour contract, a half-on-water dock. The owner reviews the look by hand. Do not claim device checks you did not run.
