# Town buildings, slice b: Marketplace

Branch `town/b-marketplace`, cut from `town/a-data` at `3471622`. Tasks 2.1 to 2.3 of `.kiro/specs/town-buildings/tasks.md`.

## What changed

- 2.1 `SlimCityCore/Sources/SlimCityCore/Game/Marketplace.swift`: `Marketplace.goldCost`, `Marketplace.buy`, `MarketError`, `MarketEntry`, `MarketLog` (`boughtToday`, `append` with pruning).
- 2.2 `SlimCity/SlimCity/ViewModel/MarketplaceModel.swift` (symlinked into `SlimCityAppLogic`): pick, count, cost line, `canBuy`, `buy()`, `boughtToday`. It saves the city and the `marketplace` record. `CityViewModel.setWallet(_:)` is new, so the model can change the stockpile.
- 2.3 `FeatureRegistry.registered` is now `["marketplace"]` (`PresentationModels.swift`). The existing delete path erases the record; a test builds a Market, buys, deletes it and checks the record is gone.

## Tests

| Package | Result |
|---|---|
| SlimCityCore | 342 pass, 0 fail (330 before; 12 in `MarketplaceTests`) |
| SlimCityPersistence | 30 pass, 0 fail (unchanged) |
| SlimCityAppLogic | 203 pass, 0 fail (194 before; 9 new in `MarketplaceModelTests`, 1 assertion added in `UISlotsTests`) |

## Not verified

- The Xcode app build and any device run. `MarketplaceModel` is compiled only through the AppLogic package symlink. `scripts/deploy-device.sh` was not run.
- The Marketplace screen does not exist yet (task 7.3). Until then the open Market sheet has no "Coming soon" line and no screen.
- `missionBoard` and `dock` are not registered here (later slices).
