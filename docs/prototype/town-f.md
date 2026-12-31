# Town buildings, slice f: Dock core and service

Branch `town/f-dock-core`, cut from `town/e-dock-placement` at `a59eb32`. Tasks 6.1 to 6.5 of `.kiro/specs/town-buildings/tasks.md`. Headless only: no UI, no device run.

## What changed

- 6.1 `SlimCityCore/Sources/SlimCityCore/Dock/PartnerSource.swift`: `EarnedAnswer`, `PartnerSource`, `FakePartnerSource`.
- 6.2 `Dock/Contract.swift`: `Offer`, `Contract`, `ContractLogEntry`, `Settlement`, `ContractEngine.record` and `settle`.
- 6.3 `Dock/Negotiation.swift`: `Negotiation`, `OfferMessage`, `NegotiationSource`, `FakeNegotiationSource`, `OfferScheduler`.
- 6.4 `SlimCity/SlimCity/ViewModel/DockService.swift` (symlinked into AppLogic): `DockRecord`, `DockService.afterSync`, and the screen actions `send`, `accept`, `counter`, `decline`, `cancelNegotiation`, `cancelContract`.
- 6.5 `LiveSyncCoordinator.dock` hook in `apply`; `OvernightReport.contracts`; `SyncReport.dockNotices`.
- `DayKey.stamp` and `init?(stamp:)` are now public.
- Decisions 44 to 57 in `implementation-decisions.md`.

## Tests

| Package | Result |
|---|---|
| SlimCityCore | 401 pass, 0 fail (372 before; 29 new: `PartnerSourceTests` 9, `ContractEngineTests` 10, `NegotiationTests` 8, `OvernightReportTests` 2) |
| SlimCityPersistence | 30 pass, 0 fail (unchanged) |
| SlimCityAppLogic | 245 pass, 0 fail (216 before; 29 new: `DockServiceTests` 25, `DockSyncHookTests` 4) |

## Not verified

- No Xcode build. `LiveSyncCoordinator.swift` and `DockService.swift` compile under SwiftPM (AppLogic) but the app target was not built.
- Not wired into `AppContainer`, so the running app has no Dock service yet (slice g). No notification kinds yet (7.5).
- "Deleting the Dock erases the record" is tested at store level (`deleteFeature`, which `CityViewModel.confirmDelete` calls for any feature). A test through `CityViewModel` was not written: the dock needs water, and Hall level 3 is out of reach of the all-plains test data.
- The crash window between saving the dock record and the city (decision 52) is reasoned, not tested.
