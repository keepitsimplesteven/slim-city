# Terrain and roads, slice a: data

Branch `terrain/a-data`, cut from `prototype` at `a2eae83`. Tasks 1.1 and 1.2 of `.kiro/specs/terrain-and-roads/tasks.md`.

## What changed

- `SlimCityCore/Sources/SlimCityCore/Game/Terrain.swift`: `Terrain` (plains, woods, mountains, fields, water), `TerrainRules`, `TerrainMap` (lookup, edge test, water check), `TerrainBonus`, `ConnectionRules`.
- `BuildingDefinition` gets `allowedTerrain`, `terrainBonus`, `connectedEffects` and `instantBuild`. All are optional in the data file.
- `GameData` gets `terrain` and `connection`. `validate()` checks the map size against the grid at the top Hall level, the legend, water (one body, on the edge), terrain bonuses, the connection root, and a plains spot for the Hall.
- `GameDataError` gets the matching cases. `PlacementError` is unchanged in this slice.
- `game-data.json`: 18x18 terrain, `grid.start` 10, `connection.root`, the `boosters` hook (off), `allowedTerrain`, `terrainBonus` and `connectedEffects` on farm, mill, quarry and bank, the `road` building, `schemaVersion` 3.

## Not changed on purpose

- The flat adds on farm, mill and quarry stay until slice c. See the decisions log.
- Nothing reads `terrainBonus`, `allowedTerrain`, `connectedEffects` or `instantBuild` yet. Placement, effects and construction are slices b to d.

## Tests

| Package | Result |
|---|---|
| SlimCityCore | 274 pass (253 before, 21 new in `TerrainTests`) |
| SlimCityPersistence | 30 pass |
| SlimCityAppLogic | 169 pass |

Existing tests changed only where the start grid went from 8x8 to 10x10, the catalog gained `road`, the hook list gained `boosters`, and `schemaVersion` went to 3.

## Not verified

- The app target (Xcode) build and any simulator or device run.
