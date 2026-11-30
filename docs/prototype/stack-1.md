# Stack 1: core model and data file

Branch `proto/1-core-model`, cut from `prototype` (= `origin/main`). Worktree: `/Users/stevenalbers/projects/kiro-workspace/slim-city-proto`. Nothing pushed.

## Tasks done

| Task | Result |
|---|---|
| 0.1 | `resources: [.process("Resources")]` in `Package.swift`, `Resources/game-data.json` |
| 0.2 | `Clock`, `SystemClock`, `FixedClock` in `Time/Clock.swift` |
| 1.1 | Real `game-data.json`: 10 buildings, hints, badges, onboarding with both Hall starts, six hooks (all off) |
| 1.2 | `ResourceType` (food, wood, stone, gold), `ResourceBundle` on `Decimal`, truncating `display` |
| 1.3 | `BuildingDefinition`, `UpgradeNode`, `Effect`, `Footprint`, `BuildingArt`, `BuildingCatalog`. `score` and `production` gone |
| 1.4 | `GameData` + `GameData.load()` + named `GameDataError` checks |
| 1.5 | `BuildingCatalog.default` loads the bundled file |
| 1.6 | `EffectsEngine` (adds x multipliers, per person, scope, replace). Ticket 02 example = 31.68 |
| 1.7 | `Grid`: bounds from Hall level, footprints, rotation, overlap |
| 1.8 | `PlacedBuilding`, `Scaffold`, `CityState`, `StateChange`, `TimedChange`, `apply` |
| 2.11 (pulled in) | Old ledger, economy, `GameState` and tests removed. `DayKey` and its tests kept |

Skipped by instruction: 6.5.

## Commits (oldest first)

```
697db26 build(core): add game-data resource folder to the package
332a45f refactor(core): move Clock into Time/Clock.swift
d0075b0 refactor(core)!: remove the old once-per-day ledger, economy and game state
d8dad9d feat(core)!: four resources with exact decimal amounts
24b14c0 feat(core): write the real game-data.json from the economy sim
873bbeb feat(core): add catalog types, data loader and load checks
ecc5727 feat(core): add CityState, StateChange and the single apply mutator
877b613 feat(core): add grid bounds, footprints, rotation and overlap
8081718 feat(core): add effects engine with replace, type scope and per-person
6d960af docs(prototype): log stack 1 implementation decisions
```

No "bring in the spec" commit: `origin/main` already holds the spec and wayfinder docs (PR #13).

## Tests

`SlimCityCore/scripts/test.sh` in the worktree: **70 tests in 8 suites, all passed.** Before this stack: 41 tests.

| Suite | Covers |
|---|---|
| ResourceBundle | exact fractions, truncate, exact afford, scale, clamp, codable |
| GameData file | bundled load, sim numbers, unlock levels, footprints, hooks off, one bad copy per load rule |
| EffectsEngine | ticket 02 example, scaffold/ready add nothing, per person, capacity cap, upgrade in progress, `type`, `neighbors` |
| Grid | sides, centered bounds, growth keeps cells, 3x3, 2x3 rotated, negative cells, edge, overlap |
| CityState.apply | each change kind, lifecycle, missing ids, wallet untouched, replay equal |
| DayKey, Data resource, package | kept or added |

## What could not be verified

- `SlimCityPersistence` and the app target do not build. They use removed Core API (`GameState`, `LedgerService`, three-resource `ResourceBundle`). Not run, not fixed. Stacks 2 and 3 own that.
- `scripts/deploy-device.sh` was not run (app does not build).
- Core compiled for macOS only. iOS and watchOS builds were not run.
- Nothing in 2.x beyond 2.11 exists yet: no placement checks, construction engine, state log, earning, food, badges or hints logic. Only their data and state types.

## Notes for later stacks

- `StateChange` has an extra `ready(id)` case. `upgradeStarted` carries the cost.
- Upgrades that change a multiplier use `Effect.replaces`.
- Every open choice is in `docs/prototype/implementation-decisions.md`.
