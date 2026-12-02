# Stockpile slice a: decisions and data

Branch `proto/7a-construction-data`, cut from `proto/6-feedback-1`. Nothing pushed.

## Tasks
- 1.1 Decisions: done. See "Stockpile construction" in `docs/prototype/implementation-decisions.md`.
- 1.2 Data: done. `game-data.json` schema 2 with the new `construction` fields (incl. `pullPerDay`), `art.buildingScale`; `assemble` and `alternativeFillRules` removed. `GameData` types and six named validation errors, each with a failing-copy test. `GameDataTests`, `HooksTests`, `EarningEngineTests`, `DaysTests` updated.

## Commits
- `576bdb0` feat(core): add stockpile construction data and validation
- `82f0ba1` test: follow schema v2 and removed assemble factor
- `fadaeaf` docs(prototype): record stockpile construction decisions
- plus this report

## Tests (run, all pass)
Core 197, Persistence 22, AppLogic 140.

## Notes
- The old fill path stays until slice c. Without `assemble` it fills at half speed, so a few old test numbers changed (transitional).
- The app target build is broken from this slice until slice e (AppLogic) and f (views). I did not run it.

## Not verified
Xcode, simulator and device builds. `scripts/deploy-device.sh` was not run (not a feature slice yet; app does not build).

## Push and PR
```
git push -u origin proto/7a-construction-data
gh pr create --base proto/6-feedback-1 --head proto/7a-construction-data --title "feat: stockpile construction data (slice a)"
```
