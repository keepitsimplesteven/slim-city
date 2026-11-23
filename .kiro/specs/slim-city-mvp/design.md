# Design: Slim City MVP

Sources: closed wayfinder tickets T00 to T19 and `docs/wayfinder/prototypes/`. Where a ticket has an "Update", "Amended" or "Correction" section, that text wins. Requirement numbers are `R<n>`.

This design describes slots and behavior only. It makes no look-and-feel choices.

## 1. Architecture

Three layers. The package boundaries from `.kiro/steering/slim-city-constraints.md` hold.

```
SlimCity app (iOS 17+)           HealthKit, RealityKit, SwiftUI, UserNotifications
  |  depends on
SlimCityPersistence (package)    SwiftData only. Implements Core's store protocols.
  |  depends on (one way)
SlimCityCore (package)           Pure Swift + Foundation. No UI, Health, SwiftData.
```

| Layer | Owns |
|---|---|
| SlimCityCore | Data file models and loader, catalog, effects math, earning engine, state log rules, construction state machine, placement and grid, food, badge rules, hint rules, onboarding script state, `Clock`, store protocols. |
| SlimCityPersistence | SwiftData models, snapshots, `PersistenceController`, the log store, wipe on schema change. CloudKit sync stays off. |
| App target | HealthKit reads and background delivery, the `SyncInput` adapter, the sync coordinator, the view model, router, sheets, popovers, modal, drawer, dialog, notification service, rendering, art assets. |

The Watch app stays as is: not embedded, not wired to the new sync, no re-added embed or dependency. `PhoneConnectivityManager`, `LedgerReconciler` and `WatchHealthPayload` stay as files and are unused by the new sync.

The render layer today is RealityKit (`BuildingEntityFactory`, `CitySceneView`). The steering file still says SceneKit. A task fixes the steering file.

### Data flow

```
Health (summary, samples, steps)
  -> HealthKit adapter (app)          builds SyncInput
  -> EarningEngine.apply (Core)       reads StateLog + CityState, returns SyncResult
  -> CityStore (Persistence)          saves wallet, paid progress, bar progress, log
  -> view model -> UI
```

Each arrow is a plain function or protocol call. Core never sees a HealthKit type.

## 2. The data file

One JSON file, `game-data.json`, is the real data file. It grows from `docs/wayfinder/prototypes/11-economy/data.json`, which was written for a Python sim. Core loads it with `Codable`. It lives in the Core package as a resource: `SlimCityCore/Sources/SlimCityCore/Resources/game-data.json`, with `resources: [.process("Resources")]` in `Package.swift`.

Foundation `Bundle.module` is allowed in Core. It is not a UI or Apple-app framework.

### Sections

| Section | Holds | Source |
|---|---|---|
| `schemaVersion` | Integer. Bump to wipe saves on a breaking change. | T10 |
| `resources` | Per resource: `source` (`move`, `exercise`, `stand`, `steps`), `goal` (`health` or a fixed number), `base`. | T07, T11 |
| `earning` | `cap` (1.5), `overflow` {rate 0.5, maxRaw 2.0}, `catchUpDays` (7). | T03, T11 |
| `construction` | `assemble` (2.0), `workerCurve` ([0, 1.0, 1.5, 1.8]), `maxWorkersPerScaffold` (3). | T12, T14, T11 |
| `people` | `foodPerPersonDay` (12), `freeFoodPerPersonDay` (same), `foodIntervalMinutes` (open), `graceDays` (1). | T05, T15 |
| `logRetentionDays` | 7. | T04 |
| `grid` | `start` (8), `growthPerLevel` (1 ring). | T08 |
| `costGrowth` | Shared default 1.2. | T02 |
| `buildings` | The catalog (below). | T02 |
| `badges` | Badge rows. | T13, T15 |
| `hints` | Hint rows. | T17 |
| `onboarding` | First-run script. | T16 |
| `hud` | `capColor`, `syncFadeMinutes` (60), `payoutForm` (`modal`), `notificationsPerDay` (1). | T15 |
| `art` | `partsLimit` (40), shared scaffold name. | T18 |
| `hooks` | Switched-off hooks, all false, each with a note. | T09 |

