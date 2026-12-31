# Town buildings, slice g: screens and notifications

Branch `town/g-views`, cut from `town/f-dock-core` at `f87afaa`. Tasks 7.1 to 7.5 of `.kiro/specs/town-buildings/tasks.md`. Decisions 58 to 67 in `implementation-decisions.md`.

## What changed

- 7.1 `FeatureRegistry` has `dock`. `BuildingSheetView.featureBody` routes the three features. `AppContainer` creates `DockService`, `MarketplaceModel`, `DockModel`, `MissionBoardModel` (on `HealthKitMissionProvider`), sets `LiveSyncCoordinator.dock`, and refreshes the board after each sync.
- 7.2 `Views/MissionBoardView.swift`: variant A, three cards, no "Collect all". `MissionCard.blurb` added.
- 7.3 `Views/MarketplaceView.swift`: pick, stepper, cost line, Buy, "Bought today".
- 7.4 `ViewModel/DockModel.swift` (symlinked into AppLogic) and `Views/DockView.swift`: city list, three-row form, waiting, a city's offer, counter form, contract, log, open count out of three, 24 hour timer on offers, a one second timer that runs `tick()`. Core: `ContractEngine.progress` for the "so far" lines.
- 7.5 `NotificationKind.dockOffer` and `.contractEnded`, planner mapping from `SyncReport.dockNotices`, notification text, `OvernightView.contracts` and its lines in `DailySummaryView`.

## Tests

| Package | Result |
|---|---|
| SlimCityCore | 402 pass, 0 fail (401 before; 1 new `ContractEngineTests.progressFigures`) |
| SlimCityAppLogic | 257 pass, 0 fail (245 before; 12 new: `DockModelTests` 9, `DockNoticeTests` 3; `UISlotsTests` registry expectation updated) |
| SlimCityPersistence | 30 pass, 0 fail (unchanged) |

## Xcode and device

- `scripts/deploy-device.sh 00008160-000640611ED0000A`: **BUILD SUCCEEDED**, app **installed** on the device. The **launch failed**: the phone was locked (`FBSOpenApplicationServiceErrorDomain` error 1, reason Locked).

## Not verified

- **No screen was seen rendered.** Not on the device (locked, never launched), not in a simulator. The Marketplace, Mission board and Dock views, the Kenney skin on them, layout at the medium detent, the menus in the offer form, the one second timer on screen, and the daily summary lines are all unseen. A simulator screenshot needs the app driven to a built Dock at Hall level 3, which cannot be done headlessly here, so none were taken.
- `HealthKitMissionProvider` against real Health data (slice d note still stands).
- Notifications on a device. The limiter and the planner are tested; the system text is not.
- The Dock timer in the foreground with a real clock: tested with a moving clock only.
