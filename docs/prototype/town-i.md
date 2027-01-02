# Town slice i: one per city (R1.4)

Fixes the gap in `town-h.md` "Gaps" 1.

## Changes
- `SlimCityCore/Sources/SlimCityCore/Game/BuildingDefinition.swift`: new optional `maxPerCity` (default `nil`, decoded with `decodeIfPresent`).
- `SlimCityCore/Sources/SlimCityCore/Resources/game-data.json`: `"maxPerCity": 1` on `board`, `market`, `dock`.
- `SlimCityCore/Sources/SlimCityCore/Game/PlacementError.swift`: new case `limitReached`.
- `SlimCityCore/Sources/SlimCityCore/Game/Placement.swift`: `check` throws `limitReached` when the city already holds `maxPerCity` of that definition (any status, scaffolds included). Moves (`ignoring` set) skip it. The Hall rule is untouched.
- `SlimCity/SlimCity/CityScreen.swift`: message "Only one of these per city."
- `SlimCityCore/Tests/SlimCityCoreTests/OnePerCityTests.swift`: flags set and only on those three; second one refused (check and `ConstructionEngine.place`) for each; scaffold counts; delete frees the slot; move not blocked; other buildings and other limited kinds unaffected; default when absent.
- `docs/prototype/town-h.md`: R1.4 ticked in the drift table. Decisions 69 to 71 in `implementation-decisions.md`.

## Tests (headless)
- Core: 410 passed, 0 failed (includes the new suite).
- Persistence: 30 passed, 0 failed.
- AppLogic: 257 passed, 0 failed.

## Not verified
- The app target and `CityScreen.swift` were not built (no Xcode). The added switch case is one line.
- Saves that already hold two of a kind keep both. The limit only blocks new placements.
- Not run: `deploy-device.sh`.
