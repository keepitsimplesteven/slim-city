# Prototype implementation decisions

Where the MVP spec leaves a detail open, the prototype picks the first reasonable option and logs it here.
Format: task, decision, why, how to change it. Grouped by stack, in build order. The list of calls the owner
most likely wants to rule on is at the end: "Open for owner review".

| Stack | Branch | Sections |
|---|---|---|
| 1 | `proto/1-core-model` | setup, removed code, decimals, upgrades that replace a multiplier, effect scopes, data file layout |
| 2 | `proto/2-engines-persistence` | placement errors, refunds, people, earning, days, food, badges and hints, persistence |
| 3 | `proto/3-sync-app-core` | Health reads, sync coordinator, notifications, debug tools, router and view model, scene |
| 4 | `proto/4-ui-slots` | slots, popovers, modal, carousel, sheet, hints, first run |
| 5 | `proto/5-art-wrapup` | USDZ route, layouts, stages, parts limit, frame-rate test, steering, hooks, tuning |

## 2026-11-30, stack 1

### Setup: spec docs already on main
- **Task:** setup step 1.
- **Decision:** No "bring in docs" commit. `origin/main` already holds `.kiro/specs/slim-city-mvp`, `.kiro/steering` and `docs/wayfinder` (PR #13 merged the spec). `prototype` is `origin/main` with no extra commit.
- **Why:** `git checkout docs/spec-mvp -- ...` would have produced an empty commit.
- **Change:** none needed.

### Old types and tests removed in the Phase 0/1 stack
- **Task:** 2.11 (done early, as delivery.md slice 1 says).
- **Decision:** Removed `GameState`, `Economy`, `EconomyRates`, `HealthMetrics`, `BalanceConfig`, `LedgerService`, `ClaimResult`, `DailyLedgerEntry`, `AntiCheat` and their tests. Also removed the old `BuildingDefinition`, `BuildingCatalog` and `PlacedBuilding` in the same commit, because they use the old `ResourceBundle` API and are rewritten by 1.3. `PlacementError` moved to `Game/PlacementError.swift` unchanged (2.1 extends it). `DayKey` tests kept in `DayKeyTests.swift`.
- **Why:** Core must compile between commits.
- **Change:** n/a.

### Persistence and app do not build
- **Task:** all of Phase 1.
- **Decision:** `SlimCityPersistence` and the app target use removed Core API. They break from this stack on. Stacks 2 and 3 fix them. Nothing was changed there.
- **Why:** The spec expects it (delivery.md, "From slice 1 until slice 10 the app target does not build").

### Decimal JSON and unknown resource ids
- **Task:** 1.2, 1.4.
- **Decision:** Amounts are `Decimal` and decode straight from JSON numbers (a test checks 1.1 and 1.584 stay exact). `ResourceBundle` decoding throws `GameDataError.unknownResource` for a bad key, so a bad cost fails with a named error. Missing keys read as 0. `subtract` clamps at 0.
- **Why:** The spec wants named load errors and exact fractions.
- **Change:** `Economy/ResourceBundle.swift`.

### Upgrade that replaces a multiplier
- **Task:** 1.1, 1.3, 1.6.
- **Decision:** `Effect` has an optional `id` and an optional `replaces` (an effect id on the same building). The farm upgrade is `multiply food 1.2 perPerson, replaces "farm.perPerson"`, so the ticket 02 example (1.1 x 1.2 x 1.2 = 1.584) holds. Same for mill, quarry and bank (sim `per_worker_add` 0.1).
- **Why:** The spec's two effect kinds cannot turn 1.1 into 1.2 on their own. Stacking a second 1.1 would give 1.21, not the sim's 1.2.
- **Change:** drop `replaces` and edit the amounts in `game-data.json` if stacking is wanted.

### `type` effect scope
- **Task:** 1.6.
- **Decision:** A `type` effect applies to every open copy of the building type. It counts once per copy, and once per source (the base list, or an upgrade node held by any open copy). No MVP row uses it. `neighbors` is parsed and ignored.
- **Why:** The spec names the scope but not the counting rule.
- **Change:** `EffectsEngine.effects(of:def:among:)`.

### Capacity for per-person effects
- **Task:** 1.6.
- **Decision:** capacity = `workerCapacity` + the sum of that building's `capacity` add effects (self scope, not per person). Persons counted = `min(stationed, capacity)`.
- **Why:** R6.3 and R5.4 (an upgrade may raise capacity) need one rule.
- **Change:** `EffectsEngine.applied`.

### Data file layout choices
- **Task:** 1.1.
- **Decision:**
  - `resources.<id>` is `{source, goal, base}`. Goal is `"health"` or a number (gold: 10000).
  - Hall upgrade nodes are `hall.2` to `hall.5`. Hall level = 1 + opened Hall nodes. Hall level 2+ nodes each add +1 `people`. Hall base effects: `people` +1, `constructionWorkers` +1.
  - Hall node `requiredBuildings` follow the sim (`hall.requires`): level 2 needs house + farm, 3 needs mill + quarry, 4 needs board, 5 needs market + bank. The sim does not require the Workshop.
  - Hall `baseCost` is the sim's scaffold-alternative cost (wood 15, gold 50). The default start does not charge it.
  - Records: unlock 5, 2x2, placeholder cost wood 90, stone 20, gold 100, `featureId` `records`. Board and Marketplace get `featureId` `missionBoard` and `marketplace`.
  - `art` is `{piecesPerTileSide: 2, parts: [], stages: [[],[],[],[]]}`. `parts` lists the ids a stage may use. A stage naming an undeclared part fails the load (`unknownStagePart`). Task 6.5 adds the parts-limit check later.
  - `hooks.<name>` is `{on: false, note}`. Six hooks: `foodPenalty`, `neighborBonuses`, `typedInFilter`, `ringOverflow`, `alternativeFillRules`, `minimalPayoutForm`.
  - `onboarding.hallStarts` holds `done` (default) and `scaffold`. The `placeHall` step picks one with `hallStart`. The `start` step has the wallet (wood 30, gold 100), people 1, cap 1, `retroactiveDays` 1.
  - Badge `opens` values: `open`, `workers`, `people`. Hint targets: `header.resources`, `building.rings`, `building.badge`, `building.readyBadge`, `header.food`. Hint text is from `17-hints.html`.
- **Why:** The spec gave sections but not every field name.
- **Change:** edit `game-data.json`. `GameData.validate()` says what broke.

### Load checks added
- **Task:** 1.4.
- **Decision:** Besides the spec's checks, the loader also rejects: duplicate building ids, missing resource rows, a missing Hall, Hall nodes not named `hall.2..N` in order, footprints under 1, stage count not 4, unknown hint triggers, unknown `hallStart`, and `replaces` naming a missing effect. Known badge ids are `ready`, `needsWorkers`, `needsFood`. Known hint triggers are the five from R23.
- **Why:** Cheap, and each one catches a data typo.
- **Change:** `Data/GameData+Loading.swift`.

### Core types that arrived earlier than their task
- **Task:** 1.6, 1.8.
- **Decision:** `PlacedBuilding`, `Scaffold` and `CityState` landed in the 1.8 commit, before 1.6 (effects) needs them. `StateChange` gained a `ready(id)` case. Design section 3 lists none, but section 5 needs a logged ready step. `upgradeStarted` carries the cost so a replayed scaffold has one. `apply` ignores a change for a missing id. `Scaffold.ready` is only read for upgrades; a new building uses `status == .ready`. `CityState.hallLevel` is 0 with no Hall, else 1 + opened Hall nodes. The Hall id is `GameData.hallID` (`"hall"`).
- **Why:** Order of work, and a replay must never trap.
- **Change:** `Game/CityState*.swift`, `Game/StateChange.swift`.

### Grid
- **Task:** 1.7.
- **Decision:** `Grid` is a stateless enum. Hall level below 1 uses level 1 bounds (the first Hall must be placeable). A building cell set is `anchor + (0..<w, 0..<h)` after rotation, with the anchor as the lowest corner. `Grid` takes the new `GridRules` (data `grid`).
- **Why:** Matches R9 and D3.
- **Change:** `Game/Grid.swift`.

### Tests that were not written in this stack
- **Task:** 1.1 to 1.8.
- **Decision:** No `StateLog` or store protocol (2.5). `PlacementError` is unchanged (2.1). No people pool (2.4).
- **Why:** Out of scope for phases 0 and 1.
- **Change:** n/a.

## 2026-11-30, stack 2

### PlacementError replaced, not just extended
- **Task:** 2.1, 2.3.
- **Decision:** The old cases `tileOccupied` and `insufficientResources` became `overlap` and `notEnoughResources` (nothing else used them). New cases cover upgrades, edits and workers: `notFound`, `locked(level:)`, `hallLimit`, `needsBuildings([id])`, `upgradeInProgress`, `upgradeUnavailable`, `noNextUpgrade`, `hallNotDeletable`, `wrongStatus`, `noWorkersFree`, `workerLimit`.
- **Why:** One typed error for every construction action, as D5 says.
- **Change:** `Game/PlacementError.swift`.

### Placement check order and the Hall
- **Task:** 2.1.
- **Decision:** Order is hall limit or locked, bounds, overlap, resources. The Hall ignores the unlock level (a city with no Hall has level 0). Bounds use `max(1, hallLevel)`. A move or turn passes `ignoring: id` and skips lock and cost checks. A Hall upgrade needs each required building to be `open`, not just placed.
- **Why:** The first Hall must be placeable on an empty city. "Owns" is read as "has opened".
- **Change:** `Game/Placement.swift`.

### Upgrade chain order
- **Task:** 2.1.
- **Decision:** With no node id given, the next upgrade is the first node in the list that is not owned. `needs` must all be owned. `blocks` works both ways (an owned node blocking this one, or this one blocking an owned one).
- **Why:** Levels are a chain in data order.
- **Change:** `Placement.nextUpgrade`, `checkUpgrade`.

### Refund and costPaid
- **Task:** 2.3.
- **Decision:** A new building's `costPaid` equals its scaffold cost from placement. An opened upgrade adds its cost to `costPaid`. Delete refunds `costPaid` plus an upgrade scaffold in progress. Cancel refunds `scaffold.cost`. A ready new building keeps its scaffold (full bars) until opened, so cancel and delete both refund in full.
- **Why:** Keeps one rule, with no double refund.
- **Change:** `Game/ConstructionEngine.swift`.

### People total keeps the base person
- **Task:** 2.4.
- **Decision:** Total people = 1 + the sum of `people` effects of open buildings. The base 1 is not removed once the Hall opens (the sim starts at 1 and adds). The construction cap is 1 until a Hall is open, then the sum of `constructionWorkers` effects. Effective workers = `min(cap, total)`.
- **Why:** Design 3 says "base of 1 until the Hall is opened", which reads either way. The sim and the first-run text ("1 person, cap 1 until the Hall opens") fit a permanent base.
- **Change:** `Game/People.swift`.

### Shrink order
- **Task:** 2.4.
- **Decision:** When people drop below the assigned count, the last buildings in the list lose people first, workers before stationed. Then workers over the cap are trimmed the same way. The state keeps no assignment times, so "most recently placed" is list order.
- **Why:** Matches R7.8 closely without adding a timestamp.
- **Change:** `People.shrinkChanges`.

### Earning details the spec leaves open
- **Task:** 2.6.
- **Decision:**
  - `SyncInput` has an extra `lastSyncAt` (used for the no-sample price time, falls back to `now`).
  - `SyncResult` carries the new state, paid progress, payout, per-building bar fills, ready ids, the `.ready` changes to log, and which resources hit the cap.
  - Ready is detected after fills: all bars at cost and the cost not empty. A zero-cost scaffold never auto-readies.
  - With the typed-in filter on, flagged samples are dropped before the split. If all are flagged, nothing is paid and the progress is still marked paid.
  - Overflow on: progress = cap + (min(raw, maxRaw) - cap) x rate.
  - A scaffold in the old state that is gone or ready now gets no fill.
- **Why:** Needed to write the engine.
- **Change:** `Earning/EarningEngine.swift`.

### Days
- **Task:** 2.8.
- **Decision:** `Days.prepare` keeps readings inside the catch-up window, sorts oldest first, swaps in the first-seen goal per source and day, and (given `retroactiveDays`) marks earlier days paid at `min(total/goal, cap)` with no credit. Goals and paid progress live in one `PaidProgress` value, which Persistence stores. The retroactive window counts today as day 1.
- **Why:** One saved value covers both R2.4 and R16.5.
- **Change:** `Earning/Days.swift`, `Earning/PaidProgress.swift`.

### Food
- **Task:** 2.9.
- **Decision:** Need per interval = (working people x rate + free people x free rate) x `foodDrain` multiplier x interval / 1440. Working = stationed + construction workers. `foodDrain` is a multiplier effect (0.9 = 10% slower). A short interval eats what is left, starts the grace day if none runs, and a full interval ends it. After the grace day the penalty hook only sets `penaltyDue` when it is on. Nothing is ever applied. A gap is cut to the last 7 days of intervals; `lastFoodAt` still jumps to the last whole interval. Every missed interval uses today's people and buildings.
- **Why:** The penalty is undecided. Replaying the log for people is not needed yet.
- **Change:** `Earning/FoodService.swift` (the shortcut is noted in the file).

### Badges, hints, onboarding
- **Task:** 2.10.
- **Decision:** `needsFood` shows on open buildings with people stationed while food is short (the caller passes `hungry`). `needsWorkers` shows on any unfinished scaffold with 0 workers, upgrades too. `ready` shows for a ready building or a ready upgrade. `HintState` (seen set + tips on) is Codable and has `gotIt`, `turnTipsOff`, `setTips`, `showAllAgain`. `OnboardingState` waits on a step's `after` event. `Onboarding.confirmHall` builds the first city from the script: `done` places a free ready Hall, `scaffold` pays for it and auto-assigns workers.
- **Why:** The spec names the rules, not the shapes.
- **Change:** `Rules/Rules.swift`.

### Persistence shape
- **Task:** 3.1, 3.2.
- **Decision:**
  - `CitySnapshot` holds schema version, `CityState`, tracking start, last sync and `FoodState`.
  - Wallet is four `Decimal` columns. Cost paid, upgrades owned, scaffold and log payloads are JSON `Data`. Buildings have an `order` column to keep list order.
  - Each controller call uses its own `ModelContext`, so nothing is `@MainActor`. The controller is `Sendable` and conforms to `StateLogStore`.
  - Paid progress is one row per source and day, with optional paid and optional goal.
  - Seen hints, the tips switch and feature data have their own rows.
- **Why:** The `StateLogStore` protocol is not main-actor, and one saved value per concern is easy to test.
- **Change:** `SlimCityPersistence/Sources/...`.

### Wipe on schema change
- **Task:** 3.3.
- **Decision:** `init` calls `wipeIfSchemaChanged(expected:)` with the data file's `schemaVersion`. A store with no city is left alone. On disk, if the store cannot open at all (a pre-MVP save), the store files are deleted and it is created again. That recovery path is not tested (it needs an old on-disk store).
- **Why:** R16.9: nothing old is kept.
- **Change:** `PersistenceController.init`.

### Old persistence removed
- **Task:** 3.4.
- **Decision:** `GameSnapshot`, `StoredLedgerEntry`, `saveGameState`, `loadGameState`, `upsertLedgerEntry`, `loadLedgerEntries` and their tests are gone in the same commit that adds the new code. Persistence has its own `scripts/test.sh`, a copy of Core's.
- **Why:** The package cannot compile half old, half new.
- **Change:** n/a.

## 2026-11-30, stack 3

### Where the new app logic lives
- **Task:** 4.1 to 4.7, 5.1, 5.2.
- **Decision:** All pure app logic is plain Swift files under `SlimCity/SlimCity/` (Health, Sync, Notifications, Router, ViewModel, Debug), also symlinked into `SlimCityAppLogic` so `swift test` can run them. `SlimCityAppLogic` now depends on Core and Persistence. HealthKit and UserNotifications code stays out of the harness. The Xcode project uses synchronized folders, so new files needed no `.pbxproj` edit.
- **Why:** The existing seam from earlier slices; the project file stays untouched (no signing edits).
- **Change:** n/a.

### Health reads become `HealthDay`
- **Task:** 4.1, 4.3.
- **Decision:** `HealthDataProviding` now returns one `HealthDay` per local day (ring totals and goals, steps, samples with start, end and typed-in flag) and takes an `onWake` observer. `SyncInputAdapter` (pure) maps days to Core `SourceReading`s using the data file's source and goal rules: Health goals for move, exercise and stand, the fixed 10000 for steps. Stand samples are one `1` per hour with a `stood` value. Samples go to the day of their start time.
- **Why:** Matches D9 and keeps the HealthKit-only code thin.
- **Change:** `Health/*.swift`.

### Blocked detection
- **Task:** 4.7.
- **Decision:** HealthKit cannot say whether read access was given. `authorizationStatus` returns `.authorized` once the ask was made (via `statusForAuthorizationRequest`). `HealthAccessCheck.isBlocked` is true when Health is unavailable, or when the ask was made and every day in the window is completely empty (no totals, no goals, no samples). A day with only goals counts as data. Not asked yet is never blocked. The coordinator returns `.blocked` and the view model presents `.blocked`. A later good sync clears it. The app re-checks on every foreground (scene phase).
- **Why:** R17.1 says to treat "no data after the ask" as blocked.
- **Change:** `Health/SyncInputAdapter.swift`.

### Live sync coordinator
- **Task:** 4.4.
- **Decision:** `LiveSyncCoordinator` is `@MainActor`. It reads Health first, then, with no suspension point left, loads city, paid progress and log, runs `Days.prepare` and `EarningEngine.apply`, walks food, appends the `ready` changes to the log, saves city and paid progress, and prunes the log to the retention window. A first sync (no `lastSyncAt`) passes the onboarding script's `retroactiveDays`. No-sample progress is priced at `lastSyncAt`, else the tracking start. The food walk starts at `trackingStartedAt`. It returns `noCity`, `blocked`, `failed` or `synced(report)`.
- **Why:** Nothing else can change the city between load and save; priced-by-start-time needs the log.
- **Change:** `Sync/LiveSyncCoordinator.swift`.

### Core got two public initializers
- **Task:** 4.4.
- **Decision:** `SyncResult` and `FoodReport` got public initializers so the app-layer tests and view model can build them. No behavior change. Core still has 180 passing tests.
- **Why:** The memberwise inits were internal.
- **Change:** `Earning/EarningEngine.swift`, `Earning/FoodService.swift`.

### Notifications
- **Task:** 4.5.
- **Decision:** The send rule is a pure `NotificationLimiter` (per kind per day, none while the app is active, limit from `hud.notificationsPerDay`), saved as JSON in `UserDefaults`. `NotificationPlanner` turns a sync into `buildReady` and `foodShort`. `UserNotificationService` never asks permission by itself and sends nothing until allowed. The ask is a drawer route after the first scaffold, answered once; "answered" is a `UserDefaults` flag.
- **Why:** R16.8, R26: one ask, no second prompt.
- **Change:** `Notifications/*.swift`.

### Debug tools and the fake feed
- **Task:** 4.6.
- **Decision:** DEBUG builds get a `FakeHealthProvider` and a switch to use it instead of Health. "Fake progress" adds a percentage of every ring to today with samples stamped now, then the normal sync pays it. Add resources, reset all (wipes the store, log, paid progress, hints) and reset seen hints are view-model intents. Nothing edits paid progress directly. The panel is a bare form; layout is stack-4 work.
- **Why:** R29, R17.4.
- **Change:** `Debug/*.swift`, `ViewModel/CityViewModel.swift`.

### Router and view model shape
- **Task:** 5.1, 5.2.
- **Decision:** `Route` follows D9 exactly, plus `SheetPart` (`open`, `workers`, `people`, `upgrade`, matching the badge `opens` values), `DrawerContent.notificationAsk`, and an empty `FullScreenRoute`. The blocked route cannot be replaced or dismissed except by `dismissBlocked`. The view model owns the router's callers: preview with validity, tap-a-cell to move it (no dragging), rotate, confirm, cancel; edit mode for one building with every other locked; delete needs `requestDelete` then `confirmDelete`; sheet intents for workers, stationed people, upgrade, cancel and open; sync handling; collected payload; hint queue; header and carousel models. Every change returned by an engine is logged with the current time and saved.
- **Why:** Spec D9, R9, R10.
- **Change:** `Router/Router.swift`, `ViewModel/CityViewModel.swift`.

### First Hall flow
- **Task:** 5.2.
- **Decision:** On an empty city the Hall preview is free (the check uses a probe wallet) and confirming it runs `Onboarding.confirmHall`. The tracking start is the confirm time. The first-run intro and the Health ask screens are not built (stack 4, task 5.11). For now `AppContainer.onForeground` asks for Health access if it has not been asked, with no intro text.
- **Why:** 5.11 owns the first-run screens.
- **Change:** `AppContainer.swift`.

### Grid mapper and scene
- **Task:** fixes so the app compiles.
- **Decision:** `IsometricGridMapper` takes Core `GridBounds` (centered cells, negative allowed) and can place a whole footprint. The scene draws the ground for the current Hall level, rebuilds it when the level grows, draws buildings as footprint-sized boxes (or their USDZ), turns them by rotation, and highlights the preview or the edited footprint green or red. No stages, rings or badges (5.9, 6.1).
- **Why:** The old mapper assumed a 0-based grid.
- **Change:** `Render/*.swift`.

### Watch relay keeps its own ledger types
- **Task:** fixes so the app compiles.
- **Decision:** `HealthMetrics` and `DailyLedgerEntry` (and a small `LedgerStore` protocol on the phone side) now live in `LegacyLedgerTypes.swift` in the phone and watch targets, so the watch relay files keep compiling. `WatchHealthPayload` keeps its old field names on the wire and maps wood to its old `walletMaterial` field. The watch face says "Wood". None of this is wired to the new sync, and the watch is still not embedded in the iOS app.
- **Why:** The brief said to leave these files and not re-add the embed.
- **Change:** `Connectivity/LegacyLedgerTypes.swift` (both targets).

### Entitlement
- **Task:** 4.2.
- **Decision:** Added `com.apple.developer.healthkit.background-delivery` to `SlimCity/SlimCity.entitlements`. Signing settings, the bundle id and the watch embed were not touched. The device build signed and installed with it.
- **Why:** R27.3.
- **Change:** n/a.

## 2026-11-30, stack 4

### No styling
- **Task:** 5.3 to 5.12.
- **Decision:** Every view uses system controls, system symbols, `.ultraThinMaterial` backgrounds and default fonts. The only color choices are semantic: red for food at or below 0, the data-named cap color, red for an unaffordable cost. No custom art, spacing system or theme. Each slot is its own small view in `SlimCity/SlimCity/Views/`, so the owner can restyle one at a time.
- **Why:** The spec and steering say the owner styles by hand.
- **Change:** `Views/*.swift`, `CityScreen.swift`, `RouteHost.swift`.

### "x collected today"
- **Task:** 5.4.
- **Decision:** The popover's "x collected today" is what syncs paid for that resource today, saved in `UserDefaults` as `CollectedToday` (day plus amounts), so it survives a relaunch and resets on a new day. "y% remaining" is `(cap - today's progress) / cap`, cut off. At the cap it reads "Daily max reached" with no base-rate line. The retroactive first payout counts as collected.
- **Why:** Paid progress is a ring fraction, not resource units, and the log keeps no payouts.
- **Change:** `ViewModel/PresentationModels.swift`, `CityViewModel.noteCollected`.

### People popover numbers
- **Task:** 5.4.
- **Decision:** Working = stationed plus construction workers. Food per person per interval is rate x drain x interval minutes / 1440, multiplied before dividing so fractions stay exact. "Build a house for more people" shows when nobody is free.
- **Why:** R18.5.
- **Change:** `PeoplePopover.make`.

### Minimal payout form
- **Task:** 5.5.
- **Decision:** `hud.payoutForm` equal to `"minimal"` skips the modal. The header shows a "+N" beside each gained resource. Syncs landing within 30 seconds merge into one (a code constant, not data). The view clears it after 3 seconds. Any other value shows the modal.
- **Why:** R19.3 says the option is data; the merge window was not specified.
- **Change:** `CityViewModel.mergeFloating`.

### Carousel and sheet are not iOS sheets
- **Task:** 5.6, 5.8.
- **Decision:** The build carousel replaces the footer at the bottom of the city (not a sheet). The building sheet, Settings and the notification drawer are one SwiftUI `.sheet` switched on the router. Popovers hang off the header numbers. The collected modal, dialog box, intro and blocked screen are overlays above the city. The blocked overlay cannot be swiped away.
- **Why:** Matches R21.1, R24.1, D9 slots.
- **Change:** `RouteHost.swift`.

### Controls and badges sit on the building
- **Task:** 5.7, 5.9.
- **Decision:** Placement controls (Rotate, Confirm, Cancel) and edit controls (Rotate, Done, Delete) float at the projected footprint center, lifted above it. `CameraRig.screenPoint` is the inverse of `groundPoint` and is unit tested. Delete shows "Delete?" with a second press. The first Hall has no Cancel. Badges, one ring per cost resource, and one head per worker float above each building and follow pan and zoom. A badge tap opens the sheet at its `opens` part. Buildings other than the edited one fade and their badges are disabled during edit.
- **Why:** R10.4, R20.7. 3D controls on the building, not a footer.
- **Change:** `Views/SceneOverlays.swift`, `Render/CameraRig.swift`.

### Footer Edit picks a building
- **Task:** 5.7.
- **Decision:** Footer Edit starts a pick mode ("Tap a building to edit"). The next tapped building enters edit mode. A tap on empty ground, or Cancel, leaves the pick. The sheet's Edit button enters edit mode directly. Both end in the same state.
- **Why:** R10.1 wants two entry points, one at a time.
- **Change:** `CityViewModel.beginEditPicking`.

### Upgrade menu
- **Task:** 5.8.
- **Decision:** The Upgrade button expands a list of every upgrade not yet owned, each with cost, effects and, when blocked, the reason (needs buildings, upgrade running and so on). Only an available choice can be tapped. Real menu content beyond data is the later ticket.
- **Why:** R22.4, R22.6.
- **Change:** `CityViewModel.upgradeChoices`, `Views/BuildingSheetView.swift`.

### Work left needs a goal
- **Task:** 5.8.
- **Decision:** Real-life work left needs today's goal for the source. It uses the goal fixed by the latest sync, else the fixed goal in data (steps). With neither, and workers present, the sheet says "Work left: unknown". With 0 workers it says "No workers". It never shows an effort number.
- **Why:** R12.10; the goal is only known after a sync.
- **Change:** `CityViewModel.workLeft`, `WorkLeftText`.

### Hints
- **Task:** 5.10.
- **Decision:** A hint shows in the dialog box at the bottom of the screen, with a pulsing outline on the view that registered its id with `.hintTarget`. Registered ids: `header.resources`, `header.food`, `building.rings` (first scaffold), `building.badge` (needs workers), `building.readyBadge`. Hints queue behind any open presentation and show one at a time. A test checks every `target` in the data file is one of these ids. Settings holds only "Show tips" and "Show all tips again". The reusable `DialogBox` takes text, an optional portrait and a tap to continue; hint mode adds "Got it" and "Don't show tips". `BottomDrawer` takes any content and rises to half or two thirds.
- **Why:** R23, R24.5.
- **Change:** `Views/OverlayViews.swift`, `Views/HintTargets.swift`.

### First run
- **Task:** 5.11.
- **Decision:** The intro is the script's first step, once per install (a `UserDefaults` flag survives a wiped save). The button runs the Health ask (skipped when the system already has an answer), then the ghost Hall appears; Confirm places it per the script's Hall start and runs a sync, which pays today so far. The notification ask stays a drawer after the first scaffold. A player with a saved city skips all of it. Debug reset brings the intro back. `AppContainer` no longer asks for Health on launch, except for a saved city that was never asked.
- **Why:** R16.
- **Change:** `CityViewModel.firstRunPhase`, `AppContainer.askForHealthAccess`.

### Wired sync
- **Task:** 5.12.
- **Decision:** Nothing new in the sync path. `CityViewModel.handle` already feeds the wallet, badges, hints, modal and notification kinds. Tests cover it with hand-built reports.
- **Why:** Done in stack 3.
- **Change:** n/a.

## 2026-11-30, stack 5

### Stage models are written as USD text, not through SceneKit
- **Task:** 6.2.
- **Decision:** `scripts/build_building.py` writes the USD itself (one `Xform` per stage, one `Mesh` each, one shared `UsdPreviewSurface` material with `colormap.png`) and packs it as an aligned, uncompressed USDZ with the main layer converted to binary `usdc` by `usdcat`. `scripts/obj_to_usdz.swift` stays for the old one-tile house and for debugging.
- **Why:** The planned route (OBJ, then `obj_to_usdz.swift`) was tried first. SceneKit's OBJ importer merged all four `stageN` objects into one mesh named `stage1_colormap`, so the node names the renderer needs were lost (checked with `scripts/inspect_usdz.swift`). The USD route keeps `stage1`..`stage4` (checked the same way, plus `usdchecker` passes on all five models). No Blender, trimesh or numpy was available, and none was needed.
- **Change:** `scripts/build_building.py`. Text-only USDZ (no `usdcat`) is the automatic fallback and is about 5 times bigger.

### Layouts are generated, then plain data
- **Task:** 6.2 to 6.4.
- **Decision:** `scripts/gen_layouts.py` writes `art/layouts/<id>.json` (parts with piece, turn, scale, position; four stage lists). The JSON is committed, so a layout can be edited by hand and rebuilt without the generator. Hall, House, Farm, Lumber mill and Quarry have layouts at 2 pieces per tile side. Every stage lists 8 to 38 parts, under the limit of 40. Walls and roofs are scaled to the cell; roofs and base planks cover 2x2 cells each, which is what keeps a 3x3 Hall under 40 parts. Stage 1 is a base plus poles, stage 2 adds the walls, stage 3 adds the first roofs, stage 4 is finished.
- **Why:** The spec asks for a script that builds from a layout in data (R25.8).
- **Change:** Edit a layout, then `python3 scripts/build_building.py <id> --install --update-data`.

### Stage thresholds
- **Task:** 6.1.
- **Decision:** Stage k shows once build progress reaches k x 25% (25% = stage 1, 50% = stage 2, 75% = stage 3, 100% = stage 4). Below 25% the shared scaffold shows, even for a model with stage parts. A ready or open building, including one with an upgrade running, shows stage 4. A building with no stage parts uses the shared scaffold while building and its box when done.
- **Why:** R25.1 names the four percentages. The first 25% needed a look.
- **Change:** `ArtPlan.visual` in `ViewModel/PresentationModels.swift`.

### Shared scaffold
- **Task:** 6.1.
- **Decision:** A pad, four corner poles and 1 to 3 plank rails, built from boxes by code from the footprint, tinted brown to green by progress. No texture.
- **Why:** R25.3, "plain" on purpose.
- **Change:** `Render/SharedScaffold.swift`.

### Parts limit check
- **Task:** 6.5.
- **Decision:** `GameData.validate` fails with `tooManyStageParts(building, stage, count, limit)` when a stage lists more parts than `art.partsLimit` (40). `build_building.py` refuses the same case before it writes anything.
- **Why:** R25.6, D2.
- **Change:** `Data/GameData+Loading.swift`.

### Frame-rate test
- **Task:** 6.6.
- **Decision:** DEBUG builds can load a 30-building scene (1 Hall, 8 houses, 7 farms, 7 lumber mills, 7 quarries, packed on the level 5 grid, every fifth finished and the rest scaffolds at about 10, 35, 60 and 85%) that is never saved or logged. A display-link meter measures 10 seconds after a 5 second settle and prints one `STRESS_RESULT` line (average fps, worst 1% fps, frames, device, iOS, pieces per tile side, most parts per stage). It runs from the debug panel or by launching with `-slimcityStress`. A run with fewer than 200 frames prints `STRESS_INVALID_SCREEN_OFF` instead, because a dark screen stops the display link.
- **Why:** R25.9 says not to claim a number that was not measured. A first device run printed 9 frames in 10 seconds (the screen was off), so that reading was thrown away. It is NOT in the report as a result.
- **Change:** `Debug/FrameRateMeter.swift`, `AppContainer.runStressTest`.

### Steering file
- **Task:** 7.1.
- **Decision:** Rewritten to the list in design section 13, SceneKit changed to RealityKit (including the look-at note), the build and art scripts added, and a line that UI work is slots only.
- **Why:** D13, D15 item 21.
- **Change:** `.kiro/steering/slim-city-constraints.md`.

### Hooks check
- **Task:** 7.2.
- **Decision:** `HooksTests` lists the six hooks (all false, one-line notes) and covers `alternativeFillRules` and `neighborBonuses`. The other four were already proven in earlier suites; the table in the test file's header names where.
- **Why:** R30.
- **Change:** `HooksTests.swift`.

### Tuning (7.5)
- **Task:** 7.5.
- **Decision:** No numbers were changed. There is no play-test evidence. `scripts/check_data_vs_sim.py` shows game-data.json agrees with the economy sim on every number it carries (bases, cap, overflow, assemble, curve, worker limit, food rate, building and upgrade costs, unlock levels, capacities, Hall costs and requirements). Records, the Workshop upgrade numbers and the hooks are not in the sim.
- **Why:** The brief: tune only with sim evidence.
- **Change:** n/a.

### Header text size
- **Task:** found in the simulator.
- **Decision:** The header text is `footnote` size with one line and a minimum scale so four 3-digit resources, people and two icons fit on one row. The stress scene showed the numbers wrapping to three lines at the earlier size.
- **Why:** A fit problem, not a style choice. The owner restyles it.
- **Change:** `Views/HeaderView.swift`.

---

## Open for owner review

These are choices the spec left open or that I made a call on. Each can be changed later. The ones marked (R) change what a player sees.

1. **People (R).** Total people = 1 + effects, so the base person stays after the Hall opens (stack 2). The spec text reads two ways.
2. **Upgrades replace multipliers.** `Effect.replaces` lets the farm upgrade turn x1.1 per person into x1.2 (stack 1). The other way is a second x1.1, which gives x1.21.
3. **Hall requirements.** Taken from the sim: house + farm, then mill + quarry, then board, then market + bank. The Workshop is not required (stack 1).
4. **Food (R).** Missed intervals use today's people and buildings, not the log. `foodDrain` is a multiplier. The penalty hook only flags (stack 2).
5. **Retroactive first payout** pays today only, priced at the state at placement (stack 2/3).
6. **Stage look (R).** Stage k at k x 25%, shared scaffold below 25%, stage 4 for finished (stack 5). The layouts and models were generated and never looked at on a device. Layout quality is a guess.
7. **Parts limit and detail.** Limit stays 40, pieces per tile side stays 2. The Hall uses 36 parts only because roofs and base planks cover 2x2 cells. Raising detail needs a measured frame rate first (6.6 is not measured).
8. **Delete during edit (R).** A second press of "Delete?" (open question 15, "double dare").
9. **Footer Edit (R).** Enters a pick mode: tap the building to edit. The sheet's Edit button goes straight in (stack 4).
10. **Minimal payout form.** Syncs within 30 seconds merge; shown 3 seconds. Both are code constants (stack 4).
11. **"x collected today"** is saved in UserDefaults, not in the database (stack 4). It could move into the city snapshot.
12. **First run (R).** Intro once per install, then the Health ask, then the ghost Hall. The Health ask is skipped if the system already answered. "Blocked" means an empty read after the ask (stack 3/4).
13. **Watch.** The relay files keep their own copy of the removed ledger types and are not wired to the new sync. The watch is still not embedded (stack 3).
14. **Settings** holds only the two tips controls; the debug panel is separate (stack 4).
15. **Notification permission** is asked once from the drawer after the first scaffold. The per-day limit lives in UserDefaults (stack 3).
16. **Shared scaffold** is boxes by code, no art direction (stack 5).
17. **Debug stress scene** needs the phone awake and unlocked. The 6.6 number is not measured yet (stack 5).
18. **Core API names I added** the spec did not list: `StateChange.ready`, `Effect.id` and `replaces`, `PaidProgress`, `FoodState`, `Days`, `Onboarding.confirmHall`, `SyncResult` and `FoodReport` public initializers.
19. **Spec questions still open** in design section 15 (numbers 2 and 6 to 21) are untouched except 21 (steering file, done) and 20 (frame rate, not measured).

## Feedback 1

Branch `proto/6-feedback-1`, from `proto/5-art-wrapup`. Owner feedback items 1 to 7.

1. **Default workers = 2 (data).** The Hall's `constructionWorkers` effect went from 1 to 2 in `game-data.json`, and the `start` step's informational `constructionCap` to 2. People stay at 2 after the Hall (base 1 + Hall 1), so both people can build at once. The `scaffold` Hall start (not the default) still auto-assigns 1 worker, because the cap is 1 before a Hall is open. Tests changed from cap 1 to 2 (Hall) and 3 (Hall + Workshop).
2. **Resource names.** `resources.<id>.displayName` is data. The popover, collected modal and header accessibility label use it. The popover now names the resource and its ring.
3. **Icons.** The Kenney "UI Pack" from kenney.nl is not in the repo and kenney.nl returned 403. The CC0 Kenney packs mirrored on opengameart.org were checked: the old UI Pack has no resource icons. **Board Game Icons 1.1** (Kenney, CC0) has them, so it is used: food = `resource_wheat`, wood = `resource_wood`, stone = `resource_iron` (no rock icon; ore is the closest), gold = `dollar`. They are template images (tinted by the foreground color), 128 px, in the asset catalog as `res_food`, `res_wood`, `res_stone`, `res_gold`. The name is `resources.<id>.icon` in data. License text is in `docs/prototype/kenney-board-game-icons-LICENSE.txt` (CC0, no attribution required). Swap to the exact UI-pack art by replacing the four PNGs. Decision for owner: the stone icon is iron ore, not a rock.
4. **Upgrade UI.** `UpgradeNode.displayName` is data ("Village Hall Lv 2", "Farm Lv 2"; non-Hall level = chain index + 1). The menu lists effects, "Unlocks: ..." (buildings whose `unlockLevel` equals the new Hall level), "Build area: N x N (now M x M)" from `grid`, and "Needs: ..." (required buildings by display name). Only the Hall unlocks buildings or area, so non-Hall upgrades list effects only.
5. **Daily summary.** A "Daily summary" button sits in the footer next to Build and Edit and opens a sheet (new route `.dailySummary`). Four rows: ring (Move, Exercise, Stand) or Steps for gold, the resource it feeds, percent of the daily max, collected today. Steps is shown as a fourth source because gold is fed by it. The same ring text is the second line of the resource popover. The daily max is shown as a percent of the ring goal (`earning.cap`, 150%), not as an amount, since amounts depend on effects.
6. **Daily limit bug.** Root cause: `EarningEngine` set `capReached` for any reading at or above the cap, and the input holds up to 7 catch-up days. One earlier day at 150% marked today's resource as at the daily max, and every sync re-marked it. Fix: only the newest day in the input counts. The header already used today's paid progress, so only the collected modal was wrong.
7. **Sync clarity.** Gaps fixed in the background path: (a) the observer was only registered from a view's `.task`, so a background launch with no window never registered it; the container is now built in `App.init` and observing starts there; (b) the observer reported the wake as handled before the sync ran, so iOS could suspend the app mid-sync; it now waits for the sync; (c) one failing type stopped the others; each type is now registered on its own and the first error is thrown; (d) a failed start (not authorized yet) left `observing` true, so it never retried; it now retries on the next foreground; (e) `appIsActive` started true, which blocked notifications on a background wake; it now starts false. The stale note shows when the last sync is older than `hud.staleSyncMinutes` (180) or none yet, text in `hud.staleNote`. Both are data. Background wake itself cannot be verified headlessly.

## Stockpile construction

Spec: `.kiro/specs/stockpile-construction/`. Branch chain `proto/7a` to `7g`, base `proto/6-feedback-1`. Owner rules R1 to R13 (summary):

- R1 Placing is free. At most `maxOpenScaffolds` (3) scaffolds open; ready ones do not count.
- R2 Two sources of progress only: earned (from workouts) and pull (from stock).
- R3 Earned resources go to scaffolds first, split by weight `workers + scaffoldBaseWeight`, capped by need. The rest goes to the stockpile.
- R4 One allocator (water-filling, largest remainder, `precision` places) for R3 and R6.
- R5 The stockpile is the wallet: overflow, and the pool for non-scaffold spending.
- R6 Workers pull `pullPerDay[r] / 24 * workerCurve(workers)` per hour, limited by need and stock.
- R7 Progress follows the clock; replay from `lastPullAt` to now gives the same result as live syncs. Late data applies at `from`. No-sample progress is stamped at `max(lastSyncAt, start of day)`.
- R8 Cancel refunds `gathered`. Delete of a finished building refunds `costPaid`.
- R9 `ConstructionMode` `.timed` / `.instant` (debug, not stored).
- R10 Overnight sync and a "While you were away" report.
- R11 Header rings: food = move, wood = exercise, stone = stand; gold none.
- R12 Scaffold shows per-resource bars, status line, cause log; badge `starved`.
- R13 Buildings drawn at `art.buildingScale` (0.9).

Section 8 defaults (default, owner may change):

1. Cap counts upgrades and the Hall (default, owner may change).
2. Food reserve: people eat first (default, owner may change).
3. Cancel refunds what is on the scaffold (default, owner may change).
4. Base weight 0 (default, owner may change).
5. Old saves wiped on schema bump (owner confirmed).
6. Ready still needs a tap, also in instant mode (default, owner may change).
7. `pullPerDay` starts at each resource's `base` at a 100% ring (owner confirmed). Not tuned.

### Slice a decisions

1. `schemaVersion` is now 2. The persistence wipe already keys on the data file's version, so old saves wipe with no persistence change.
2. `assemble` and the `alternativeFillRules` hook are removed. Slice c deletes the old fill path. Until then the old fill and the "work left" text use `base x curve` without the old x2 factor, so Core keeps compiling. They run half as fast; this is transitional, the app target is not rebuilt.
3. Validation adds six named errors: `invalidMaxOpenScaffolds`, `invalidScaffoldBaseWeight`, `invalidPullPerDay(resource:)`, `unknownReserveResource`, `invalidPrecision`, `invalidBuildingScale`. `pullPerDay` is keyed by resource id and must cover every resource.
4. `pullPerDay` and `buildingScale` are `Decimal`; `reserveResources` is `[String]`.
5. Hook count is five; `HooksTests` updated.

### Slice b decisions (Core construction)

1. **Allocator API.** `Allocator.split(_ amount: Decimal, among: [Item], precision: Int) -> Result`. `Item` is `(id, weight, cap)`. `Result.shares` is aligned with the input order (placement order) and `leftover` is the rest. Rounding is down to `precision` places, remainder units by largest remainder, ties by input order, never past a cap. A cap is used exactly, even with more decimals than `precision`.
2. **`pulled` and `earned` carry a `ResourceBundle`.** Design 4 says `amount`. A scaffold has several cost resources and one change per scaffold per cause is wanted (R7), so the amount is a bundle, not one number.
3. **`.ready` fills the bars.** Applying `.ready` sets `gathered = cost` (a finished scaffold is full) and, for a new building, `costPaid = cost`. This keeps instant mode, the cancel refund and the delete refund consistent. An upgrade's `costPaid` is still added at `.opened`.
4. **Delete refund.** New building in progress: `gathered`. Finished (ready or open): `costPaid` once. Upgrade in progress or ready: `costPaid + gathered`.
5. **Instant mode** places a new building as `status .ready` with a full scaffold and `costPaid = cost`; an upgrade emits `.upgradeStarted` then `.ready`. The scaffold cap and workers are ignored. The free Hall start (`ready: true`) skips the cap by checking in instant mode against its probe wallet.
6. **Scaffold count** is `Placement.openScaffolds(in:)`: scaffolds that are not ready (status `.ready` or `scaffold.ready` excluded). Hall upgrades and upgrades count.
7. **Scaffold Hall start** (onboarding `scaffold` start) now places free in `.timed` mode; the wallet is unchanged.
8. **`.timed` stays the default** for `place`, `startUpgrade`, `Placement.check` and `checkUpgrade`, so `Placement.check` in the app no longer fails on a short wallet.
9. **Persistence** got two lines (`kind` names for `.pulled` and `.earned`) only so it compiles. Storing and testing the new cases is slice d.
10. **AppLogic tests** (3) fail on the old pay-at-placement and full-refund expectations. Slice e updates the view model and those tests.

### Slice c decisions (earning and replay)

1. **`EarningEngine.apply` signature.** `apply(_ input, paid:, log:, data:) -> SyncResult`. The `state:` argument is gone (nothing reads it now). `SyncResult` is `events`, `paid`, `payout` (the sum of events, kept for the collected modal), `capReached`, `at`. `state`, `barFills`, `readyIDs` and `changes` are removed.
2. **`SyncInput.calendar`** (default `.current`) decides where a day starts, for the no-samples timestamp `max(lastSyncAt, start of reading.day)`, never later than `now`.
3. **`EarnEvent`** is `(time, resource, amount, day)`. Amounts are already priced with the effects at the event time.
4. **`ConstructionReplay.run(state, events:, food:, from:, to:, data:, mode:)`.** It takes the `FoodState` and returns `ReplayResult` (state, food, foodReport, changes, lastPullAt, earnedToStock). Food ticks, earn events and pulling share one timeline; ties are earn first, then food.
5. **Stock-limited pull is shared by rate, not by plain worker count.** The design says the allocator splits a short stock with weight = workers. A split that depends on where a segment ends breaks "one run equals eight runs" (example E). So stock running out is a breakpoint, and until then every scaffold pulls at its own rate (workers x curve). The split of a short stock is therefore proportional to `curve(workers)`, not to `workers`. The allocator is used for earned shares (R3). Say so if you want the literal worker weight.
6. **Food reserve.** The pull may take only stock above the next interval's need (`FoodService.intervalNeed`); earned food first tops the stock up to that need. Only food has a reserve amount; `reserveResources` is checked for "food".
7. **Instant mode in replay.** Earned amounts all go to the stockpile and nothing is pulled; food still ticks.
8. **Late events and ticks** (time before `from`) are applied at `from`. Events after `to` are applied at `to`. The catch-up cap on food intervals matches `FoodService.consume`.
9. **Decimal dust.** Amounts closer than 1e-20 are treated as equal (a scaffold with that little missing is full; a stock with that little free is empty). Dust is dropped from the stockpile when it runs dry, so "empty" is exactly 0 and the starved badge works. Gathered is clamped to cost.
10. **Aggregated changes** are one `.earned` and one `.pulled` per scaffold at `to` (placement order); `.ready` is stamped at the true fill time. A scaffold with an empty cost never becomes ready (as before).
11. **`FoodService.step(interval:state:food:data:)`** returns one interval's result; `consume` is a loop over it with the same results.
12. **`WorkLeft` and `RealLifeWork`** are deleted. Replacements are `ScaffoldStatus.waitingOn(scaffold, stock:)` (needed resources with no stock, only when workers > 0) and `ScaffoldStatus.etaHours(scaffold, stock:, data:)` (nil when workers = 0 or the stock cannot cover a needed resource). The ETA ignores other scaffolds drawing on the same stock (shortcut noted in code).
13. **`starved` badge.** Data row `starved` (icon `hourglass`, priority 45, opens `workers`, text "Waiting for resources."). It shows for an open scaffold with workers and a needed resource at zero stock. `BadgeEvaluator.badges(for:hungry:stock:data:)` takes an optional `stock` (nil: never starved); `all(in:)` passes the wallet. Slice f needs an `hourglass` icon and the wording review.
14. **AppLogic** no longer compiles (it uses `WorkLeft`, `SyncResult.state` and friends). Slice e fixes it.

### Slice d decisions (persistence)

1. **New saved fields.** `CitySnapshot` and `StoredCity` gain `lastPullAt: Date?`, `lastOpenedDay: DayKey?` and `todayRings: TodayRings?`. All are optional with a nil default, so old call sites still compile and a city without them loads nil.
2. **Storage shape.** `lastPullAt` is a date column. `lastOpenedDay` and `todayRings` are JSON `Data?`, like the other small nested values in `StoredCity` (the file's "promote to a column only if a query needs it" shortcut).
3. **`TodayRings` lives in Persistence** (`day`, `move`, `exercise`, `stand` fractions where 1 is a full ring, `asOf`). Design section 4 lists no Core type for it. Slice e may move it into Core if the ring model needs it there; that is a rename-level change.
4. **Wipe.** No code change was needed. The data file's `schemaVersion` was bumped to 2 in slice a, and `PersistenceController` already wipes every table when the stored city has another version (and deletes a store the schema cannot open). Tested: an old-version save and its log are discarded and a fresh city loads with nil new fields.
5. **Log storage.** The log stores a change as JSON plus a `kind` text. `pulled` and `earned` kinds were added in slice b so it compiled; this slice adds the tests (save, reload, order, replay).

### Slice e decisions (app logic)

1. **Sync order** follows design section 5: Health readings, `Days.prepare`, `EarningEngine.apply` (events), `ConstructionReplay.run` from `lastPullAt` to now (earn, pull and food together), log the replay's changes at their own times, save. The separate `FoodService.consume` call is gone. The first replay starts at `lastPullAt`, else `lastSyncAt`, else `trackingStartedAt`.
2. **Every player intent settles first.** Workers, placement and cancel can change while the app is open, and a replay must not run across such a change (R7 assumes none). So `CityViewModel` runs an empty-event replay from `lastPullAt` to now before each intent (`run` and `confirmPlacement`), saves, then acts. Without it a scaffold placed after a long idle would be paid for time before it existed. Shortcut: food eaten during a settle is not in the next sync's "food eaten" number, so the collected modal under-reports food by that amount.
3. **`SyncReport`** gains `readyIDs`, `rolledOver`, `overnight`, `todayRings`, `lastPullAt`, `lastOpenedDay` (explicit init, new fields default). `CollectedPayload` gains `scaffoldGains` (per scaffold earned and pulled) and `toStockpile`; `gained` is still what the rings earned. `CollectedPayload.isEmpty` still ignores pulls, so a pull alone shows no modal.
4. **Overnight (R10).** `rolledOver` is true on the first sync of a new local day, never on the very first sync of a save. `OvernightReport` is a Core type (`OvernightReport.make(events:replay:)`): per scaffold earned, pulled and ready time; what went to the stockpile; per-day payouts; food eaten. It is nil when nothing was gained. The view model keeps it in `overnight` until `dismissOvernight()`; showing it is slice f.
5. **Today's rings (R11).** Built from the prepared readings (the ones the engine pays on): total / goal for move, exercise, stand; 0 for a goal of 0; kept from the previous sync when Health sends nothing for today. `ResourceRingModel` (lap 1 to the goal, lap 2 from the goal to `earning.cap`, `dailyMax`, `stale`) lives in `PresentationModels.swift`; gold returns nil; rings from another day read as empty and stale.
6. **Status and causes (R12).** `ScaffoldStatusModel.line` is "Needs a worker", "Waiting on: Wood, Gold", "About N h left at this pace" (N rounded up; "Under 1 h" below one), or nil. `CauseText` lists the newest first: "+25 Wood from workouts", "20 Wood from stock"; amounts under 1 are left out. Wording is code constants, not data (slice f can move them to data).
7. **Debug instant mode (R9).** `CityViewModel.constructionMode` reads a UserDefaults flag (`slimcity.instantBuild`) in DEBUG builds only and is always `.timed` in release; `setInstantBuild(_:)` is DEBUG only. `AppContainer` copies it to `LiveSyncCoordinator.mode` before each sync. The toggle in the debug panel is slice f.
8. **Views touched only to compile:** `CityScreen` message for `.tooManyScaffolds`; the build menu no longer colors a cost red (`BuildMenuEntry.affordable` is removed); the scaffold sheet shows the plain status line and the causes where the "work left" text was. Slice f lays them out.
9. **Old tests changed:** placing a farm no longer charges; deleting a new scaffold refunds what was gathered (nothing); the scaffold Hall start leaves the wallet alone; the two "work left" tests are removed with `WorkLeftText`.

### Slice f decisions (app views)

1. **Header rings (R11).** `ResourceRingView` sits behind the food, wood and stone icons (24 pt box). Lap 1 is the outer ring, lap 2 an inner ring (inset 4 pt); both 2.5 pt thick. Colors red, green, blue (gold has none). Stale or empty numbers draw at 40% opacity. All of this is a slot for the prototype rounds. The existing stale-sync note under the header stays as it was.
2. **Overnight card (R10).** It is a section at the top of the Daily summary sheet, shown when `overnight` is set, and the sheet opens by itself on a roll-over sync. It replaces the collected modal for that sync, since it lists every gain. Closing the sheet clears `overnight`. Text comes from `OvernightView` (building name, "+N from workouts", "N from stock", "ready at HH:mm", "To the stockpile: ...", one line per day as "m/d: ...").
3. **Build menu.** No grey-out by cost. When the scaffold cap is reached (timed mode only) a line under the carousel says "Too many builds at once. Finish one first." (`CityViewModel.scaffoldCapReached`). The preview also shows it as its error, so Confirm stays off.
4. **Scaffold sheet.** Rings per cost resource with the display name, one status line, a "Latest" list of up to 5 causes, and the worker +/- as before. The cancel dialog now reads "What is on this build goes back to your stockpile." The `starved` badge uses the SF Symbol `hourglass` (no asset needed).
5. **Debug toggle.** "Instant build" in the debug panel, a new "Construction (R9)" section. It writes the debug setting only; nothing goes in the city. Debug builds only.
6. **Building scale (R13).** `BuildingEntityFactory.buildingScale` (from `art.buildingScale`) scales every building entity, the shared scaffold, and the placeholder box uniformly about the footprint center, with the pivot on the ground (the placeholder box is wrapped in a container). The placement ghost box is scaled the same. Marker height scales too. Footprints, grid math, placement rules and tap areas are untouched.
7. **Hint copy (6.5)** changed in data: `rings` and `scaffoldNoWorkers` (listed in the slice f report for review).

### Slice g decisions (scenarios, sim, verification)

1. **Economy sim.** The sim is `docs/wayfinder/prototypes/11-economy/sim.py` with `data.json`. I did not edit it. `sim_stockpile.py` is a new file beside it with the new rules (free placement, cap 3, earned-first split, hourly pull, food reserve). It reads `pullPerDay`, `maxOpenScaffolds`, `scaffoldBaseWeight` and `reserveResources` from `game-data.json`, so it follows the data. It does not tune them.
2. **Sim model choices.** Hour steps; daily ring income paid as 15 equal earn events from 06:00 to 20:00; scaffold workers assigned at day start as before; food rescue kept from the old sim; Hall bars equal the Hall cost. Hunger numbers are not comparable to the old sim (hourly eating, start food 0).
3. **Findings are reported only** in `stockpile-g.md`: wood is the bottleneck in every plan; gold, stone and (in the economy plan) food pile up; no scaffold spam; light players stall because food rescue takes the workers off scaffolds.
4. **Scenario tests** strip the gold part of the farm cost so the numbers stay simple (wood only). The real costs are covered by the earlier slices' tests.

## Debug feed fix

1. **Root cause.** `debugAdd` only added to the wallet, so scaffolds never advanced. The fake feed paid through `EarningEngine.apply`, which caps at 1.5 of a ring and records paid progress, so past the cap nothing paid.
2. **Debug income is a separate earn event.** `EarningEngine.debugEvents` (DEBUG only, Core) prices a ring fraction like real progress but skips cap and paid progress. `CityViewModel.debugEarn` runs the events through `ConstructionReplay` and logs the changes.
3. **Not persisted as events.** The replay result is logged (`earned`, `pulled`, `ready`) and saved at once, so the saved city is deterministic. Pending events are never held between launches.
4. **Fake progress no longer needs the fake feed toggle.** It is added next to whichever feed is on. The button is enabled whenever the container exists. Real feed readings still pay by difference.
5. **Excluded from** paid progress, caps, ring fractions, overnight report and the collected totals, because it never goes through `SyncResult`. On the first run (no timeline yet) and in the stress scene it credits the stockpile.

## Farm and refresh

1. **Farm fence root cause.** `gen_layouts.py` placed each fence piece as if its origin were the rail's center. A Kenney fence is a 1-tile slab on the +x edge of the piece (x 0.425..0.5), like the walls. Along the edge, positions were also shifted +0.5 (`-1 + k + 0.5` for tile centers that are already at -1, 0, 1). So rails sat 0.5 off along the edge and the outer rails ~0.46 off across it (east/north fully outside the footprint). `art.buildingScale` is not the cause: the scale pivots at the ground at the model center.
2. **Fix in the layout generator.** Fence origin = rail position minus the slab offset, with each side turned like the walls (`SIDE_TURN`). Rails now sit 1.45 from center. `scripts/check_layouts.py` fails on any wall, base, pole, roof or fence part outside its footprint, and on fence rails off the edge ring or off a tile. Decor (rocks, banners, wheel) is only reported.
3. **Other buildings.** House, hall, mill, quarry structure parts all pass. Decor hangs over on purpose or by taste: hall banners, mill watermill, quarry rocks (up to 0.27 past the footprint). Reported, not changed.
4. **Refresh icon.** Tap runs a full Health re-read now (waits for a sync already running, then reads again) and shows a spinner. The old tap only showed the age. Every sync already re-reads all days, so there is no throttle to bypass.
5. **Stale means old data, not an old read.** The note now follows the newest Health sample end time (`SyncReport.newestSampleAt`) once a read has happened this launch. Before: it followed the last read, which is always fresh while the app is open, so the note never showed. Same threshold (`staleSyncMinutes`) and same text from data. A read with no samples is stale.
6. **Not done.** No WatchConnectivity wake of the watch app (it is decoupled from the iOS app and stays so). No new HealthKit API: none asks Health to pull from the watch.

## Terrain and roads

Slice a (`terrain/a-data`).

1. **Row order.** The first line of `terrain.rows` is the lowest `GridPosition.row` (-9 on the 18x18 map). Each line runs from the lowest column. The renderer maps `row` to the world z axis (`IsometricGridMapper`), so a higher row number is further along z. The file is read in increasing row order, not as the picture on screen.
2. **Flat adds stay for now.** The spec lists "remove the three flat adds" in slice a. They stay until slice c, where the terrain add exists. Removing them earlier would change every earning test with nothing to replace the number. `terrainBonus` is stored and validated now and is not read yet.
3. **First layout.** 18x18. Forest top-left (rows -7 to -2, columns -7 to -3 and nearby), mountains top-right (rows -8 to -3, columns 1 to 6) with a spur into the start grid, fields bottom-left (rows 0 to 6), a second forest bottom-right, a mountain strip on the west edge, and one water bay on the east edge (rows -2 to 2, columns 6 to 8). Water is outside the 10x10 start grid. Every non-plains tile has a same-type edge neighbor.
4. **`GameData.terrain` and `connection` are required keys.** Building fields are optional with defaults, as the spec says.
5. **Hall spot check.** `validate()` throws `hallHasNoPlainsSpot` when no 3x3 spot in the level 1 grid is on terrain the Hall allows.
6. **Tests that assumed an 8x8 start grid** now match 10x10: out-of-bounds cases in `PlacementTests`, the edge move in `ConstructionEngineTests`, the preview cell in `AppLogicTests`, and the build-area text in `UISlotsTests`.
7. **Road in the carousel.** `road` is last in the catalog, so it is last in the build list. Its model name `road` has no asset yet, so it draws as the placeholder box.

Slice b (`terrain/b-placement`).

8. **Fields moved one column left.** The Hall preview starts at (-1, -1) and covers cells -1 to 1. With fields touching column -1, the default first Hall spot was on fields and refused. Fields now end at column -2, so the default Hall spot is plains.
9. **Tests use an all-plains map by default.** `T.data` in Core and `GameData.loadAllPlains()` in AppLogic keep the real data but swap the terrain for plains, so tests of other rules can place buildings anywhere. `T.realData` is the real layout and is used by the terrain and placement tests. `loadAllPlains()` edits the JSON text, because re-encoding `GameData` turns exact decimals into doubles.
10. **No new check order surprises.** Terrain is checked after the bounds check and before overlap, as in design 2.2. A cell outside the map counts as not allowed.

Slice c (`terrain/c-layout-effects`).

11. **Flat adds removed here.** The Farm, Lumber mill and Quarry flat adds (+10 food, +3 wood, +1.5 stone) are gone from `game-data.json`. Their terrain adds replace them (+2, +1, +0.5 per tile).
12. **`T.data` keeps the old flat adds.** Core tests of effects, earning and construction use `T.data`: real data, an all-plains map and the flat adds put back. They stay about adds and multipliers. `T.realData` is the real file. The terrain, placement and layout tests use it or a custom map. This means `T.data` is not the shipped Farm. The shipped Farm is covered in `CityLayoutTests`.
13. **`EffectsEngine` call sites.** Required `layout:` parameter as designed. Callers with `data` build the layout with `CityLayout.make`. Tests of pure adds and multipliers pass `.empty`.
14. **Connected `capacity` effects count.** `EffectsEngine.capacity` includes a connected building's connected effects, so a connected effect on `capacity` works. No building uses one yet.
15. **`matchingTiles` is filled for every building with a terrain bonus, whatever its status.** Only `open` buildings produce, as before. This lets the building card and the placement preview read a count for a scaffold.
16. **`ConnectionSummary.firstUnconnected` order** is placement order in the state's building list.
17. **AppLogic sync tests** now expect 55 food, not 60.5. Their map is all plains, so the Farm adds nothing, and they test the sync pipeline, not the Farm.

Slice d (`terrain/d-roads`).

18. **How a new building opens on its own.** `CityState.apply(.ready)` on a new building now sets status `open`, clears the scaffold and sets `costPaid` to the scaffold cost. The `.ready` change is still logged at the true fill time, so the log, the replay, the overnight report and the notification list keep working. `.opened` finds nothing to open for a new building. For an upgrade, `.ready` still sets `scaffold.ready` and waits for the tap.
19. **`BuildingStatus.ready` stays in the enum.** Nothing makes it for a new building now. It stays so a state that has it still decodes. The save schema was bumped in slice a, so no such save is expected.
20. **Hall start values.** `hallStatus` is `open` or `scaffold` (it was `ready` or `scaffold`).
21. **The open Hall now gives its person at once.** The Hall's effects (+1 person, +2 construction workers) apply from the first run, so a new game starts with 2 people (1 base + 1 Hall), not 1. Before, the Hall gave nothing until its "!" was tapped. Tests that expected 1 expect 2.
22. **The `firstReady` hint text changed** to "This build is finished. New buildings open on their own. An upgrade shows a ! to tap when it is done." The hint still raises for any finished build (it follows `readyIDs`). Wording for the owner to settle. The `ready` badge is kept: it still shows for a finished upgrade.
23. **Roads.** `instantBuild` is read in `ConstructionEngine.place` (pays from the stockpile, status `open`, no scaffold) and in `Placement.check` (the funding check is the stockpile test whatever the mode). The same price rule as every building applies, so the 20th road costs about 18.35 wood (3 x 1.1^19), the 10th about 7.07.
24. **Not done here.** The "!" tap-to-open action and badge for new buildings are still in the app layer and views (slices e and f). The `readyIDs` in `LiveSyncCoordinator` still list finished new buildings for the notification and the hint.

Slice e (`terrain/e-app-logic`).

25. **Popover wording** is the default from R8, unchanged: `x 2.25 connected bonus (2 of 3 Farms connected)`, `Not connected: Farm (x1.5 Food)`, and `(18 from terrain)` after the building bonus. Plurals add "s", or "ies" after a consonant and "y". The connected line shows when a producer exists, even at x1. `ConnectionSummary` gained `producerName`, and `Unconnected` gained `displayName`, so the text can name the building.
26. **The `connected` badge** is a data row: icon `link` (no asset yet, so it draws nothing until the owner adds one), priority 10 (lowest), reason "Connected to the Village Hall.", opens the open card. It shows on a connected building that has connected effects, so it is a plain state mark. A cue for a building that is not connected could be more useful and is easy to switch in `Rules.swift`. `BadgeEvaluator.badges(for:)` takes an optional `layout:`. Without one the badge never shows. The owner finds badges cluttered, so this is the lowest priority.
27. **The first-ready hint is for upgrades only.** `CityViewModel` raises `firstReady` only when a finished build has a ready upgrade scaffold. Its text is back to the upgrade wording: "This upgrade is finished. Tap the ! to apply it." The finished-build notification (`buildReady`) still lists new buildings that finished and opened. Its wording is unchanged.
28. **Placement stays on after a road.** The preview is rebuilt at the same anchor after the road is placed. It shows `overlap` until the player taps another cell. `cancelPlacement()` ends it. A road with too little wood shows `notEnoughResources` on the preview. Other buildings end placement as before.
29. **Preview fields.** `PlacementPreview.illegalTerrainCells` lists footprint cells on terrain the building may not use (on the map only). `matchingTiles` is the bonus tile count for a producer, nil otherwise. `SheetModel.isConnected` is nil when the building has no connected effects. `SheetModel.terrainLine` reads "4 of 9 tiles on fields".

Slice f (`terrain/f-app-views`).

30. **The popover needed no view change.** `HeaderView` shows `ResourcePopoverModel.text` whole, so the new lines from slice e show as they are.
31. **Terrain and edge marker are slots with placeholder looks.** `TerrainLayer` draws one flat tile per cell of the whole 18x18 map. Colors: plains the old ground green, woods dark green, mountains gray, fields yellow, water blue. These are placeholders so the map can be read. `EdgeMarker` draws four low brown walls around the Hall grid. The look of both is the owner's. The floor box now covers the whole map.
32. **Preview.** Cells on terrain the building may not use get the same red tint as an invalid preview, in addition to the whole-footprint tint. The matching-tile count shows as plain text in `PlacementControls` ("6 tiles on woods").
33. **Building card.** Two plain text lines: the terrain count and the connection state ("Connected to the Village Hall", "Not connected to the Village Hall"). The new-building "Open it" button is gone. A finished upgrade keeps it.
34. **New message.** `PlacementError.terrain` reads "That cannot be built on this ground." Wording is the owner's to settle.
35. **Badge icon.** The `link` badge icon maps to the system symbol `link`.
36. **App build.** `xcodebuild` for the iOS Simulator (generic destination, no signing) succeeds on this slice, which also covers slices a to e in the app target. It compiles. Nothing was run.

## Town buildings

Slice a (`town/a-data`).

1. **Optional blocks.** `GameData` is not hand-decoded today, so the `decodeIfPresent` the spec asks for needed an `init(from:)`. It sits in an extension of `GameData` so the memberwise initializer (used by the test helpers) stays. `missions`, `marketplace` and `dock` are `var`s that default to `.empty`.
2. **Empty means skipped.** `validate()` skips a block equal to `.empty` (absent from the file). A block that is present is checked in full, so a present `dock` with no terms is rejected.
3. **Error cases (R12).** `invalidMissionTargets(kind:)`, `unknownMissionResource(kind:resource:)`, `invalidRewardBase(kind:)`, `invalidCityProfile(city:)`, `invalidTerms`, `invalidNegotiationSlots(_:)`, `invalidExchangeRate(_:)`. The dock-spot rule is left for slice e (task 5.4).
4. **City profile check.** A profile is invalid when a `dock.tradable` resource is missing or any value (gold included) is below 0.
5. **Terms check.** Exactly three terms, with hours and share both strictly increasing.
6. **Resource ids are strings in the rule types** (`MissionKindRule.resource`, `DockRules.tradable`, `CityRule.profile`), like `ConstructionRules.pullPerDay`. Later slices convert with `ResourceType(rawValue:)`; `validate()` guarantees mission resources convert.
7. **Courier targets** are stored in meters as the design gives them (1609.344, 4828.032, 8046.72).
8. **`SeededRandom.unit()`** returns a `Decimal` of the top 53 bits over 2^53, as designed. `int(in:)` uses modulo; the bias is under 2^-50 for the ranges used.
9. **`FeatureStore` lives in the app target** (`SlimCity/SlimCity/ViewModel/FeatureStore.swift`) and is symlinked into `SlimCityAppLogic`, like the other pure app-layer files. It is `internal`, so no public API changed. The Xcode project uses synchronized folders, so no project edit was needed.
10. **Schema version 4** wipes playtest saves through `wipeIfSchemaChanged`, as the spec allows. Two tests that pinned `schemaVersion == 3` now pin 4.

Slice b (`town/b-marketplace`).

11. **Buy order of checks.** `Marketplace.buy` throws `notSellable` (resource not in `marketplace.sells`), then `noAmount` (`n <= 0`), then `notEnoughGold`. Gold is excluded by data, not by code.
12. **Cost rounds once.** `goldCost` rounds up the whole amount (`n x rate x goldBase / base_r`), not per unit. Three wood cost 50, not 51.
13. **`MarketLog` takes `now` from the caller.** `append` drops entries older than `StateLog.cutoff(now:retentionDays:)`. `boughtToday` uses `Calendar.isDate(_:inSameDayAs:)`, so it follows the phone's local day like the rings.
14. **`CityViewModel.setWallet(_:)`** is a new internal method: it sets the stockpile and saves the city. `MarketplaceModel` uses it so the buy shows to workers at once (R2.5). No log entry is written to the state log, since a buy is not a construction change.
15. **`MarketplaceModel` lives in the app target** (`SlimCity/SlimCity/ViewModel/MarketplaceModel.swift`, symlinked into `SlimCityAppLogic`). It takes the `CityViewModel`, an optional `PersistenceController`, a `Clock` and a `Calendar`. The count starts at 1, has a floor of 0 and no top (a buy cap is out of scope).
16. **Save order.** City first (`setWallet`), then the `marketplace` record. Save failures are ignored with `try?`, like the rest of `CityViewModel`.
17. **Registry.** Slice b adds only `marketplace` to `FeatureRegistry.registered`. `missionBoard` joins in slice c to d, `dock` in task 7.1. Until the view slice (7.3) the Marketplace sheet shows the open card and no "Coming soon" line, and has no screen yet.
18. **Existing test changed.** `UISlotsTests` pinned `FeatureRegistry.registered.isEmpty`. It now pins `["marketplace"]` and checks that an open `market` building is `.open` while an open `board` is still `.stub`.

Slice c (`town/c-missions-core`).

19. **Files.** All of slice c is in `SlimCityCore/Sources/SlimCityCore/Missions/MissionEngine.swift`. No data change: the `missions` block from slice a is used as is.
20. **`collect` takes the slots.** `MissionEngine.collect(kind:day:record:slots:)` reads the reward from a slot list the caller built with the multipliers at the moment of the tap (R3.7). It throws `unknownMission`, `notDone` (card still active) or `alreadyCollected`. It sets `done` and `collected` together, so it works on a card that reached its target before `settle` ran.
21. **`multiplier` is a closure** `(ResourceType) -> Decimal` passed to `slots`. The call that gets the product `workerMultiplier x connectedMultiplier x otherMultiplier` from `EarningEngine.Breakdown` is left to slice d (task 4.3, still marked confirm).
22. **Day text form.** `DayKey` had none, so `DayKey.stamp` (`yyyy-MM-dd`, internal) is the seed text (`missions|2026-03-15`) and the record key. Changing it changes every roll.
23. **Roll shape.** `roll` removes Reflection (any kind with metric `mindfulMinutes`) when unavailable, shuffles the rest with `SeededRandom`, and takes the first three. The order is the tier order. With fewer than three kinds in data it returns fewer; `validate()` does not check the kind count.
24. **Rounding.** Reward rounds with `NSDecimalRound(.plain)`, which is half up for positive numbers (62.5 gives 63).
25. **Pruning.** `MissionRecord.pruned(now:retentionDays:calendar:)` keeps days on or after the day of `StateLog.cutoff`. A key that does not parse is dropped. `keepingOnly(day:)` is the board-delete rewrite (R3.12); wiring it into delete is task 4.4.

Slice d (`town/d-missions-health`).

26. **Validation.** `GameData.validate()` throws `GameDataError.tooFewMissionKinds(count)` when a present `missions` block lists fewer than three kinds. An absent block is still skipped. It does not check that three kinds remain after Reflection drops out; the bundled data has four.
27. **Multiplier call.** `EarningEngine.breakdown(type, in: city.state, data: city.data)` (the call `resourcePopover` uses) gives `workerMultiplier x connectedMultiplier x otherMultiplier`, read each time the cards or Collect are built. With no producer the parts are 1.
28. **Board built.** `MissionBoardModel.isBuilt` is true when a building with `featureId` `missionBoard` has status `.open`. Without one, `cards` is empty, `emptyText` shows and `refresh()` reads nothing (R3.4).
29. **Failed reads.** A failed totals read gives zero totals and `readFailed`; the next `refresh()` retries. A failed Mindful read keeps Reflection in (design 4.2). `done` flags already saved stay.
30. **Hours left.** "N h left" (rounded up), and "N min left" in the last hour. Distance shows as miles with one decimal, steps and minutes as whole numbers.
31. **Strings.** The empty, all-done, multipliers, Reflection-note and read-failed lines are constants on `MissionBoardModel`, not data.
32. **Refresh wiring.** The model has `refresh()`. Calling it at each sync and when the board opens, and creating the model with a real `HealthKitMissionProvider`, comes with the screen (slice g). Slice d adds no `AppContainer` change.
33. **Delete.** `CityViewModel.eraseFeature` rewrites the `missionBoard` record to today's flags (`keepingOnly`), or deletes it when nothing is left for today. Other features still call `deleteFeature`.
34. **Registry.** `missionBoard` joins `FeatureRegistry.registered`. `UISlotsTests` now expects an open `board` to be `.open`, not `.stub`. Like the Marketplace, the open board has no screen until slice g.
35. **Spec gap, read types.** Design 4.2 says steps and workouts are already authorized. `distanceWalkingRunning` was not, and the per-workout distance query needs it. It joins `mindfulSession` in `HealthKitService.readTypes`. Side effect: an install that was asked before sees the first-run style ask once more on the next foreground, because the read set changed.
36. **Typed-in filter.** `HealthKitMissionProvider` takes `skipTypedIn` (the `typedInFilter` hook value). It excludes objects whose `HKMetadataKeyWasUserEntered` is true with a NOT predicate, so an object without the key counts. Not checked on a device.

Slice e (`town/e-dock-placement`).

37. **`TerrainShare` lives in `Terrain.swift`** beside `TerrainBonus`. `requiredCells(of:)` rounds `atLeast x count` up with `NSDecimalRound`, so 0.5 of 6 is 3 and of 5 is 3. `Placement.checkTerrain` is now `internal` (was `private`) so `validate()` can reuse it.
38. **Dock row order.** The `dock` building sits after `board` in `game-data.json` (both unlock at level 3). The build menu follows data order, so it shows Dock between Mission board and Market.
39. **Art copy.** Parts and stages were copied from `art/layouts/dock.json` by a one-off script that inserted the building as text. `scripts/build_building.py --update-data` was not used: it rewrites the whole file with `json.dump` and reflows the hand-formatted `missions` block. `dock.usdz` was already in `SlimCity/SlimCity/Models/` and the Xcode project uses synchronized folders, so nothing was registered.
40. **Map rows.** The design's suggested rows were used unchanged and every terrain test still passes. Final rows (0-based array index, 18 characters): row 8 `PMPPPPPPPPPPPPP~~~`, row 9 `MMPPFFFFPPPPPP~~~~`, row 10 `MMPFFFFFPPPPPPP~~~`. In cell coordinates the pier at anchor (5, -1), 2 wide and 3 tall, has 4 water tiles at Hall level 3 (bounds -7 to 6).
41. **Validation rule.** `GameDataError.noTerrainShareSpot(building:)`. `validate()` checks every building with `terrainRequired` over the grid at its `unlockLevel`, in all four turns, using `Placement.checkTerrain`. It does not check overlap with other buildings or funding.
42. **Existing tests changed.** `TerrainTests`: "no building stands on water" now allows only `dock`; "one pool touching the edge passes" got a pool that also holds a dock spot; "a map with no water passes" calls `validateWater()` only, since `validate()` now refuses a map with no dock spot. AppLogic test data with an all-plains map now keeps a 3x3 pool at rows 8 to 10 on the east edge (`GameData.plainRows`), so it still validates. `GameDataTests`, `ArtDataTests` and `UISlotsTests` list the dock.
43. **Water override (5.5).** `TerrainLayer.setWaterOverride(_:cells:root:mapper:material:)` is static like the rest of `TerrainLayer`, not a method on state. It lazily adds one water tile per overridden cell, hides that cell's ground and detail, and disables the tile again when the cell leaves the set. `CitySceneController.rebuild` calls it right after `TerrainLayer.update`, with the footprints of placed docks (by building id `dock`) and of a dock preview. Because `rebuild` recomputes every time, a moved or deleted dock restores the map.

Slice f (`town/f-dock-core`).

44. **Contract stores `termHours`.** `Contract` copies the term length from data at signing (`termHours`), so `endsAt` and `ContractEngine.record(_:into:)` need no rules and a running contract keeps its length if the data is tuned. The design had `hoursTerm` computed. The share still comes from `dock.terms[termIndex]` at settle time.
45. **`record` keeps every resource.** `Contract.sent` adds all events in the window, inclusive at both ends, not only the offered resource. The log reads `sent[offer]`.
46. **Log entry carries the city name.** `ContractLogEntry` holds `city` and `cityName`, plus the two lines (`sentLine`, `receivedLine`) the daily summary and the Dock log print (R7.14). Lines are lowercase resource ids, for example "You sent 25 wood to Ironhaven".
47. **Rounding.** Payout and the displayed "sent" use `NSDecimalRound(.plain)`: halves up, as the missions do.
48. **Partner windows.** `FakePartnerSource.earned` walks local days from `from` to `to`; each day is `ringBase x profile x cityMultiplier x wobble` times the part of 06:00 to 22:00 (`activeHours`) inside the window. Hours come from data. The wobble seed is `wobble|<cityId>|<resource>|<yyyy-MM-dd>`. Day strings use `DayKey.stamp`, now `public` (was internal) so AppLogic can prune offer ids.
49. **`OfferScheduler.due(on:rules:calendar:)`** has no `now` argument (design had one). It returns the whole day, oldest first; `DockService` filters by time. Count, time (a minute inside the active hours), city and term come from `SeededRandom("offers|<day>")` in that order per offer. Strongest and weakest are over `dock.tradable` only; ties keep the earlier resource in `tradable`. The city gives its strongest (your `need`) and asks for its weakest (your `offer`).
50. **Reply is stored as a time.** `Negotiation.replyDueAt` is set when you send, from `NegotiationSource.reply`. A sync accepts any thread whose time has passed; it does not ask the source again. `NegotiationReply.Action` has only `.accept`.
51. **Hook sits inside `apply`.** `LiveSyncCoordinator.dock` (nil until wired) is called in `apply` after the replay and before the city is saved, with `result.events`. A literal "after apply" would need a second city save and would leave the report's wallet and overnight lines stale. `SyncReport.state` is the state with the payout, `SyncReport.overnight` gets the settled lines on a roll-over sync, and `SyncReport.dockNotices` carries `DockNotice`s for slice g. Creating the service in `AppContainer` is slice g.
52. **Save order.** `afterSync` saves the `dock` record, then `apply` saves the city. A crash between the two loses one payout instead of paying twice. Not observed; reasoned.
53. **Which Dock counts.** A contract records, settles and takes offers only while a building with `featureId` `dock` and status `.open` stands (R1.3). Otherwise `afterSync` does nothing and does not touch the record.
54. **Actions take the time.** `send`, `accept`, `counter` take `at: Date` from the caller; the service has no clock. `send` is refused while a contract runs (`contractRunning`) and at three threads (`slotsFull`). Accepting a city's offer signs at the tap time. A reply signs at `replyDueAt`, so earnings between that time and the sync still count.
55. **City offers in a catch-up.** The sync looks at days from `max(lastOfferDay, day of now - offerExpiryHours)` to today. On the first sync after the Dock is built it looks at today only (no offers before it stood). An offer is added only if its 24 hours have not passed, no contract runs, none ended after it, and a slot is free. Every offer looked at is marked handled either way. Handled ids older than the log retention are pruned.
56. **Pending notice once.** `DockRecord.waitingNotified` makes `contractWaiting` fire once per contract.
57. **Not in this slice.** The live "so far" figures (design 5.3 last bullet) are screen text for slice g. `NotificationKind` cases, `DailySummaryView` lines and `AppContainer` wiring are slice g (7.5).

Slice g (`town/g-views`).

58. **Where the screens live.** Each feature screen shows inside `BuildingSheetView` above the usual open card (Edit, Upgrade), for an `open` building whose `featureId` is `marketplace`, `missionBoard` or `dock` (`featureBody`). The sheet's own title is the building name. `sheetModel` already picked `.open` over `.stub` through `FeatureRegistry`; `dock` was added to it.
59. **Models reach the views through `CityViewModel`.** Three optional properties (`marketplaceModel`, `missionBoardModel`, `dockModel`), set by `AppContainer`. The router and sheet code are unchanged. Tests and previews that never open the screens leave them nil, and the sheet then draws only the open card.
60. **`AppContainer` wiring.** One `DockService` (shared with `LiveSyncCoordinator.dock`, set in `rebuildCoordinator`), one `MarketplaceModel`, one `DockModel`, and one `MissionBoardModel` on `HealthKitMissionProvider` (`strengthWorkoutTypes` and the `typedInFilter` hook from data). `syncNow` calls `MissionBoardModel.refresh()` after the sync; the board view calls it again when it opens. The DEBUG fake feed does not feed the board: the board always reads the real provider.
61. **Dock timer.** `DockView` runs a one second `.task` loop that calls `DockModel.tick()` while it is on screen. `tick()` runs `DockService.afterSync(events: [], ...)` on a copy of the city state and saves the wallet through `CityViewModel.setWallet` if a contract paid. Events are only recorded at a real sync, but the payout comes from the partner alone, so an unrecorded event can change only the display figure "You sent" in the log, not what is paid.
62. **`ContractEngine.progress` (Core).** The "So far you sent / will receive" lines need the share applied to the partner's earnings to `min(now, end)`. This is a small pure function in Core, tested, so the model never touches `PartnerSource` rules itself. The model builds a `FakePartnerSource` directly. A real source would need the model to take the service's partner; shortcut noted: replace with one injected source when a real one exists.
63. **Dock screen state.** Which city, which thread and the draft are held in `DockModel`, not saved. The screen is derived: a running contract wins, then the selected thread (waiting, a city's offer, or the counter form), then the selected city's form, else the list. A city's offer can be accepted, countered or declined from the list row without opening it. A sent offer opens its waiting screen; once accepted the contract screen replaces it with no tap.
64. **Form text.** The form shows "I need", "I offer", "For" and the one hint line. No amount or percent appears anywhere on the form or threads; the log and the contract card show whole units (R9.2, R7.14).
65. **Mission card text.** `MissionCard.blurb` is a fixed English line per kind id (`patrol`, `courier`, `repairs`, `reflection`) in `MissionBoardModel`, copied from the prototype. Kind icons are SF Symbols (`figure.walk`, `figure.run`, `hammer.fill`, `leaf.fill`). City icons from data (`sunflower`, `pick`, `pine`, `crown`) map to SF Symbols in `DockView` (`sun.max.fill`, `hammer.fill`, `tree.fill`, `star.fill`). These are stand-ins; the art is the owner's call.
66. **Notifications.** `NotificationPlanner.kinds` maps `offerArrived` to `dockOffer` and `contractEnded` or `contractWaiting` to `contractEnded`, each kind once per sync. `AppContainer.notify` already applies the limiter, so no limiter change. The text is generic (no city name), because `NotificationService.schedule` takes only the kind.
67. **Daily summary.** `OvernightView.contracts` holds one line per settled contract, "You sent 25 wood to Ironhaven / You received 7 stone from Ironhaven", shown under the stockpile line.

Slice h (`town/h-verify`).

68. **Docs only.** No code changed. The drift table, the real test counts, the deploy result and the play-test checklist are in `docs/prototype/town-h.md`. R4.1 now names `distanceWalkingRunning` as a new read (decision 35). R1.4 (one of each building) is not enforced in code and is listed as a gap, not fixed.

Slice i (`town/i-one-per-city`).

69. **`maxPerCity` on the building definition.** Optional `Int` in `game-data.json`, decoded with `decodeIfPresent`, default `nil` (no limit). Set to 1 on `board`, `market`, `dock`. The Hall keeps its own `hallLimit` rule (checks `hallLevel > 0`), unchanged.
70. **New `PlacementError.limitReached`.** Thrown in `Placement.check` for a new placement only (`ignoring == nil`), so a move or turn of the only one still works. It counts every building of that definition in the city in any status, so a scaffold counts. Deleting frees the slot. The check runs after the unlock check and before bounds, terrain and overlap.
71. **Build-menu message:** "Only one of these per city." in `CityScreen.message`. It was not compiled (no Xcode build run).

## Live progress

Slice k (`town/k-live-progress`).

1. **Display only, in memory.** `ConstructionProjection.project` (Core) runs `ConstructionReplay.run` with no events on a copy, from `lastPullAt` to now, with the same `BuildSpeed.scale` and mode as a real sync. `CityViewModel.projectedDisplay` holds the result; `displayState` returns it, or `state` when there is none. Nothing is written to `state`, `lastPullAt`, `food`, the log or the store, so a real sync replays from the saved `lastPullAt` and counts each pull once. `state`'s `didSet` clears the projection.
2. **What is drawn from the projection:** the building sheet's bars and status line, the in-scene rings, and the header stock numbers. **What is not:** the "!" badge, ready flags, the food-zero warning, the hunger badge, food notices, the 3D art stage, the build-menu cap. They read `state`.
3. **No "ready" from a projection.** `Result.display(over:)` keeps each scaffold's saved `status` and `ready` flag and shows a scaffold the replay finished as full bars. The finish list only asks the app for a real sync.
4. **Early out.** `hasOpenScaffold` is one pass over the buildings; timed mode only. With none open, a tick does that pass and returns (and clears an old projection).
5. **Timer.** `AppContainer` runs a 2 second `Task` loop only while `appIsActive` is true (its `didSet` starts and stops it, so both the launch path and `scenePhase` changes are covered). A tick is skipped while `syncing`, and in the view model while the first-run or stress scene shows. A projected finish starts `syncNow()` at most once per 30 seconds.
6. **The 3D scene is not redrawn per tick.** `CitySceneView` observes `state`, not the projection, so its art stage changes at the next real sync.
7. **Food in the projection.** The replay also eats food on its own clock, so the header food number follows it. `foodIsRed`, badges and notices still use the saved wallet.
