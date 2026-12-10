# Stack 4: UI slots and first-run flow

Branch `proto/4-ui-slots`, cut from `proto/3-sync-app-core`. Worktree: `/Users/stevenalbers/projects/kiro-workspace/slim-city-proto`. Nothing pushed. Slots and behavior only: system controls, no styling choices.

## Tasks done

| Task | What exists | Checked by |
|---|---|---|
| 5.3 City screen frame | `HeaderView`: four whole-number resources, people used/total, sync-age icon, gear. Footer Build and Edit. Debug corner button (DEBUG only). Red food at or below 0 | Model tests; simulator render of the intro only |
| 5.4 Popovers | Resource popover under its number ("x collected today, y% remaining" or "Daily max reached", no base-rate line). Cap color name from data. People popover (food per interval, free and working with food, "Build a house for more people"). Sync popover "Last synced xx ago", icon fades after `syncFadeMinutes` | 8 tests |
| 5.5 Collected modal | Centered: gains (cut off), food eaten, "Daily max reached" per resource, time since last. Nothing on an empty sync. Minimal "+N" form behind `hud.payoutForm`, merging close syncs | 7 tests |
| 5.6 Build carousel | Bottom bar replacing the footer. Locked entries keep a lock and Hall level. Current cost, no effort. All-locked case | 3 tests |
| 5.7 Placement and edit controls | Rotate, Confirm, Cancel (placement) and Rotate, Done, Delete with a second press (edit) float on the building via `CameraRig.screenPoint`. Tap a cell moves the footprint. Footer Edit picks a building. One building at a time, others locked | 8 tests |
| 5.8 Building sheet | One sheet, bodies: scaffold, ready, open, stub, and open plus upgrade progress part (and ready-upgrade above the card). Rings, "x of y", work left, workers +/-, Cancel with warning, effects, people +/-, Edit, Upgrade menu with reasons. Scrolls to the badge's part. Empty `FeatureRegistry` | 9 tests |
| 5.9 Badges and rings | Data-driven badges (several at once, tap opens the sheet at its part), one ring per cost resource, one head per worker, floating on buildings and following pan and zoom | 5 tests |
| 5.10 Dialog, drawer, hints, Settings | Reusable `DialogBox` (text, optional portrait, tap to continue; hint mode: Got it, Don't show tips) with a pulsing outline on the hint target. Reusable `BottomDrawer`. Settings sheet (Show tips, Show all tips again only). Debug reset of seen hints | 4 tests |
| 5.11 First run | Intro screen from the data script (once per install), Health ask, ghost Hall, Confirm places it by the script's Hall start (default `done`; `scaffold` by data change), sync right after, notification ask drawer after the first scaffold, blocked screen. Saved city skips it all | 7 tests |
| 5.12 Sync wired to screen | Payout to modal or "+N", ready to badges and notifications, food to header, badges and hint | 3 tests |

## Commits since stack 3

```
2a386a8 feat(app): add popover, sheet, first-run and payout models to the view model
2050104 feat(app): add header, popovers, collected modal, carousel, sheet, overlays and first run
(this branch tip) docs(prototype): log stack 4 implementation decisions
(this branch tip) docs(prototype): add stack 4 report
```

## Build, test and deploy results

| Check | Result |
|---|---|
| `SlimCityCore/scripts/test.sh` | 180 tests in 16 suites, passed |
| `SlimCityPersistence/scripts/test.sh` | 22 tests in 2 suites, passed |
| `SlimCityAppLogic/scripts/test.sh` | 128 tests in 21 suites, passed (79 after stack 3) |
| `xcodebuild` scheme SlimCity, iOS Simulator, Debug | **BUILD SUCCEEDED**, no warnings in app code |
| Simulator run (iPhone 17, Debug build) | The app launched. A screenshot, taken after the shaders compiled, shows the intro screen: "Slim City", the script's read-only text, and the "Allow Health access" button. The first screenshot, taken too early, was blank |
| `scripts/deploy-device.sh 00008160-000640611ED0000A` | Build succeeded, installed, **launched** on Steven's iPhone (first try; the phone was unlocked this time) |

## What could not be verified

- **Anything past the intro screen was not clicked through.** No taps were driven in the simulator or on the phone, so these are tested by logic only: the Health ask, the ghost Hall and its on-building controls, the carousel, sheets, popovers, collected modal, dialog outline, drawer, Settings, badges and rings. They compile and their view-model behavior is tested.
- **Overlay positions.** Controls, badges and rings are placed by projecting the footprint center with `CameraRig.screenPoint`. The math is tested (round trip with the tap math). Whether they land on the buildings on screen was not looked at.
- **Pulsing outline on the hint target** (anchor lookup) and **popover adaptation on iPhone**: compiled, not seen.
- **HealthKit, background wake, real notifications:** still need the phone with data, as in stack 3. The app was launched on the phone but I cannot see its screen.
- **The simulator has no Health data.** After the intro the app would show the blocked screen once the Hall is placed, unless the debug fake feed is on (debug panel, "Use fake feed").
- Release build and watch scheme were not rebuilt in this stack (no change to those paths except shared files; the Debug simulator build passed).

## Known gaps (stack 5 or the owner)

- Art is still boxes. No stage models or shared scaffold look (6.1 to 6.4).
- The upgrade menu content beyond the data is the later ticket.
- Delete during edit uses a second press of "Delete?". The owner's "double dare" wording is still read as a double confirm (open question 15).
- The Settings route's Done button and sheet dismiss are the only Settings controls, as the spec wants. The debug panel is a plain form.
- Phase 6.5, 7.x (steering file update, hooks check, full headless pass, device pass, tuning) are for stack 5.

## Notes for stack 5

- The Views live in `SlimCity/SlimCity/Views/`, one slot per small view. Pure models are in `ViewModel/PresentationModels.swift` and are symlinked into the `SlimCityAppLogic` harness.
- All choices are in `docs/prototype/implementation-decisions.md` (section "stack 4").
