# Stockpile slice d: persistence

Branch `proto/7d-persistence`, cut from `proto/7c-core-earning-replay`. Nothing pushed.

## Tasks
- 4.1 Stored fields and schema bump: done. `lastPullAt`, `lastOpenedDay` and `todayRings` (new `TodayRings` type) are on `CitySnapshot` and `StoredCity`. The schema version was already bumped to 2 in slice a. The controller already wipes everything when the stored version differs, so no wipe code was added; a test proves an old-version save and its log are discarded and a fresh city loads with the new fields nil. `SnapshotMappingTests` and `PersistenceControllerTests` pass unchanged.
- 4.2 Log storage: done. Tests save and reload a log with `.pulled`, `.earned` and `.ready` (amounts, kinds, order, `since` filter) and check that replaying the reloaded log gives the expected city.

Decisions (5 items): "Slice d decisions" in `docs/prototype/implementation-decisions.md`.

## Commits
- feat(persistence): store last pull, last opened day and today's rings
- docs(prototype): record stockpile slice d decisions
- plus this report

## Tests (run)
- Persistence: 30 pass (22 before, 8 new in `StockpileStorageTests`).
- Core: 243 pass (unchanged).
- AppLogic: does not compile yet (slice c removed `WorkLeft` and changed `SyncResult`). Slice e fixes it.

## Not verified
- App target, simulator, device: not built. `scripts/deploy-device.sh` not run.
- An on-disk upgrade of a real old store (only the in-memory controller and the version-wipe path were tested).

## Push and PR
```
git push -u origin proto/7d-persistence
gh pr create --base proto/7c-core-earning-replay --head proto/7d-persistence --title "feat(persistence): store last pull, opened day and rings (stockpile slice d)"
```
