# Terrain and roads, slice e: app logic

Branch `terrain/e-app-logic`, cut from `terrain/d-roads`. Tasks 5.1 to 5.4 of `.kiro/specs/terrain-and-roads/tasks.md`. Task 5.1 (the `EffectsEngine` callers) was done in slice c.

## What changed

- **Resource popover (R8.1 to R8.3).** The text has the connected line between the worker line and the "other bonus" line, a `Not connected: ...` line, and the terrain part on the building bonus line.
- **Building card (R8.4).** `SheetModel` has `isConnected` and `terrainLine`.
- **Placement preview (R8.6).** `PlacementPreview` has `illegalTerrainCells` and `matchingTiles`. A terrain error blocks the preview like overlap.
- **Roads stay on (R4.5).** After a road is placed, the preview stays so a line can be laid.
- **Connected badge slot (R8.5).** A `connected` badge row and predicate.
- **No "!" for new buildings (R11).** The `firstReady` hint is raised only for a finished upgrade. The hint text is the upgrade wording again.
- Core: `ConnectionSummary` carries the producer names for the text.

## Tests

| Package | Result |
|---|---|
| SlimCityCore | 316 pass (314 before, 2 new badge tests) |
| SlimCityPersistence | 30 pass |
| SlimCityAppLogic | 183 pass (170 before, 13 new in `TerrainAppLogicTests`) |

## Not verified

- The views. The popover, building card, badge, preview tint and the removal of the new-building "!" are slice f. They need Xcode.
- The `link` icon has no asset.
