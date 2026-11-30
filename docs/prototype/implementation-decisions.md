# Prototype implementation decisions

Where the MVP spec leaves a detail open, the prototype picks the first reasonable option and logs it here.
Later stacks append entries. Format: date, stack, task, decision, why, how to change it.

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
