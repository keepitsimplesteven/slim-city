# Town buildings, slice h (verify)

Branch `town/h-verify`, cut from `town/g-views` (e5d799a). Tasks 8.1 to 8.3. No code changed. Docs only.

## 8.1 Headless tests (real counts, run on this branch)

| Script | Result |
|---|---|
| `SlimCityCore/scripts/test.sh` | 402 tests in 39 suites passed, 0 failed |
| `SlimCityPersistence/scripts/test.sh` | 30 tests in 3 suites passed, 0 failed |
| `SlimCityAppLogic/scripts/test.sh` | 257 tests in 38 suites passed, 0 failed |

Total 689 passed. All three exit 0.

## 8.3 Device deploy (real result)

`scripts/deploy-device.sh 00008160-000640611ED0000A`:

- `xcodebuild` printed `** BUILD SUCCEEDED **`.
- `devicectl device install app` succeeded (installed, database sequence 2456).
- Launch **failed**: `Unable to launch com.stevenalberspersonalteam.SlimCity because the device was not, or could not be, unlocked` (FBSOpenApplicationErrorDomain error 7, reason Locked). The phone was locked. The app is installed; the owner unlocks the phone and opens it.
- Nothing was checked on the device. No screen, Health read or notification was seen by me.

## 8.2 Drift table

"Test" names the file in `SlimCityCore/Tests/SlimCityCoreTests` (Core), `SlimCityAppLogic/Tests/SlimCityAppLogicTests` (App) or `SlimCityPersistence/Tests/...`. "Code only" means no automated test; the code was read and the line is the evidence. "Device/Xcode" means it cannot be tested headlessly and was not run.

