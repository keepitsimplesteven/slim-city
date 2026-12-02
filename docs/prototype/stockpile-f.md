# Stockpile slice f: app views

Branch `proto/7f-app-views`, cut from `proto/7e-app-logic`. Nothing pushed. Styling is plain on purpose: slots and behavior only.

## Tasks
- 6.1 Build menu and scaffold sheet: done. No cost grey-out; a cap message under the carousel; the sheet shows per-resource rings, one status line, a "Latest" causes list and the worker +/-; the `starved` badge shows an hourglass.
- 6.2 Header rings: done (`ResourceRingView`): two laps, red/green/blue, faint when stale; none for gold. Daily max is a full second lap.
- 6.3 "While you were away": done, as a section in the Daily summary sheet; it opens on a roll-over sync and replaces the collected modal that time. Nothing shows when the report is empty.
- 6.4 Debug toggle: done. "Instant build" in the debug panel, off by default, debug builds only.
- 6.5 Copy: done (strings below).
- 6.6 Buildings drawn 10% smaller: done, from `art.buildingScale` (0.9).

Decisions (7 items): "Slice f decisions" in `docs/prototype/implementation-decisions.md`.

## Commits
- `5729f5a` feat(app): draw buildings at art.buildingScale and show the starved badge
- `121db98` feat(app): add resource rings to the header
- `0c24859` feat(app): overnight card, scaffold cap message, status log and instant build toggle
- `ccc5b74` docs(data): reword the rings and no-workers hints for the stockpile model
- plus decisions and this report

## Tests (run)
- Core: 247 pass. Persistence: 30 pass. AppLogic: 163 pass (4 new: overnight card route, overnight text, no-roll-over modal, cap flag).

## Simulator and device
- iOS Simulator Debug build: BUILD SUCCEEDED (`generic/platform=iOS Simulator`, `CODE_SIGNING_ALLOWED=NO`).
- Simulator screenshots, same 30-building stress scene (launch argument `-slimcityStress`, iPhone 18 Pro), before (slice e build) and after (this slice). Files are git-ignored: `/Users/stevenalbers/projects/kiro-workspace/slim-city-proto/sim-screenshot-stockpile-before.png` and `/Users/stevenalbers/projects/kiro-workspace/slim-city-proto/sim-screenshot-stockpile-after.png`. I looked at both: in the after image the buildings are smaller with visible gaps, and the three header rings show (faint, since the scene has no ring data). Markers still sit on the buildings.
- `scripts/deploy-device.sh` (run with `~/.zshrc` sourced): BUILD SUCCEEDED, app installed on the phone, launch command returned "Launched application". I did not see the phone screen.

## Strings changed, for your review
- Hint `rings`: was "Each ring is one resource this building needs. Closing the matching ring in real life fills it." Now "Each ring is a resource this build needs. Workouts fill it first, and workers carry stock to it over time."
- Hint `scaffoldNoWorkers`: was "This build has no workers, so it will not fill. Open it and add one with +." Now "This build has no workers, so nothing moves onto it. Open it and add one with +."
- Badge `starved` (data, slice c): "Waiting for resources."
- New in code: "Needs a worker", "Waiting on: ...", "About N h left at this pace", "Under 1 h left at this pace", "+N X from workouts", "N X from stock", "Latest", "While you were away", "To the stockpile: ...", "ready at HH:mm", "Too many builds at once. Finish one first.", "Instant build" and its note, and the cancel dialog "What is on this build goes back to your stockpile."

## Not verified
- On the phone: whether the header rings match the watch, the overnight card after a real night, a workout across midnight, the instant toggle, and the frame rate with 3 scaffolds. No tap-through was done on the simulator or the phone, so the sheets, the overnight card, the cap message and the debug toggle were built and unit-tested (models only) but never seen.
- The placement ghost scaling (box at 90%) was not looked at.
- A scaffold's rings, status line and causes list were not seen on screen.

## Push and PR
```
git push -u origin proto/7f-app-views
gh pr create --base proto/7e-app-logic --head proto/7f-app-views --title "feat(app): rings, overnight card, building scale (stockpile slice f)"
```