### Building row

```json
{
  "id": "farm",
  "displayName": "Farm",
  "modelName": "farm",
  "footprint": { "w": 3, "h": 3 },
  "baseCost": { "wood": 24, "gold": 30 },
  "costGrowth": null,
  "unlockLevel": 1,
  "workerCapacity": 3,
  "effects": [
    { "kind": "add", "target": "food", "amount": 10, "scope": "self" },
    { "kind": "multiply", "target": "food", "amount": 1.1, "perPerson": true, "scope": "self" }
  ],
  "upgrades": [ { "id": "farm.1", "cost": { "wood": 24, "gold": 20 }, "effects": [], "needs": [], "blocks": [] } ],
  "featureId": null,
  "art": { "piecesPerTileSide": 2, "stages": [[], [], [], []] }
}
```

`target` is a resource id, or `people`, `capacity`, `constructionWorkers`, or `foodDrain`. `scope` is `self`, `type`, or the reserved `neighbors`.

### Mapping from the sim file

| Sim `data.json` | Real data file |
|---|---|
| `sources.<r>.{ring,base}` | `resources.<r>.{source,base}` |
| `cap`, `overflow` | `earning.cap`, `earning.overflow` |
| `assemble`, `worker_curve`, `max_workers_per_scaffold` | `construction.*` |
| `food_per_person_day` | `people.foodPerPersonDay` |
| `start.people`, `start.wallet` | `onboarding` start step |
| `hall.cost.<level>` | the Hall's upgrade node costs |
| `hall.requires.<level>` | the Hall upgrade node's required buildings |
| `hall.people_per_level`, `hall.construction_workers` | Hall effects (`people`, `constructionWorkers`) |
| `buildings.<id>.cost`, `.lv`, `.capacity` | `baseCost`, `unlockLevel`, `workerCapacity` |
| `buildings.<id>.{produces,add,per_worker}` | an `add` effect and a `perPerson` `multiply` effect |
| `buildings.<id>.people`, `.construction_workers` | `people` and `constructionWorkers` effects |
| `upgrades.<id>` | the building's `upgrades` list |
| `players`, `templates`, `days`, `seeds`, `food_rescue`, `limit_scaffolds_to_workers` | Stay in the sim. Not in the game data. |

Sim ids carry over: `hall`, `house`, `farm`, `mill`, `quarry`, `carpenter`, `board`, `market`, `bank`. A new id `records` is added.

Starting numbers are a first pass (T11). The owner tunes them in play tests.

### Gaps in the sim file the data file must fill

- **Footprints.** The sim has none. Use the round 2 prototype sizes: Hall 3x3, House 2x2, Farm 3x3, Lumber mill 2x3, Quarry 4x2, Mission board 2x2, Marketplace 3x3. Bank, Workshop and Records have none yet. Placeholder: 2x2. (Open question 5.)
- **Records.** Not in the sim. Level 5, no effects. Placeholder cost.
- **Level-up unlocks.** Starter list from T08, with the Workshop at level 2 (T11 placeholder).
- **Hall cost on placement.** Sim: wood 15, gold 50. Starting wallet: wood 30, gold 100. That pays the Hall and one house.

## 3. Core model

All types are `Sendable` value types unless noted.

### Resources

- `ResourceType`: `food`, `wood`, `stone`, `gold`. `material` goes.
- `ResourceBundle`: four amounts. Amounts are `Decimal`, so fractions stay exact and costs compare exactly (R1.6). `display` truncates toward zero.

`shortcut: Decimal is slower than Double, which is fine at this scale. Switch only if profiling says so.`

### Catalog

`BuildingDefinition` follows the building row above. `BuildingCatalog` is built from the data file. `BuildingCatalog.default` loads the bundled file.

`UpgradeNode`: `id`, `cost`, `effects`, `needs`, `blocks`, `requiredBuildings`.

`Effect`: `kind` (`add`, `multiply`), `target`, `amount`, `perPerson`, `scope`.

