# Terrain and roads, slice b: placement

Branch `terrain/b-placement`, cut from `terrain/a-data`. Tasks 2.1 and 2.2 of `.kiro/specs/terrain-and-roads/tasks.md`.

## What changed

- `PlacementError.terrain`: a footprint cell is on terrain the building may not stand on.
- `Placement.check` refuses it after the bounds check and before the overlap check. Moves and rotations already go through `check`, so they get the rule with no further change.
- Upgrades are unchanged.
- The first terrain layout: fields end one column further left, so the default Hall spot (cells -1 to 1) is plains.

## Tests

| Package | Result |
|---|---|
| SlimCityCore | 287 pass (274 before, 13 new in `PlacementTerrainTests`) |
| SlimCityPersistence | 30 pass |
| SlimCityAppLogic | 169 pass |

New tests: House on woods, House touching one woods tile, Lumber mill on mixed, plain and woods tiles, Lumber mill touching a mountain, Quarry on mountains, plains and woods, Farm on fields, plains and woods, road on each terrain, Hall on fields, check order, a move onto bad terrain, a turn onto bad terrain, and an upgrade ignoring terrain.

## Not verified

- The app target (Xcode) build and any simulator or device run. The device deploy needs `SLIMCITY_DEVICE_ID`, which the agent shell does not have.
- The placement preview still shows only the old error reasons. The terrain reason in the UI is slice e.
