# Debug feed fix

Branch `proto/8-debug-feed`, cut from `proto/7g-sim-verify`. Local only.

## Root cause
- `CityViewModel.debugAdd` only added to the wallet. It skipped the earn and replay path, so scaffolds never advanced.
- "Add fake progress" wrote ring totals into the fake feed. The normal sync pays those through `EarningEngine.apply`, which caps at 1.5 of a ring and records paid progress. Past the cap, nothing paid. It also only worked with "Use fake feed" on, and it replaced the real feed.

## Changes
- Core (`#if DEBUG`): `EarningEngine.debugEvents(fraction:at:day:log:data:)` gives earn events priced like real progress (same rule base, adds, multiplier). No cap, no paid progress.
- `CityViewModel.debugEarn(_:)`: runs the events through `ConstructionReplay` (earned-first split to scaffolds, pull, food), logs the `earned`/`pulled`/`ready` changes, saves. `debugAdd` now builds one event and calls it.
- `DebugActions.addFakeProgress(_:data:)` builds events and calls `debugEarn`. It works next to the real feed. The panel button is no longer tied to the fake feed toggle.
- Not counted: paid progress, caps, ring fractions, daily max, overnight report, collected totals. Real feed readings still pay by difference. Nothing is held between launches, so replay stays deterministic.
- All debug code is under `#if DEBUG`; release builds have none of it.
- Decisions logged in `implementation-decisions.md` under "Debug feed fix".

## Tests
- Core 254 pass (3 new, `DebugIncomeTests`: past-cap pays, scaffold fills, zero pays nothing).
- Persistence 30 pass.
- AppLogic 164 pass (`DebugActionsTests` rewritten: fake progress past the cap, paid progress untouched, scaffold fills before the stockpile).
- iOS Simulator Debug build: succeeded (build only, not run).
- `scripts/deploy-device.sh`: build, install and launch all reported success.

## Not verified
- No one looked at the phone. The debug panel flow on device was not tried.
- Tests were written together with the code; I did not run them against the old code first.
- Edge: with 0 workers on a scaffold, earned resources go to the stockpile (base weight is 0). Same as real earnings.

## Push
```
git push -u origin proto/8-debug-feed
gh pr create --base proto/7g-sim-verify --head proto/8-debug-feed
```
