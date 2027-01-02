# Town buildings, slice c: Missions, Core

Branch `town/c-missions-core`, cut from `town/b-marketplace` at `fec691d`. Tasks 3.1 to 3.3 of `.kiro/specs/town-buildings/tasks.md`.

## What changed

- 3.1 `SlimCityCore/Sources/SlimCityCore/Missions/MissionEngine.swift`: `MissionTotals`, `MissionSlot`, `MissionState`, `MissionRecord` (with `MissionFlag`) and `MissionEngine.roll`.
- 3.2 `MissionEngine.slots`, `settle`, `collect`, `MissionError`. Reward is `rewardBase x tierMultiplier x multiplier`, halves up.
- 3.3 `MissionRecord.pruned` (log retention) and `MissionRecord.keepingOnly(day:)` (board delete keeps today's flags).
- Tests: `SlimCityCore/Tests/SlimCityCoreTests/MissionEngineTests.swift`.
- Decisions 19 to 25 in `docs/prototype/implementation-decisions.md`.

## Tests

| Package | Result |
|---|---|
| SlimCityCore | 357 pass, 0 fail (342 before; 15 new) |
| SlimCityPersistence | 30 pass, 0 fail (unchanged) |
| SlimCityAppLogic | 203 pass, 0 fail (unchanged) |

## Not verified

- No Xcode build and no device run (`scripts/deploy-device.sh` not run; this slice is Core only).
- Nothing uses the engine yet: Health reads (slice d), the model, the delete rewrite wiring and `missionBoard` registration come later.
- The multiplier source from `EarningEngine.Breakdown` is not wired (task 4.3).
