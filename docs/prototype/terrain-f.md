# Terrain and roads, slice f: app views

Branch `terrain/f-app-views`, cut from `terrain/e-app-logic`. Tasks 6.1 to 6.3 of `.kiro/specs/terrain-and-roads/tasks.md`.

## What changed

- `Render/TerrainLayer.swift` (new): `TerrainLayer` draws the whole 18x18 terrain map as flat tiles (R1.3). `EdgeMarker` draws four low walls around the Hall grid. Both are slots. The colors are placeholders.
- `Render/CitySceneView.swift`: the ground uses `TerrainLayer` and `EdgeMarker`. The floor covers the whole map. Cells on terrain the building may not use are tinted red in the preview (R8.6).
- `Views/SceneOverlays.swift`: the matching-tile count shows next to the placement controls. The `link` icon maps to a system symbol.
- `Views/BuildingSheetView.swift`: the terrain count and connection state lines. The "Open it" button is for a finished upgrade only (R11).
- `CityScreen.swift`: a message for `PlacementError.terrain`. Without it the app would not compile.
- The resource popover shows the new lines with no change, because it prints the whole model text.

## Checks

| Check | Result |
|---|---|
| `xcodebuild` iOS Simulator build (generic destination, signing off) | Build succeeded |
| SlimCityCore | 316 pass |
| SlimCityPersistence | 30 pass |
| SlimCityAppLogic | 183 pass |

The build command is the one in `scripts/deploy-device.sh` with `-destination 'generic/platform=iOS Simulator'` and `CODE_SIGNING_ALLOWED=NO`.

## Not verified

- Nothing was run. The simulator and the phone were not launched, so the scene, the terrain colors, the edge marker, the preview tint and the popover were not seen.
- The device deploy needs `SLIMCITY_DEVICE_ID`, which the agent shell does not have.
