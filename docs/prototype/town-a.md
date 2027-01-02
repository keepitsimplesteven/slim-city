# Town buildings, slice a: data and shared code

Branch `town/a-data`, cut from `docs/wayfinder-town-buildings` at `a9598ee`. Tasks 1.1 to 1.4 of `.kiro/specs/town-buildings/tasks.md`.

## What changed

- 1.1 `SlimCityCore/Sources/SlimCityCore/Random/SeededRandom.swift`: FNV-1a seed, SplitMix64 stream, `unit`, `int(in:)`, `shuffle`.
- 1.2 `SlimCityCore/Sources/SlimCityCore/Data/TownRules.swift`: `MissionRules`, `MissionKindRule`, `MarketplaceRules`, `DockRules`, `CityRule`, `TermRule`, `OffersPerDay`, `ActiveHours`. `GameData` gets `missions`, `marketplace`, `dock` (optional in the file, empty by default). `game-data.json` gets the three blocks and `schemaVersion` 4.
- 1.3 `GameData.validate()` checks the R12 cases except the dock spot (slice e). Seven new `GameDataError` cases.
- 1.4 `SlimCity/SlimCity/ViewModel/FeatureStore.swift` (symlinked into `SlimCityAppLogic`): load, save, delete a `Codable` record by `featureId`.

## Tests

| Package | Result |
|---|---|
| SlimCityCore | 330 pass, 0 fail (317 before; 4 in `SeededRandomTests`, 9 in `TownDataTests`) |
| SlimCityPersistence | 30 pass, 0 fail |
| SlimCityAppLogic | 194 pass, 0 fail (189 before; 5 in `FeatureStoreTests`) |

Run with the three `scripts/test.sh` scripts. One test per R12 rejection, plus a test that a file without the blocks loads.

## Not verified

- The Xcode app build. `FeatureStore` is compiled only through the AppLogic package symlink.
- R12's dock-spot rule and the map change (slice e).
