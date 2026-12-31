# Town buildings, slice e: Dock building, placement, map, look

Branch `town/e-dock-placement`, cut from `town/d-missions-health` at `5eb9918`. Tasks 5.1 to 5.5 of `.kiro/specs/town-buildings/tasks.md`.

## What changed

- 5.1 `TerrainShare` and `BuildingDefinition.terrainRequired` (decoded with `decodeIfPresent`); the share check in `Placement.checkTerrain`. Tests: `TerrainShareTests` (8).
- 5.2 `dock` in `game-data.json`: model `dock`, 2x3, unlock 3, `featureId` `dock`, cost 60 wood, 12 stone, 90 gold, `allowedTerrain` water and plains, `terrainRequired` water 0.5, `art` from `art/layouts/dock.json`.
- 5.3 East-edge water widened with the design's rows, unchanged. Final `terrain.rows` 8 to 10 (0-based): `PMPPPPPPPPPPPPP~~~`, `MMPPFFFFPPPPPP~~~~`, `MMPFFFFFPPPPPPP~~~`.
- 5.4 `GameDataError.noTerrainShareSpot` and the rule in `validate()`. `DockPlacementTests` (6).
- 5.5 `TerrainLayer.setWaterOverride` and its call in `CitySceneController.rebuild` (`SlimCity/SlimCity/Render/TerrainLayer.swift`, `CitySceneView.swift`).
- Decisions 37 to 43 in `implementation-decisions.md`.

## Tests

| Package | Result |
|---|---|
| SlimCityCore | 372 pass, 0 fail (358 before; 14 new) |
| SlimCityPersistence | 30 pass, 0 fail (unchanged) |
| SlimCityAppLogic | 216 pass, 0 fail (unchanged count; test data and three expectations changed) |

Other checks run:
- `scripts/deploy-device.sh 00008160-000640611ED0000A`: `** BUILD SUCCEEDED **` (so `TerrainLayer.swift` and `CitySceneView.swift` compile) and `App installed`. The launch step failed: the iPhone was locked (`FBSOpenApplicationErrorDomain error 7, Locked`). The script exits 1 because of that. Log: `$KIROCREW_SCRATCH/deploy-e.log`.

## Not verified

- 5.5 was typechecked only. No simulator or device screen was looked at: nobody saw a half-on-water dock render as standing in water, the ghost showing water, or the map coming back after a move or delete. The restore path is reasoned from `rebuild` recomputing every time, not observed.
- The app never launched after the install, so no run of the new build exists.
- The dock cannot be built into a working feature yet: `FeatureRegistry` has no `dock` (task 7.1), so its sheet is a stub.
- Water override uses the placeholder water material of `TerrainLayer`; the Kenney look of water was not touched.
