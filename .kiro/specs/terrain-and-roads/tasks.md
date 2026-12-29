# Tasks: Terrain and roads

Read `design.md` and `requirements.md` in this folder first. Rule numbers are `R<n>` from `requirements.md`. Section numbers are from `design.md`.

## Delivery

- Base branch: `prototype`, after the owner's `feat/workers-only-build` is merged (design section 7). Work ships as small stacked slices, each cut from the one before: `terrain/a-data`, `terrain/b-placement` and so on (table below).
- Follow the Delivery section of `.kiro/specs/stockpile-construction/tasks.md` for commits, pushes and PRs. Commit as `kiss-agent[bot]`. Conventional Commits. Never commit to `main`. One logical change per commit.
- Log every open detail you decide in `docs/prototype/implementation-decisions.md` under a heading `Terrain and roads` (design section 6).
- Write one report per slice in `docs/prototype/terrain-<slice>.md`: what changed, tests run and counts, what was not verified.

## Check tags

- **Headless**: `SlimCityCore/scripts/test.sh`, `SlimCityPersistence/scripts/test.sh`, `SlimCityAppLogic/scripts/test.sh`.
- **Xcode / simulator / device**: not verifiable headlessly. Say so in the report. Do not claim a build you did not run.
- **Docs**: read and review.

## Rules for every task

- Core stays pure: Foundation only. No UIKit, SwiftUI, RealityKit, SceneKit, HealthKit, WatchConnectivity, UserNotifications or SwiftData. Persistence depends one way on Core.
- Public API changes are only the ones in `design.md` section 2: `Terrain`, `TerrainRules`, `TerrainMap`, `TerrainBonus`, `CityLayout`, `PlacementError.terrain`, the new `BuildingDefinition` fields, the required `layout` parameter on `EffectsEngine`, and the new `Breakdown` fields. Nothing else.
- Every tunable number lives in `game-data.json`. Slots and behavior only in the UI. No styling, theming or art direction.
- Tests first for Core logic. Keep them deterministic with `FixedClock`.
- Do not re-add the watch embed or dependency. Do not touch signing or the bundle ID. Keep the RealityKit look-at camera.
- After a feature slice is committed and headless tests pass, run `scripts/deploy-device.sh`. Skip it for docs-only slices. Report the real result.

## Slices

| Slice | Branch | Tasks | Check |
|---|---|---|---|
| a | `terrain/a-data` | 1.1, 1.2 | Headless |
| b | `terrain/b-placement` | 2.1, 2.2 | Headless |
| c | `terrain/c-layout-effects` | 3.1 to 3.4 | Headless |
| d | `terrain/d-roads` | 4.0 to 4.2 | Headless |
| e | `terrain/e-app-logic` | 5.1 to 5.4 | Headless |
| f | `terrain/f-app-views` | 6.1 to 6.3 | Xcode / simulator |
| g | `terrain/g-verify` | 7.1 to 7.3 | Headless, then device |

Slice c changes the `EffectsEngine` signature, so the app target does not build until slice e fixes `AppLogic` and the view callers. Say so in the slice c and d reports. Do not hide it with a default value.

## 1. Data (slice a)

- [ ] 1.1 Add the terrain types and data. (R1, R9)
  - Add `Terrain`, `TerrainRules`, `TerrainMap` and the `terrain` block in `GameData`. Decode and validate it as in R9.1, water rules included (R1a). Add `water` to `Terrain`.
  - Settle the row order against `GridPosition` and the renderer, and log it (design 2.1).
  - Write the first layout: an 18x18 placeholder with the center 10x10 holding what R1.5 lists. Woods, mountains and fields form clusters, the rest is plains, and water is one body touching the edge. Set `grid.start` to 10 and fix tests that assumed 8. A test places one of each building in the start grid, and another checks the cluster rule.
  - Add `connection.root` and the `boosters` hook, off (R6.5, R10).
  - Bump `schemaVersion`.
  - Tests: lookup at corners, center and outside; bad dimensions and bad letters fail validation.
- [ ] 1.2 Add the building fields and data. (R2, R3, R4, R6, R9)
  - `BuildingDefinition` gets `allowedTerrain`, `terrainBonus`, `connectedEffects`, `instantBuild`, with the decode defaults in design 2.1.
  - Edit farm, mill, quarry and bank as in the design 2.8 table. Remove the three flat adds. Add the `road` building and add `road` to `BuildingCatalog.default`.
  - Tests: the real data file decodes and validates; old-style JSON without the new fields still decodes.

## 2. Placement (slice b)

