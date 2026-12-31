# Live progress

Building progress used to move only at a sync. While the app is open, it now redraws every 2 seconds as the progress would be at that moment.

## What changed
- `SlimCityCore/.../Game/ConstructionProjection.swift` (new): `hasOpenScaffold`, `project` (replay with no events on a copy; nil when nothing is open, in instant mode, or `from >= to`) and `Result.display(over:)`.
- `CityViewModel`: `projectedDisplay` (private), `displayState`, `tickProjection()`, `clearProjection()`. `state.didSet` clears the projection.
- `AppContainer`: 2 second loop while `appIsActive`; skips while syncing; a projected finish calls `syncNow()` at most every 30 seconds.
- Views now read `displayState` for: header stock numbers, building sheet (`BuildingSheetView`), in-scene rings (`SceneOverlays`), scaffold status line.
- Not written by a tick: `state`, wallet, `lastPullAt`, `food`, log, store.

## Cost of a tick
- No open scaffold (or first run, stress scene, syncing): one pass over the buildings, or nothing.
- With open scaffolds: one `ConstructionReplay.run` over the time since `lastPullAt` (at most the time since the last sync or intent) plus one copy of the state. Measured in a debug build, 30 open scaffolds over 30 minutes: about 3 ms per call (test prints it; asserts under 50 ms). Release is faster.
- SwiftUI redraws the views that read `displayState` once per tick. The 3D scene does not.

## Tests
- Core `ConstructionProjectionTests` (5): projection equals the replay at t; ticks leave the base state unchanged; nil with no open scaffold, in instant mode, or no elapsed time; a finishing scaffold is listed but not marked ready; 30-scaffold timing.
- AppLogic `LiveProgressTests` (4): ticks leave state, `lastPullAt`, the saved city and the log unchanged; a real sync after 30 ticks saves the same city as a sync without ticks; a projected finish is reported and nothing becomes ready or gets a "!"; no scaffold means no projection.
- Headless results: Core 415 passed / 0 failed; AppLogic 261 passed / 0 failed; Persistence 30 passed / 0 failed.

## Not verified
- I cannot see the bars move. Nobody ran the app on the phone to watch it. The device build result is in the PR.
- The 2 second loop, scene-phase start and stop, and the throttled sync run only in the app target; no test drives them.
- Measured the pure function in a debug build, not battery or frame rate on the phone.
- A long gap since `lastPullAt` (app open for hours with no sync) makes each tick replay that gap; not measured.