| R | Task | Test or code | Note |
|---|---|---|---|
| R1.1 | 2.3, 4.4, 7.1 | App `MarketplaceModelTests.registryAndDelete`, `MissionBoardModelTests.registered`, `UISlotsTests`; `PresentationModels.swift` FeatureRegistry | Dock registration: code only (`DockModelTests` use it); sheet routing is Xcode |
| R1.2 | 1.4 | App `FeatureStoreTests`, `MarketplaceModelTests.deleteErases`, `MissionBoardModelTests.deleteKeepsToday`, `DockServiceTests.deleteErases` | |
| R1.3 | 6.4 | App `DockServiceTests.scaffoldDock`, `notBuilt`; `MissionBoardModelTests.noBoard` | Marketplace: buildings only open the screen when `open`; code only |
| R1.4 | none | Core `OnePerCityTests` (slice i) | ✔ Fixed in slice i (`town-i.md`). Was a gap, see "Gaps" 1 |
| R1.5 | 5.2 | Core `TownDataTests`, `DockPlacementTests.realDataValid` | |
| R2.1 | 2.1 | Core `MarketplaceTests.goldNotSold`; App `sellable` | |
| R2.2 | 2.1 | Core `MarketplaceTests.fixedPrice` | |
| R2.3 | 2.1 | Core `MarketplaceTests.unitCost`, `roundsTotal` | |
| R2.4 | 2.2, 7.3 | App `MarketplaceModelTests.stepper`, `costLine`, `shortGold` | View itself: Xcode |
| R2.5 | 2.1, 2.2 | Core `MarketplaceTests.buys`; App `buys` | |
| R2.6 | 2.1, 2.2 | Core `MarketplaceTests.prunes`; App `saves`, `prunes` | |
| R2.7 | 2.2 | Core `MarketplaceTests.boughtToday`; App `prunes` | |
| R2.8 | n/a | none, out of scope | By design |
| R3.1 | 3.2 | Core `MissionEngineTests.newDay`; App `newDay` | |
| R3.2 | 3.1 | Core `threeDifferent`, `stableAndVaries`; `SeededRandomTests` | |
| R3.3 | 1.2 | Core `TownDataTests.bundled`, `targets` | Courier stored in meters |
| R3.4 | 4.2, 4.3 | App `MissionBoardModelTests.progressText`, `noBoard` | Health queries themselves (`HealthKitMissionProvider`): device only, not run |
| R3.5 | 4.2 | code only (`HealthKitMissionProvider` NOT predicate, `AppContainer` hook) | Device only, not run |
| R3.6 | 3.2 | Core `reachesTarget`, `doneSticks`; App `doneSticks` | |
| R3.7 | 3.2 | Core `rewardTable`, `multiplierDoubles` | |
| R3.8 | 3.2, 4.3 | Core `collectOnce`, `collectGuards`; App `collectOnce`, `activeNotCollectable` | |
| R3.9 | 3.2 | Core `newDay`; App `newDay` | |
| R3.10 | 4.3 | none | Missions read Health apart from the rings. Code only: nothing in `MissionBoardModel` touches ring state |
| R3.11 | 3.3 | Core `roundTrip` | |
| R3.12 | 3.3, 4.4 | Core `deleteKeepsToday`; App `deleteKeepsToday`, `deleteErasesWhenEmpty` | |
| R3.13 | 3.1, 4.3 | Core `noReflection`; App `reflectionDrops` | Note text is the spec string, in `MissionBoardModel.swift:38` |
| R3.14 | 4.2 | code only (`HealthKitService.readTypes` has `mindfulType`) | Device only. Code differs from spec: see "Spec updated" |
| R3.15 | 7.2 | App `MissionBoardModelTests.cards`, `hoursLeft`; strings in `MissionBoardModel`, `MissionBoardView` | Layout, outline, dimming: Xcode, not run. No "Collect all" (grep finds none) |
| R4.1 | 4.2 | code only | Device only. Differs: `distanceWalkingRunning` was not authorized before |
| R4.2 | 4.2 | code only (`HealthKitMissionProvider`, no `totalDistance` use outside a comment) | Device only |
| R4.3 | 4.2 | code only (`HKStatisticsQuery`, cumulativeSum) | Device only |
| R4.4 | 4.2 | none | Behavior of Health; nothing to test |
| R4.5 | 4.3 | App `MissionBoardModelTests.failedRead` | |
| R5.1 | 5.2 | Core `DockPlacementTests.lockedBelow3`, `realDataValid` | Data checked: id, 2x3, level 3, `featureId` dock. "One per city" is R1.4, a gap. Model file `dock.usdz` present |
| R5.2 | 5.1 | Core `TerrainShareTests` (all cases) | |
| R5.3 | 5.3 | Core `TerrainTests` (water stays terrain data) | |
| R5.4 | 5.5 | code only (`TerrainLayer.setWaterOverride`, `CitySceneView.swift:186`) | Xcode/simulator only, not run |
| R5.5 | 5.3, 5.4 | Core `DockPlacementTests.spotAtLevel3`, `allPlains`, `twoWaterTiles` | |
| R5.6 | 5.2 | none | Absence of a requirement; Hall data unchanged (R10.4) |
| R5.7 | 5.2 | code only (cost 60 wood, 12 stone, 90 gold in `game-data.json`) | |
| R6.1 | 1.2 | Core `PartnerSourceTests.cities` | |
| R6.2 | 6.1 | Core `wobbleRange`, `wobbleVaries`, `fullDay`, `deterministic` | |
| R6.3 | 6.1 | Core `outsideHours`, `evenSpread`, `twoPartialDays`, `threeDays` | |
| R6.4 | 6.1 | `PartnerSource` protocol; Core `PartnerSourceTests`, `ContractEngineTests.pending` | |
| R6.5 | 7.4 | App `DockModelTests.list` | |
| R7.1 | 6.2 | Core `ContractEngineTests.codable` | |
| R7.2 | 6.4 | App `DockServiceTests.validation`; Core `NegotiationTests.noGold` | |
| R7.3 | 1.2 | Core `ContractEngineTests.payoutPerTerm`; `TownDataTests.terms` | |
| R7.4 | 6.4 | App `DockServiceTests.sendAccepted`, `sendCap`, `signAgain` | |
| R7.5 | 6.2 | Core `payoutPerTerm`, `fakePartner` | |
| R7.6 | 6.2, 7.4 | Core `progressFigures`, `logEntry` | Display only; stock untouched asserted by `settlePays` |
| R7.7 | 6.2, 6.5 | Core `window`, `accumulates`; App `DockSyncHookTests.recordsEvents` | |
| R7.8 | 6.2 | Core `lateSample`, `beforeEnd`; App `settlePays` | |
| R7.9 | 6.4, 6.5, 7.5 | App `settlePays`, `settleAfterClosed`, `DockSyncHookTests.settlesAtSync`, `DockModelTests.settles`, `planner` | Notification delivery: device only |
| R7.10 | 6.2, 6.4 | Core `pending`; App `DockServiceTests.pending` | |
| R7.11 | 6.4 | App `cancelPaysNothing`, `DockModelTests.cancel` | |
| R7.12 | 6.4 | App `signAgain` | |
| R7.13 | 6.2 | Core `logEntry`; App `settles` | Retention pruning: code only, shares the `StateLog.cutoff` helper used by tested logs |
| R7.14 | 6.5, 7.5 | App `DockSyncHookTests.settlesAtSync`, `DockModelTests.summaryLines`, `settles` | |
| R7.15 | n/a | none | Known gap in the spec itself (phone clock) |
| R7.16 | 6.4 | App `deleteErases` | |
| R8.1 | 6.3 | Core `NegotiationTests.codable`; App `validation` | |
| R8.2 | 6.4 | App `sendCap`, `citySlots`, `DockModelTests.slots` | |
| R8.3 | 6.3 | Core `fakeAccepts`; App `sendAccepted`, `DockModelTests.replyShows` | |
| R8.4 | 6.3, 6.4 | Core `sameDate`, `count`, `activeHours`, `strongestAndWeakest`; App `cityOffers`, `notYet`, `noDuplicates`, `sameOnSecondRun`, `noOffersDuringContract`, `catchUp` | |
| R8.5 | 6.4 | App `acceptCityOffer`, `counterAccepted`, `declineAndCancel`, `notYourTurn`, `DockModelTests.incoming` | |
| R8.6 | 6.4 | App `expires` | |
| R8.7 | 6.4 | App `acceptVoidsOthers` | |
| R8.8 | 6.4 | App `declineAndCancel` | |
| R8.9 | 6.3 | `NegotiationSource` protocol and `FakeNegotiationSource`; Core `fakeAccepts` | |
| R8.10 | 6.4 | App `persists` | |
| R9.1 | 7.4 | App `DockModelTests.list`, `incoming` | Layout: Xcode |
| R9.2 | 7.4 | App `DockModelTests.form` | |
| R9.3 | 7.4 | App `replyShows`, `thread` | |
| R9.4 | 7.4 | App `incoming` | |
| R9.5 | 7.4 | App `settles`, `leftText`; Core `progressFigures` | Route picture, bar: Xcode |
| R9.6 | 7.1 | code only (screens sit inside `BuildingSheetView`, same sheet as the others) | Xcode |
| R10.1 | 5.2 | data checked (board: level 3, 2x2, 30 wood, plains) | code only |
| R10.2 | 5.2 | data checked (market: level 4, 3x3, 60 wood + 90 gold, plains) | code only |
| R10.3 | 5.2 | see R5 | |
| R10.4 | n/a | no change made | Hall data not touched by slices a to g; no new test |
| R10.5 | 1.2 | Core `TownDataTests`; no upgrades in data for the three buildings | code only |
| R10.6 | 1.2 | Core `TownDataTests.bundled`, `absent` | |
| R11.1 | 7.5 | App `DockModelTests.planner`, `limiter` | Delivery on a device: not run |
| R12.1 | 1.3, 5.4 | Core `TownDataTests.targets`, `rewardResource`, `rewardBase`, `cityProfile`, `terms`, `slots`, `rate`; `DockPlacementTests.allPlains` | Every listed rejection has a test |