- [ ] 2.1 Add `PlacementError.terrain` and the terrain guard in `Placement.check`. (R2)
  - Tests from design section 5, Placement list. Existing placement tests must still pass unchanged.
- [ ] 2.2 Check moves and rotations. (R2.5)
  - Confirm `ConstructionEngine.move` and `rotate` go through `Placement.check`. Add tests that a move or turn onto a bad tile throws and leaves the state unchanged.

## 3. Layout and effects (slice c)

- [ ] 3.1 Add `CityLayout.make` with matching tiles and connection. (R3.5, R5)
  - Tests from design section 5, Connection list.
- [ ] 3.2 Change `EffectsEngine`. (R3, R6, R7)
  - Add the required `layout` parameter, the source tags, the terrain add, the connected effects, `addParts` and the three-part `multiplierParts`.
  - Update every caller listed in design 2.4. Use `CityLayout.make` at each one, and pass `.empty` only in tests that do not care.
  - Tests: terrain add, connected effects, the owner's formula.
- [ ] 3.3 Change `Breakdown` and `EarningEngine`. (R7, R8.1, R8.2)
  - Add `terrainBonus`, `connectedMultiplier` and the `connection` summary. Build the layout inside `rate(type, at:)` from the same log state.
  - Tests: `Breakdown.total` equals `dailyTotal`; the timed-log cases in design section 5 (a Farm moved or a road placed after a workout began does not change that workout's pay).
- [ ] 3.4 Run the full Core and Persistence suites.
  - Record the counts. Expect failures only where a test used the old flat adds. Fix them to the new data and say which.

## 4. Roads (slice d)

- [ ] 4.0 Finished buildings open on their own. (R11)
  - Design 2.7. Update the badge, hint and first-run data. Tests: a filled scaffold becomes `open` with no tap; a Hall placed at the start is `open`; an open building with 0 workers gives its non-per-person effects.
- [ ] 4.1 Instant roads. (R4.2, R4.6)
  - `ConstructionEngine.place` and `Placement.check` handle `instantBuild` as in design 2.6. Roads work in `.timed` mode and do not count as open scaffolds.
  - Tests from design section 5, Roads list.
- [ ] 4.2 Delete, refund and price. (R4.3, R4.4)
  - Tests: the 10th and 20th road prices; delete refunds `costPaid` and lowers the next price; deleting a bridging road disconnects what it joined.

## 5. App logic (slice e)

- [ ] 5.1 Fix the app-side callers of `EffectsEngine`. (design 2.4)
  - `PresentationModels.swift` and `BuildingSheetView.swift`. Headless where the file is in `SlimCityAppLogic`.
- [ ] 5.2 Popover lines. (R8.1, R8.2, R8.3)
  - Build the six lines in design 4.1, in that order. Tests for 0, 1 and all connected, the "Not connected" line, and the terrain part.
- [ ] 5.3 Building card and preview models. (R8.4, R8.6)
  - `isConnected`, `terrainLine`, `illegalTerrainCells`, `matchingTiles`. A `.terrain` error maps to the same red state as overlap.
- [ ] 5.4 Placement mode, badge slot and the removed tap. (R4.5, R8.5, R11)
  - Remove the tap-to-open action and its "!" badge from the app logic. Views follow in 6.1.
  - Placement stays on after an `instantBuild` placement. Add the `connected` badge slot. Tests for both.

## 6. Views (slice f)

- [ ] 6.1 Render the popover lines, building card lines and the connected badge slot. (R8) Remove the "!" tap-to-open view. (R11)
  - Slots only, no styling. Xcode / simulator. Say what was and was not run.
- [ ] 6.2 Terrain layer and edge marker slots. (R1.3)
  - A `TerrainLayer` with a tile-to-material mapping using flat placeholder colors, and an `EdgeMarker` slot at the edge of the Hall grid. The look is the owner's. Keep the look-at camera.
- [ ] 6.3 Preview feedback. (R8.6)
  - Show not-allowed terrain tiles in the existing preview tint. Show the matching-tile count slot.

## 7. Verify (slice g)

- [ ] 7.1 Full headless run of all three packages. Record counts.
- [ ] 7.2 Update the economy sim in `docs/wayfinder/prototypes/11-economy/` to the new adds and connection. Report how the daily totals change for 0, 1 and all connected producers.
- [ ] 7.3 Device check, then the play test the owner asked for. List the numbers most likely to need tuning: the three `perTile` values, the four 1.5 multipliers, the road price and growth.
  - Run `scripts/deploy-device.sh` after headless tests pass. Report the real result. If it fails (phone locked, not paired, signing), show the failing step and do not retry in a loop.