### City state

`CityState` is the single source of truth for what is built. Fields:

- `wallet: ResourceBundle`
- `buildings: [PlacedBuilding]`
- `hallLevel` (derived from the Hall's opened upgrades)
- `people: PeopleState` (total derived from open buildings' `people` effects, plus the pre-Hall base)

`PlacedBuilding`:

| Field | Meaning |
|---|---|
| `id` | UUID, stable. |
| `definitionID` | Catalog key. |
| `anchor` | `GridPosition` of the corner cell (T10). |
| `rotation` | 0 to 3 quarter turns. |
| `status` | `scaffold`, `ready`, `open`. |
| `upgradesOwned` | Upgrade ids that are open. |
| `costPaid` | Total resources paid for this copy and its open upgrades (for refund). |
| `scaffold` | Optional `Scaffold` (below). Present while a build or upgrade is in progress. |
| `stationed` | Production people here. |

`GridPosition` stays as is. Cells are centered on (0, 0), with negative numbers. A footprint covers `anchor + (0..<w, 0..<h)` after rotation.

Grid bounds for Hall level `L`: side `start + 2 * growth * (L - 1)`. An even side has no center cell. Bounds run from `-side/2` to `side/2 - 1` on each axis. Growth adds one cell at each end, so nothing shifts.

### Scaffold

```
Scaffold {
  target: Target          // .newBuilding | .upgrade(nodeID)
  cost: ResourceBundle    // paid up front, refunded on cancel
  gathered: ResourceBundle // per cost resource, 0...cost
  workers: Int
}
```

A new building has `status == .scaffold` and a scaffold. An upgrade keeps `status == .open` and carries a scaffold. See open question 3.

### State log

`StateChange` is an enum with a time. Cases:

`placed(building)`, `upgradeStarted(id, node)`, `opened(id)`, `moved(id, anchor)`, `rotated(id, rotation, anchor)`, `deleted(id)`, `cancelled(id)`, `stationedChanged(id, count)`, `workersChanged(id, count)`.

Rules:

1. `CityState.apply(_ change)` is the **only** way structure changes. Live actions and log replay use the same function. This keeps pricing and play identical.
2. Wallet changes (cost, refund, credit) are not in the log. They are computed by the action that produces the change.
3. `StateLog` holds a `baseline: CityState` (structure at the start of the retention window) and ordered entries.
4. `StateLog.state(at: Date) -> CityState` replays entries up to `at` onto the baseline.
5. `prune(before:)` folds old entries into the baseline. Retention is `logRetentionDays`.
6. A building deleted later still exists in `state(at:)` for earlier times (R3.1).

`StateLogStore` (protocol in Core, implemented in Persistence):

```swift
public protocol StateLogStore: Sendable {
    func baseline() throws -> CityState
    func entries(since: Date) throws -> [TimedChange]
    func append(_ change: TimedChange) throws
    func prune(before: Date, newBaseline: CityState) throws
}
```

`InMemoryStateLogStore` ships in Core for tests.

### Clock

`Clock` (`var now: Date`), `SystemClock` and `FixedClock` stay as they are. `Clock` is the time-source interface (R3.8). Server time later means a new conforming type. `DayKey` stays.

Gaming the clock: a player can change the phone clock. This is accepted for a single-player game (T04). See open question 8.

## 4. Earning

### Inputs

The app target builds one `SyncInput` per sync:

```swift
public struct SourceReading: Sendable {
    let source: Source            // .move, .exercise, .stand, .steps
    let day: DayKey
    let total: Decimal            // day total in source units
    let goal: Decimal             // goal fixed for that day
    let samples: [SourceSample]   // start, end, value
    let userEnteredFlags: ...     // per sample, for the typed-in hook
}
public struct SyncInput: Sendable { let readings: [SourceReading]; let now: Date }
```

### Algorithm, per reading

1. `progress = min(total / goal, cap)`. With the overflow hook on, progress above `cap` pays at `overflow.rate` up to `maxRaw`.
2. `new = progress - paid[source, day]`. If `new <= 0`, stop.
3. Split `new` across samples in proportion to sample value. If there are no samples, use one part at the last sync time.
4. If the typed-in hook is on, drop flagged samples before the split.
5. For each part with start time `t`: `S = log.state(at: t)`.
   - `credit = (base + adds(S, resource)) * part * product(multipliers(S, resource))`
   - For each scaffold in `S` that exists then: `fill = base * part * assemble * curve(workers in S)`, added to the bar of the scaffold's cost resource that has this source, capped at its cost.
6. Add credits to the wallet. Add fills to the bars. Set `paid[source, day] = progress`.
7. Return a `SyncResult` with payouts, bar changes, ready events, and the time.

Only `open` buildings add to `adds` and `multipliers`. A scaffold and a ready building add nothing (R6.4).

The cap limits progress only. Building multipliers apply after it (R1.2).

`curve(n)` reads `workerCurve[min(n, curve.count - 1)]`. Zero workers give 0.

Worked check: ring 50%, one farm (+10), x1.1 once opened. Food: `(100 + 10) * 0.5 * 1.1 = 60.5`.

Bar fill check: a 24-wood scaffold with 1 worker, exercise progress 0.5, wood base 30: `30 * 0.5 * 2.0 * 1.0 = 30`, capped at 24. Done in one sync.

### Real-life work left

For a bar with `remaining = cost - gathered`: `progressNeeded = remaining / (base * assemble * curve(workers))`. Show it as `progressNeeded * goal` in the source's unit (minutes, hours, kcal, steps). It reads without any effort number (R12.10). It uses the current worker count. With 0 workers, show "no workers".

### Days, goals and catch-up

- `DailyGoalStore` keeps the goal fixed per `(source, day)`. First goal seen for the day wins. For a past day with no stored goal, the app asks Health for the goal that day.
- On open, the coordinator builds readings for the last `catchUpDays` days and runs them through the engine oldest first.
- First run: the onboarding script sets `retroactiveDays` (default 1, today). Earlier days are marked paid in full without credit. The retro payout is priced at the state at placement (T16).

### Food

`FoodService` (Core, pure):

- `consume(from: Date, to: Date, state)` walks whole intervals of `foodIntervalMinutes`. Each takes `(people * rate - drain) * interval / day` from the wallet, floored at 0.
- If an interval cannot be paid, it flags `shortage` and starts the grace day (`graceDays`). The penalty hook (off) is called after the grace day. With the hook off it does nothing.
- On open after a gap, it walks the missed intervals in order, within `catchUpDays`.
- Output is `FoodReport { eaten, shortage, graceStarted }` for the collected modal and badges.

The interval length and the catch-up details are open (open question 1).

## 5. Construction state machine

```
              place / start upgrade
   (none) ───────────────────────────► scaffold ──cancel/delete──► (refund, gone)
                                          │ all bars full
                                          ▼
                                        ready ──cancel/delete──► (refund, gone)
                                          │ tap "open"
                                          ▼
                                         open ◄───── upgrade finishes (ready then open)
                                          │ start upgrade
                                          ▼
                                   open + scaffold(upgrade)
```

Rules:

- **Start:** check unlock level, required buildings (for a Hall upgrade, one of each building unlocked at the current level), grid fit, and exact wallet cost. Charge the cost. Create the scaffold. Log `placed` or `upgradeStarted`.
- **Fill:** only the earning engine fills bars (section 4). Fill uses the worker count at the exercise start.
- **Ready:** when every bar equals its cost. Workers are freed (log `workersChanged`). Status becomes `ready`. For an upgrade, the building keeps `open` and the scaffold gets a `ready` flag. The "!" shows in both cases.
- **Open:** a tap logs `opened`. A new building turns `open`. An upgrade appends its node to `upgradesOwned`, clears the scaffold, and adds its cost to `costPaid`. Effects begin here.
- **Cancel or delete:** refund `scaffold.cost`. Clear gathered progress. Delete also refunds the copy cost and open upgrades (`costPaid`). The app warns first.
- **Hall:** one Hall, not deletable. Only one Hall upgrade at a time. Level 5 has no upgrade node.
- **Workers:** assign or remove up to `min(maxWorkersPerScaffold, free people, cap - used)`. Log `workersChanged`.
- **Build progress for art:** `sum(gathered) / sum(cost)` over cost resources. Stages switch at 25, 50, 75 and 100 percent.

`ConstructionEngine` (Core) holds these functions. They return a new `CityState` and the `StateChange` values, or a typed error (`PlacementError` extended).

## 6. Placement and grid

- `PlacementError` gains cases: `locked(level)`, `notEnoughResources`, `outOfBounds`, `overlap`, `hallLimit`, `needsBuildings`, `upgradeInProgress`, `noWorkersFree`.
- `Placement.check(definition, anchor, rotation, state)` is pure and returns valid or an error. The preview calls it on every tap.
- Rotation swaps `w` and `h`. A turn keeps the corner cell if it fits, else returns an error.
- Delete refunds per section 5. Move and turn are free and logged.
- The `neighbors` scope is parsed and ignored (hook, off).

## 7. People and workers

- Total people: pre-Hall base (1) plus sum of `people` effects of open buildings. The Hall's level effects add people.
- `stationed` per building and `workers` per scaffold both draw from the same free pool. `free = total - stationed - construction workers`.
- Construction cap: sum of `constructionWorkers` effects of open buildings, or 1 before the Hall exists.
- Effective construction workers: `min(cap, people)`.
- When people drop (house deleted), free first, then remove the most recently placed assignments. Log the changes.

## 8. Badges, hints and onboarding as data

### Badges

`badges` rows: `id`, `icon` (a name, not an image), `priority`, `reason`, `opens` (sheet part).

`BadgeEvaluator` maps `(CityState, badgeRules, foodState) -> [BadgeInstance]` per building. A badge `id` selects a named predicate in Core. The MVP predicates are `ready`, `needsWorkers`, `needsFood`. A new predicate needs code, a new row for an existing one does not. Rings are not badges. They come from scaffold progress.

### Hints

`hints` rows: `id`, `trigger`, `text`, `target`.

`HintEngine` (Core, pure): `next(event, seen, tipsOn) -> Hint?`. Triggers: `hallPlaced`, `firstScaffold`, `scaffoldNoWorkers`, `firstReady`, `foodZero`. `target` is an element id the app maps to a view. A hint shows once. "Got it" adds its id to `seen`. "Don't show tips" sets `tipsOn = false`. "Show all tips again" clears `seen`. The reference is `prototypes/17-hints.html`.

### Onboarding script

`onboarding.steps` is an ordered list. Each step has a `kind` and params:

| kind | params |
|---|---|
| `intro` | text, button label |
| `healthAsk` | (none) |
| `placeHall` | `ghost: true`, `startsReady: false` |
| `start` | `wallet`, `people`, `constructionCap`, `retroactiveDays`, `autoAssignWorkers` |
| `notificationAsk` | `after: firstScaffold`, `where: drawer` |

`OnboardingState` (Core) is a pure state machine over the steps. The app maps each `kind` to a screen. The Hall-starts-ready alternative flips `startsReady` and adds a house to the wallet (hook, off).

## 9. App target design

### Router

One `Router` object. It holds the current presentation and a stack for full-screen views.

```swift
enum Route {
    case buildCarousel
    case buildingSheet(id: UUID, part: SheetPart?)
    case resourcePopover(ResourceType)
    case peoplePopover
    case syncPopover
    case collected(SyncResult)
    case settings
    case drawer(DrawerContent)
    case dialog(Hint)
    case blocked               // no Health access
    case fullScreen(FullScreenRoute)   // reserved, empty in the MVP
}
```

`present(_:)` and `dismiss()` are the only calls. The city view never opens a screen directly. `fullScreen` has no cases yet, so a takeover is a new case plus a view.

### Slots (behavior only)

| Slot | Behavior |
|---|---|
| Header | Four resource numbers, people `used/total`, sync-age icon. Resource tap opens its popover under it. Cap color and red food come from state. |
| Footer | Build, Edit. |
| Corner | Debug button, `#if DEBUG`. Gear for Settings. |
| Popover | Anchored under its source. Dismiss on outside tap. |
| Collected modal | Center. Lists gains, food eaten, daily-max marks, time since last. One dismiss action. |
| Build carousel | Bottom. Entries: name, current cost, lock with level. Tap picks, then placement preview begins. |
| Building sheet | One sheet. Body by state. Scroll target by `SheetPart`. |
| Dialog | Text, optional portrait, tap to continue. Hint mode adds "Got it" and "Don't show tips". Highlights a target id. |
| Drawer | Bottom, half to two thirds high. Takes any content. Used for the notification ask. |
| Badges | A data-driven set per building, positioned by the render layer. Tap routes to the sheet part. |
| Rings | One per cost resource on a scaffold. Always shown. |
| Edit controls | In 3D: rotate arrows and confirm on the building, Delete with a second confirm. Cancel path in 2D overlays is allowed. |
| Blocked screen | Full cover. Text per R17. Re-checks on foreground. |

Styling of every slot is left open on purpose.

### Sync coordinator

`LiveSyncCoordinator` (app) replaces `DailyClaimCoordinator`. It:

1. Runs on open, on foreground, and on a background-delivery wake.
2. Reads Health through a `HealthDataProviding` extension, builds `SyncInput`.
3. Calls the Core engine, saves through Persistence, runs `FoodService`.
4. Emits `SyncResult` to the view model and a notification request if the app is not active.

### HealthKit (app, extend)

Keep `HealthKitService`, `ActivitySummaryService`, `HealthDataProviding`. Extend them:

- Read Exercise and Stand goals and Move goal (today only Move).
- Read workouts and quantity samples with start and end dates, and steps.
- Enable background delivery on the sample types. Observe, then re-read the summary on wake.
- Add the `com.apple.developer.healthkit.background-delivery` entitlement.
- Mark samples with `HKMetadataKeyWasUserEntered`.
- Report "no data after ask" as blocked.

`HealthKitResourceSync` is rewritten into the adapter that builds `SyncInput`. Keep its idea: pay only the difference.

### Notifications

`NotificationService` protocol in the app target: `requestPermission()`, `schedule(kind)`. Two kinds: `buildReady`, `foodShort`. Limit one per kind per day. Skip when the app is active (the event shows in-app).

## 10. Persistence design

`SlimCityPersistence` keeps its CloudKit-shaped rules: every property has a default, no unique constraints, no required relationships.

| Model | Fields |
|---|---|
| `StoredCity` | `schemaVersion`, wallet (4 values), `trackingStartedAt`, `lastSyncAt`, `lastFoodAt`, grace state. |
| `StoredBuilding` | `id`, `definitionID`, anchor, rotation, status, upgrades owned, cost paid, stationed, scaffold (target, cost, gathered, workers, ready flag). |
| `StoredPaidProgress` | `source`, `day`, `paid`, `goal`. |
| `StoredLogEntry` | `time`, kind, payload (JSON). |
| `StoredLogBaseline` | One row: the baseline `CityState` as JSON. |
| `StoredFeatureData` | `featureId`, payload. Erased when its building is deleted. |
| `StoredSeenHint` | `hintID`. |
| `StoredSettings` | `showTips`. |

`PersistenceController(inMemory:)` stays. New calls: `saveCity`, `loadCity`, `appendLog`, `logEntries`, `pruneLog`, `savePaid`, `loadPaid`, `saveFeature`, `loadFeature`, `deleteFeature`, `markHintSeen`, `seenHints`, `settings`. It conforms to `StateLogStore`.

**Wipe:** on launch, if the stored `schemaVersion` differs from `game-data.json`'s, delete the store and start clean. This also wipes every pre-MVP save. No migration code. (T10)

`StoredLedgerEntry`, `UserDefaultsGrantRecordStore`, and their tests go.

## 11. Migration from current code (T10)

| Part | Action |
|---|---|
| `DayKey`, `Clock`, `SystemClock`, `FixedClock` | Keep. Move `Clock` out of `LedgerService.swift` first. |
| `GridPosition` | Keep. |
| `CameraRig`, pan and zoom | Keep. |
| `HealthKitService`, `ActivitySummaryService`, `HealthDataProviding` | Keep and extend. |
| `HealthKitResourceSync` | Change into the `SyncInput` adapter. |
| `ResourceType`, `ResourceBundle` | Change (four resources, `Decimal`). |
| `BuildingDefinition`, `BuildingCatalog`, `PlacedBuilding` | Rewrite to section 3. |
| `GameState` | Rewrite as `CityState` plus engines. |
| `BalanceConfig`, `Economy`, `EconomyRates`, `HealthMetrics` | Remove. Replaced by `game-data.json` and the earning engine. |
| `CityViewModel`, `AppContainer`, `CityScreen` | Change: one wallet, edit mode, preview, sheet, "!" flow, no claim button. |
| `DebugPanel`, `DebugActions` | Change per R29. |
| `IsometricGridMapper`, `BuildingEntityFactory`, `CitySceneView` | Change: footprints, rotation, 4 stages, badges, rings. |
| `GameSnapshot`, `PersistenceModels`, `PersistenceController` | Change per section 10. |
| `LedgerService`, `DailyLedgerEntry`, `ClaimResult`, `DailyClaimCoordinator`, claim HUD, 7-day backfill | Remove. |
| `StoredLedgerEntry`, `UserDefaultsGrantRecordStore`, `ActivityGrant.target` | Remove. |
| `ResourceMode` and the two wallets | Remove. |
| `AntiCheat` | Change into the typed-in filter hook. |
| Watch app, `PhoneConnectivityManager`, `LedgerReconciler`, `WatchHealthPayload` | Leave. |

Existing tests for claim, ledger, wallet modes and the 1x1 grid are rewritten with the code they cover.

## 12. Art pipeline

- One USDZ per building, named `<modelName>.usdz`, in the app bundle.
- The USDZ holds one merged child node per stage: `stage1`, `stage2`, `stage3`, `stage4`. Each is the merged mesh of the parts listed for that stage in data. The renderer shows the node for the current stage.
- A building with no stage parts uses the shared scaffold: a fenced pad with poles and planks, sized from the footprint by code, with a tint that follows progress.
- A building with no USDZ draws a plain box (current behavior).
- Layout script: `scripts/build_building.py` reads a layout (parts, positions, which parts belong to which stage) and Kenney OBJ pieces, joins them per stage, and calls `scripts/obj_to_usdz.swift`. It extends `scripts/build_house.py`. Layouts live in `art/layouts/<id>.json`. This makes detail above 2 pieces per tile side affordable (making cost grows with the square of the detail).
- Order: Village Hall and House first, then Farm, Lumber mill, Quarry.
- Kenney packs are CC0. `Assets/` stays uncommitted and ignored.
- Face counts for the Hall (3x3): detail 1 about 3,000, 2 about 11,000, 3 about 24,000, 4 about 43,000.
- Not known: whether the OBJ-to-USDZ route keeps child node names, and the device frame rate. Both need Xcode and a device.

## 13. Changes to the frozen API list

The steering file lists a frozen API. T10 allows changing it. When the spec is accepted, update `.kiro/steering/slim-city-constraints.md` to the list below. Until then it holds.

**SlimCityCore**

| Today | Change |
|---|---|
| `ResourceType` | Cases become `food`, `wood`, `stone`, `gold`. |
| `ResourceBundle` | Four resources, `Decimal` amounts. |
| `HealthMetrics`, `Economy`, `EconomyRates` | Removed. |
| `GridPosition` | Same. |
| `BuildingDefinition` | Rewritten (section 3). No `production`, no `score`. `modelName` stays. |
| `BuildingCatalog.default` | Loaded from `game-data.json`. Ids: `hall`, `house`, `farm`, `mill`, `quarry`, `carpenter`, `board`, `market`, `bank`, `records`. |
| `GameState` and `place(buildingID:at:using:) throws(PlacementError)`, `credit`, `score` | Replaced by `CityState` and the engines. `score` goes. |
| `PlacementError` | Extended. |
| `DailyLedgerEntry`, `LedgerService`, `ClaimResult` | Removed. |
| `DayKey`, `Clock` | Kept. |
| `AntiCheatPolicy` (`.passthrough`) | Becomes the typed-in filter, default off. |
| New | `GameData`, `UpgradeNode`, `Effect`, `StateChange`, `StateLog`, `StateLogStore`, `EarningEngine`, `ConstructionEngine`, `Placement`, `FoodService`, `BadgeEvaluator`, `HintEngine`, `OnboardingState`. |

**SlimCityPersistence**

`PersistenceController(inMemory:)` stays. `saveGameState`, `loadGameState`, `upsertLedgerEntry`, `loadLedgerEntries` are replaced by the calls in section 10.

Package changes: `SlimCityCore/Package.swift` gains a resource. The `tools-version` stays unless the resource rule needs more.

## 14. Verification limits

| Headless (`SlimCityCore/scripts/test.sh`, Persistence with the same flags) | Needs Xcode, simulator or device |
|---|---|
| Data file load and checks, effects math, earning engine, state log replay, construction state machine, placement, food, badges, hints, onboarding state, persistence round trips, wipe. | HealthKit reads, authorization behavior, background delivery, the entitlement, notifications, rendering, gestures, screens, USDZ stage nodes, frame rate, anything on the Watch. |

The steering file requires the headless tests to pass before `scripts/deploy-device.sh`. This spec change itself is docs only, so the deploy is skipped.

## 15. Open questions and fog

These are not settled in the tickets. Each has a default so work can start. The owner can change any default.

1. **Food interval length.** T15 says "intervals, data". The sim eats once a day. The round 2 prototype's popover reads "per hour". Default: 60 minutes, as data. How catch-up replays missed intervals is also open. Default: replay each interval in order.
2. **Carpenter's Workshop numbers.** Level 2, cost wood 36 / stone 5 / gold 40, +1 construction worker. Placeholders (T11). Upgrade numbers do not exist.
3. **What an upgrade does to a building while it builds.** Not in the tickets. Default: the building stays open and keeps its old effects, because the Hall must keep its own construction worker. Cancel refunds and drops progress, as T12 says. (T08's "cannot be cancelled" came from the old effort rule and is dropped.)
4. **Workers per scaffold.** T12 says no limit. The prototype and sim use 3. Round 3 was meant to decide it. Default: 3, as data.
5. **Footprints and cost for Bank, Workshop and Records.** None given. Default: 2x2 placeholders.
6. **Do the retroactive and first-run workers get auto-assigned?** Nothing says who puts the first person on the Hall. Default: the onboarding script has `autoAssignWorkers: 1`, so the Hall starts filling. Bars do fill from the retroactive today.
7. **Food penalty.** Not decided. The hook exists, off.
8. **Gaming the clock.** Phone clock for now. Skipped-day tracking uses the goal Health stored for that day, which may be the last goal, not the first (T03). Rework if exploitable.
9. **The chase** (what happens when everything is built). Fog.
10. **Gold exchange and what gold buys beyond costs.** Fog. Sim shows gold piling up.
11. **Medals.** Health cannot read watch badges. Built-in later.
12. **Neighbor bonuses.** Reserved slot only.
13. **Step goal setting.** Fixed in data for now.
14. **Upgrade menu content.** Needs its own post-MVP ticket (T14).
15. **Delete during edit in 3D.** "Double dare" was read as a double confirm. Check on the build.
16. **Concentric rings.** Not pursued.
17. **Records statistics source.** Village-wide totals should come from the log and a ledger so they survive a delete. Decide when Records is built.
18. **Sync cadence.** Health may deliver about hourly. Background delivery for the Activity summary type is not documented (T01). Needs a device test.
19. **Earlier-day goal accuracy.** Health does not say when a mid-day goal change takes effect (T01).
20. **Device frame rate** at 30 staged buildings. Untested.
21. **Steering file says SceneKit.** The app renders with RealityKit. Update the steering file.
