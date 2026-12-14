# Stack 3: live sync, router and view model

Branch `proto/3-sync-app-core`, cut from `proto/2-engines-persistence`. Worktree: `/Users/stevenalbers/projects/kiro-workspace/slim-city-proto`. Nothing pushed.

## Tasks done

| Task | Result | How it was checked |
|---|---|---|
| 4.1 Extend Health reads | `HealthKitService` reads ring totals and goals (Move, Exercise, Stand), active energy, exercise, steps and stand-hour samples with start and end, typed-in flag, daily steps. `HealthDataProviding` returns `HealthDay`. Fake provider added | App compiles. Pure mapping tested. Real reads **not run** |
| 4.2 Background delivery and entitlement | Hourly delivery on the sample types, observer calls `onWake`. Entitlement `com.apple.developer.healthkit.background-delivery` added | Device build signed and installed with it. Wake behavior **not observed** |
| 4.3 `SyncInput` adapter | `SyncInputAdapter` (pure). `ActivityGrant`, `GrantRecordStore`, `UserDefaultsGrantRecordStore` removed. "Pay only the difference" is Core's paid progress | 5 unit tests (one runs through the Core engine) |
| 4.4 `LiveSyncCoordinator` | Read, adapt, `Days.prepare`, `EarningEngine`, food walk, log, save, prune. `DailyClaimCoordinator`, claim HUD, `ResourceMode` and the two wallets removed | 10 unit tests with in-memory SwiftData and the fake feed. Real Health **not used** |
| 4.5 Notification service | `NotificationService` protocol, pure `NotificationLimiter` and `NotificationPlanner`, `UserNotificationService` | Limiter: 6 tests. The system service **not run** |
| 4.6 Debug tools | Fake progress (inside today), add resources, reset all, reset seen hints, fake-feed switch. All `#if DEBUG` | 2 + 3 tests (debug actions, fake feed), view model debug intents in the 19 |
| 4.7 Blocked state | `HealthAccessCheck`; coordinator returns `.blocked`; router blocked route; re-check on every foreground | 5 + 2 tests (rule, coordinator, view model). Real Health prompts **not run** |
| 5.1 Router | `Router`, `Route`, `SheetPart`, `DrawerContent`, empty `FullScreenRoute` | 4 tests |
| 5.2 View model | `CityViewModel` on `CityState` and the Core engines (preview, edit mode, sheet intents, collected payload, hint queue, header, carousel) | 19 tests |

Also done so the app compiles: grid mapper on Core bounds, scene on footprints and growing ground, a bare `CityScreen` and `RouteHost`, `AppContainer` rewired, watch relay types kept in `LegacyLedgerTypes.swift`, watch payload and watch face mapped to wood.

## Commits since stack 2

```
58e7076 feat(app)!: read rings, samples and steps from Health and map them to SyncInput
d6a3a0c feat(app): add live sync coordinator and notification service
88eb36b feat(app): add router, view model, debug tools and city screen frame
18beca7 feat(core): make SyncResult and FoodReport constructible from the app layer
7a004e0 test(app): rewrite the app-logic harness for live sync, router and view model
15da2ff docs(prototype): log stack 3 implementation decisions
```

The first three commits were built together, not one by one. Only the tip of the branch is known to build.

## Build and test results

| Check | Result |
|---|---|
| `SlimCityCore/scripts/test.sh` | 180 tests in 16 suites, passed |
| `SlimCityPersistence/scripts/test.sh` | 22 tests in 2 suites, passed |
| `SlimCityAppLogic/scripts/test.sh` (new) | 79 tests in 12 suites, passed |
| `xcodebuild` scheme SlimCity, iOS Simulator, Debug | **BUILD SUCCEEDED** |
| `xcodebuild` scheme SlimCity, iOS Simulator, Release | **BUILD SUCCEEDED** |
| `xcodebuild` scheme SlimCity Watch App, watchOS Simulator, Debug | **BUILD SUCCEEDED** |
| `scripts/deploy-device.sh 00008160-000640611ED0000A` | Build **succeeded**, signed, **installed** on Steven's iPhone. **Launch failed**: the phone was locked ("Unable to launch ... because the device was not, or could not be, unlocked") |

Build command used (same flags as `deploy-device.sh`): `xcodebuild -project SlimCity/SlimCity.xcodeproj -scheme SlimCity -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath .build-sim/sim -clonedSourcePackagesDirPath .build-sim/spm -IDEPackageSupportDisableManifestSandbox=1 -skipMacroValidation CODE_SIGNING_ALLOWED=NO OTHER_SWIFT_FLAGS='$(inherited) -disable-sandbox' build`. The script's own env var `SLIMCITY_DEVICE_ID` was not set in this shell, so the UDID was passed as an argument.

The device install replaces the app on the phone. The new build deletes an old pre-MVP save on first launch (R16.9).

## What could not be verified

- **Launch and anything on the phone.** The app is installed but never ran. Unlock the phone and tap the app, or run `xcrun devicectl device process launch --device 00008160-000640611ED0000A com.stevenalberspersonalteam.SlimCity`.
- **HealthKit reads, the authorization ask, goals, stand and step samples:** need a device with data. Written to the API but never executed.
- **Background delivery wake** (about hourly, phone locked): not observed.
- **Notifications** (permission drawer, sending, limits on a real clock): not run. Only the limiter rule is tested.
- **"Blocked" with real Health:** only the rule on fake data is tested.
- **The scene:** boxes, highlight, tap-to-cell, ground growth are compiled, not looked at, not run in a simulator.
- **The old on-disk store recovery** (a store the new schema cannot open) is untested.

## What is left for the UI stack (stack 4)

The iOS app builds and has a working but bare screen. Left: 5.3 header slots, 5.4 popovers, 5.5 collected modal design, 5.6 carousel design, 5.7 on-building controls, 5.8 real building sheet bodies and the upgrade menu, 5.9 badges and rings drawn on buildings, 5.10 dialog box, drawer and Settings sheet (the Settings route is a stub), 5.11 first-run flow (intro screen, Health ask order, ghost Hall; today the app asks for Health on launch with no intro), 5.12 wiring checks. Art (phase 6) is untouched: buildings are boxes.

Known gaps in the bare frame: the footer Edit button edits the first building in the list (no way to pick one except the sheet's Edit button); the debug panel has no way to show the log; the notification drawer text is a placeholder.

## Notes for later stacks

- The container runs one sync on launch and on each return to the foreground, and one per background-delivery wake. The view model's `handle(_:)` returns the notification kinds; the container applies the limiter.
- `CityViewModel` is the only writer of the city, log and paid progress besides the coordinator. Both save through `PersistenceController`.
- All choices are in `docs/prototype/implementation-decisions.md` (section "stack 3").
