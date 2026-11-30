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