### Requirements with no test

Code only, no automated test: R3.5, R3.10, R3.14, R4.1 to R4.3 (device only), R5.4 (simulator), R5.7, R6.4 (interface only), R9.6, R10.1, R10.2, R10.4, R10.5. R2.8, R4.4, R5.6, R7.15 need none.

### Gaps (not fixed)

1. **(Fixed in slice i, `town-i.md`.) R1.4 one of each building per city is not enforced.** `Placement.validate` has no per-building limit (only `hallLimit` for the Hall). A player can build two Docks, two Marketplaces, two Mission boards. What the services do with a second one was not checked. Fix needs a data flag (for example `maxPerCity`), a new `PlacementError`, a build-menu message and tests. That changes the placement code and its UI, so it is left for the owner to decide (recommend: add it, as its own small slice).
2. **R3.14 "asked at first run, not later".** The read set also gained `distanceWalkingRunning` (decision 35), so an install that was asked before sees the Health ask once more. Not a bug; recorded in the spec now.
3. **R9.6** says "behind the same router". The screens are drawn inside `BuildingSheetView` (decision 58), which the router opens. Same outcome; wording left.
4. No automated test covers `HealthKitMissionProvider`, the typed-in filter, the `TerrainLayer` water override, notifications delivery or any SwiftUI view. All need Xcode, simulator or a device and were not run.
5. Design vs code (names only, behavior kept): `Contract.termHours` is stored, the design had it computed (decision 44); `OfferScheduler.due` has no `now` (49).

