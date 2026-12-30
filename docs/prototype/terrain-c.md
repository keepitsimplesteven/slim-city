# Terrain and roads, slice c: layout and effects

Branch `terrain/c-layout-effects`, cut from `terrain/b-placement`. Tasks 3.1 to 3.4 of `.kiro/specs/terrain-and-roads/tasks.md`.

## What changed

- `CityLayout.make(state, data:)` (new): matching terrain tiles per building and the set of connected buildings (R3.5, R5). Road tiles are the cells of `open` buildings. A flood fill over edge neighbors runs from the Hall's cells.
- `EffectsEngine`: every function takes a required `layout:`. A terrain add (`perTile x matching tiles`) and a connected building's `connectedEffects` join the effects. New `addParts` and a three-part `multiplierParts` (per person, connected, other).
- `EarningEngine.Breakdown` gains `terrainBonus`, `connectedMultiplier` and `connection` (`ConnectionSummary`: connected count, producer count, first unconnected). `total` is `(base + buildingBonus) x worker x connected x other`.
- `EarningEngine.apply` builds the layout from the same log state it already uses per entry count, so each part of a workout is priced with the layout of its time. The debug income path does the same.
- Callers updated: `FoodService`, `People`, `ConstructionEngine`, `PresentationModels`, `BuildingSheetView`.
- `game-data.json`: the flat adds on Farm, Lumber mill and Quarry are removed.

## Tests

| Package | Result |
|---|---|
| SlimCityCore | 304 pass (287 before, 17 new in `CityLayoutTests`) |
| SlimCityPersistence | 30 pass |
| SlimCityAppLogic | 169 pass |

New tests cover: touching, gap, road in the gap, diagonal, scaffold in the chain, finishing joins the chain, no Hall and scaffold Hall, delete the bridging road, tile counts and rotation, terrain adds (+18, +8, +0.5 per mountain tile, 0 on plains, 0 on a scaffold), the owner's formula `(30 + 3 + 4) x 1.1^2 x 1.5 x 1.5`, an unconnected producer, a connected Bank, and two timed-log cases (a mill moved onto woods and a road placed after a workout began).

Existing tests changed in three ways: the `EffectsEngine` calls got `layout: .empty`, `T.data` keeps the old flat adds, and three AppLogic sync tests expect 55 food, not 60.5.

## Not verified

- The app target (Xcode) build and any simulator or device run. `BuildingSheetView.swift` is not compiled headlessly, so its one changed call was not built.
- The popover and building card still show the old lines. Slice e adds them.
