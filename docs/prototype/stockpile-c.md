# Stockpile slice c: core earning and replay

Branch `proto/7c-core-earning-replay`, cut from `proto/7b-core-construction`. Nothing pushed.

## Tasks
- 3.1 Food step: done. `FoodService.step(interval:state:food:data:)`; `consume` loops over it. `FoodServiceTests` pass unchanged; new test shows `consume` equals the same steps one by one.
- 3.2 Earning returns events: done. `EarningEngine.apply` returns `[EarnEvent]` and the new `PaidProgress`; no wallet credit, no `rawFills`/`barFills`/`assemble` fill. Caps, overflow hook, typed-in filter, `capReached` and the day-cap fix are kept. Timestamp rule: no samples gives `max(lastSyncAt, start of reading.day)`, never after `now` (example F tested). A workout split over two days pays each day its ring total.
- 3.3 Replay: done. `Game/ConstructionReplay.swift`. Tests: examples A, B, C, E, G; mid-gap fill frees its share; food reserve (pull and earn); 0 workers pull nothing; short stock shared; base weight 1 gives 3:2:1; instant mode; zero-length run; seeded property test (150 cases: stock never negative, `gathered <= cost`, resources in equal resources out).
- 3.4 Badges and helpers: done. `starved` badge (data row, predicate, optional `stock` argument), `ScaffoldStatus.waitingOn` and `etaHours`. `RealLifeWork`/`WorkLeft` deleted.

Decisions (14 items, read item 5 and 13): "Slice c decisions" in `docs/prototype/implementation-decisions.md`.

## Commits
- `2fcc47e` feat(core): earning returns timed earn events instead of filling bars
- `d811206` feat(core): add food step and construction replay
- `9cf8c5e` feat(core): add starved badge and scaffold status helpers
- `4ab30ce` docs(prototype): record stockpile slice c decisions
- plus this report

## Tests (run)
- Core: 243 pass.
- Persistence: 22 pass.
- AppLogic: does NOT compile. It uses `WorkLeft`, `SyncResult.state` and the old fill. Slice e fixes it, so there is no AppLogic count for this slice.

## Differences from the spec to review
- A short stock is shared by rate (workers x curve), not by plain worker count, so one long run equals many short runs (decision 5).
- `starved` needs an `hourglass` icon and wording review in slice f.

## Not verified
- App target, simulator and device: not built. The app is broken until slices e and f. `scripts/deploy-device.sh` not run.
- No test of the sync coordinator wiring (slice e).

## Push and PR
```
git push -u origin proto/7c-core-earning-replay
gh pr create --base proto/7b-core-construction --head proto/7c-core-earning-replay --title "feat(core): earning events, replay and starved badge (stockpile slice c)"
```
