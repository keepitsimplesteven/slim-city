# Stockpile slice e: app logic

Branch `proto/7e-app-logic`, cut from `proto/7d-persistence`. Nothing pushed.

## Tasks
- 5.1 Sync coordinator: done. `LiveSyncCoordinator.apply` runs earning, then `ConstructionReplay` (earn, pull and food on one timeline), then logs the changes at their own times, then saves. The separate `FoodService.consume` call is gone. `SyncReport` and `CollectedPayload` report, per scaffold, earned and pulled amounts, and the stockpile gain.
- 5.2 Overnight sync: done. `lastOpenedDay`, `rolledOver`, and a Core `OvernightReport`. Tests: first open of a day gives a report, a second does not, 30 hour and 3 day gaps list every scaffold's gains and ready times, nothing gained gives none, the very first sync never rolls over.
- 5.3 Today's rings: done. `TodayRings` is filled from each sync's readings. `ResourceRingModel` has two laps, `dailyMax`, `stale`; gold has none. Tests: 40%, 100%, 130%, 150%, above 150%, goal 0, a new day resets.
- 5.4 View model: done. No affordability grey-out (`BuildMenuEntry.affordable` removed); `tooManyScaffolds` shows on the preview and has a message; `ConstructionMode` comes from a debug setting (default `.timed`, always `.timed` in release); status line, causes log, and `CollectedView` earned vs stock. The 3 old pay-at-placement tests are fixed to the new model; the 2 "work left" tests are removed with `WorkLeftText`.
- Extra (needed for correctness): every player intent settles the timeline first. See decision 2.

Decisions (9 items): "Slice e decisions" in `docs/prototype/implementation-decisions.md`.

## Commits
- `7022ceb` feat(core): add overnight report builder
- `2a1a8e2` feat(app): sync replays earn, pull and food; view model shows status, rings and causes
- `e2cc2a0` test(app): cover stockpile sync, overnight report, rings and status; update old tests
- `d36fc5c` docs(prototype): record stockpile slice e decisions
- plus this report

## Tests (run)
- Core: 247 pass.
- Persistence: 30 pass.
- AppLogic: 159 pass (compiles again).

## Build results
- iOS Simulator Debug build: BUILD SUCCEEDED. Command: `xcodebuild -project SlimCity/SlimCity.xcodeproj -scheme SlimCity -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath .build-sim/e -clonedSourcePackagesDirPath .build-sim/spm -IDEPackageSupportDisableManifestSandbox=1 -skipMacroValidation CODE_SIGNING_ALLOWED=NO OTHER_SWIFT_FLAGS='$(inherited) -disable-sandbox' build`. It compiled with three small view edits (see decision 8). The app was not launched or looked at.
- `scripts/deploy-device.sh`: did NOT run. It stopped at once: `SLIMCITY_DEVICE_ID: set SLIMCITY_DEVICE_ID or pass a UDID` (the variable is not set in this shell). No build, install or launch happened. Run it yourself with the variable set.

## Not verified
- Nothing was run on a simulator or the phone: no screens, no frame rate, no background wake, no real Health data.
- Views are only minimal (plain status line and causes in the scaffold sheet). Header rings, the "While you were away" card, the debug toggle and the new wording are slice f.

## Push and PR
```
git push -u origin proto/7e-app-logic
gh pr create --base proto/7d-persistence --head proto/7e-app-logic --title "feat(app): stockpile sync, overnight report, rings, status (stockpile slice e)"
```