### Spec updated on this branch

- `/Users/keepitsimplesteven/.kiro/crew/scratch/18f1d7e6/town-h/.kiro/specs/town-buildings/requirements.md`: R4.1 now says `distanceWalkingRunning` is a new read beside `mindfulSession`, and that an install asked before sees the ask once more. R3.14 is unchanged. This follows decision 35.
- `/Users/keepitsimplesteven/.kiro/crew/scratch/18f1d7e6/town-h/.kiro/specs/town-buildings/tasks.md`: 8.1 and 8.2 ticked; 8.3 marked partly done (build and install ok, launch refused by a locked phone).

## Owner play-test checklist

Unlock the phone and open SlimCity (it is already installed). I ran none of this.

1. **Missions.** Build the Mission board (Hall level 3, 30 wood). Open it. Look at: three cards in order easy, medium, hard, with three different kinds; the "N h left" text; progress as "progress / target unit" (miles for Courier); no "Collect all". Walk or do a workout and pull to sync. A card should turn done and show Collect. Collect once: the stockpile grows by the reward, the button becomes Collected and the card dims. Reopen: it stays collected. Mindful Minutes: with none in 30 days there should be three non-Reflection cards and the note. Check the reward line says multipliers are included when you have workers or connected bonuses. Check the Health ask on first launch after this build includes Mindful Minutes and distance.
2. **Marketplace buy.** Build the Marketplace (Hall level 4). Pick wood, step to 3. The cost should read 50 gold. Buy: gold falls by 50, wood rises by 3, "Bought today" shows wood 3. Try with too little gold: Buy is disabled. Count 0: Buy disabled.
3. **24 hour contract.** Build the Dock. Open it: four cities, "0 of 3" negotiations. Pick a city, make an offer (I need / I offer / For 24 hours). The form must show no amounts. After about 5 seconds the contract starts, with a time-left readout and "So far" lines. Look for a "Waiting for <city>" label only when pending. Cancel should ask again and say it pays nothing. To see a payout, let a term end (or move the clock) and sync: one lump into the stockpile, a log line "You sent ... / You received ...", and a notification when the app is in the background. Also check a city offer arrives (accept, decline, counter, 24 hour timer) and that the daily summary lists the settled contract.
4. **Half-on-water dock.** In build mode, drag the Dock to the east edge. A spot with at least 3 of 6 tiles on water should be legal and green, with water drawn under the whole pier. 2 of 6, or a spot off plains and water, should be refused. After placing, move and then delete it: the water under it must go back to the map as before.
5. **Also try:** build a second Dock or Marketplace. The spec says only one is allowed; this build will let you (gap 1).
