# Stockpile construction: the 7-branch stack

Feedback 1, bullet 8. Spec: `.kiro/specs/stockpile-construction/` (`design.md`, `tasks.md`). Decisions: "Stockpile construction" in `docs/prototype/implementation-decisions.md`. Nothing is pushed.

## Stack order (each branch is cut from the one before)

| # | Branch | Base | Head | What | Report |
|---|---|---|---|---|---|
| a | `proto/7a-construction-data` | `proto/6-feedback-1` | `28c9c6a` | Decisions, `game-data.json` schema 2 | `stockpile-a.md` |
| b | `proto/7b-core-construction` | 7a | `79714e5` | Allocator, free placement, scaffold cap, instant mode, refunds | `stockpile-b.md` |
| c | `proto/7c-core-earning-replay` | 7b | `bc8ddee` | Earn events, replay, food step, starved badge | `stockpile-c.md` |
| d | `proto/7d-persistence` | 7c | `9453e1f` | Saved last pull, opened day, rings | `stockpile-d.md` |
| e | `proto/7e-app-logic` | 7d | `b018403` | Sync order, overnight report, rings model, view model | `stockpile-e.md` |
| f | `proto/7f-app-views` | 7e | `021bfad` | Header rings, overnight card, building scale, debug toggle | `stockpile-f.md` |
| g | `proto/7g-sim-verify` | 7f | see `git rev-parse --short proto/7g-sim-verify` | Scenario tests, economy sim, this README | `stockpile-g.md` |

`proto/6-feedback-1` itself is not pushed yet either. Push it first if it is not on the remote.

## Push and PR commands

```
git push -u origin proto/7a-construction-data
gh pr create --base proto/6-feedback-1 --head proto/7a-construction-data --title "feat(core): stockpile construction data (slice a)"

git push -u origin proto/7b-core-construction
gh pr create --base proto/7a-construction-data --head proto/7b-core-construction --title "feat(core): free placement, scaffold cap, instant mode (slice b)"

git push -u origin proto/7c-core-earning-replay
gh pr create --base proto/7b-core-construction --head proto/7c-core-earning-replay --title "feat(core): earning events, replay and starved badge (slice c)"

git push -u origin proto/7d-persistence
gh pr create --base proto/7c-core-earning-replay --head proto/7d-persistence --title "feat(persistence): store last pull, opened day and rings (slice d)"

git push -u origin proto/7e-app-logic
gh pr create --base proto/7d-persistence --head proto/7e-app-logic --title "feat(app): stockpile sync, overnight report, rings, status (slice e)"

git push -u origin proto/7f-app-views
gh pr create --base proto/7e-app-logic --head proto/7f-app-views --title "feat(app): rings, overnight card, building scale (slice f)"

git push -u origin proto/7g-sim-verify
gh pr create --base proto/7f-app-views --head proto/7g-sim-verify --title "test: stockpile scenarios, economy sim, verification (slice g)"
```

Each PR shows only its own slice because its base is the branch before. If you merge the stack bottom-up and GitHub deletes the base branch, retarget the next PR to its new base.

## Test counts at the top of the stack
Core 251, Persistence 30, AppLogic 163. Simulator Debug build and device deploy both succeeded on slices e, f and g. Slices b to d on their own leave the app target broken; it builds again from slice e.

## What to check on the phone
1. Header rings against the watch: food = move (red), wood = exercise (green), stone = stand (blue); a second lap to the daily max.
2. The "While you were away" card after a real night: does it open on the first open of the day, and are the numbers right?
3. A workout that crosses midnight: compare each day's ring total with the sum of its samples.
4. The "Instant build" switch in the debug panel (off by default).
5. Frame rate with 3 scaffolds open.
6. Buildings drawn at 90%: does the gap read well? `art.buildingScale` is data.
7. The scaffold sheet: rings, status line and the "Latest" list. Wording in `stockpile-f.md`.

## Owner questions carried forward (design section 8; each is data or a small change)
These are the author's defaults. Items 5 and 7 you already confirmed.
1. The scaffold cap counts upgrades and the Hall. All scaffolds share 3 slots. (default)
2. Food reserve: people eat first. Earned food tops up the next interval's need before scaffolds get any, and workers never pull below it. (default)
3. Cancel refunds what is on the scaffold, not the full cost. (default)
4. Base weight 0: a scaffold with no workers gets no earned share. A data lever (`scaffoldBaseWeight`). (default)
5. Old saves are wiped on the schema bump. (confirmed)
6. A finished build still needs a tap to open, also in instant mode. (default)
7. `pullPerDay` starts at each resource's base at a 100% ring. (confirmed) It was not tuned; the sim findings are in `stockpile-g.md`.

Questions that came up while building, with the choice I made:
- A short stockpile is shared by pull rate (workers x curve), not by plain worker count, so a long replay equals many short ones (slice c, decision 5). Say if you want the literal worker weight.
- The `starved` badge icon is the SF Symbol `hourglass`; wording "Waiting for resources." needs your review.
- `TodayRings` lives in Persistence; it can move to Core if you prefer.
- Player intents settle the construction timeline first (slice e, decision 2). It adds replays on every tap, so check it feels fine on the phone.
- Sim finding to decide on: wood is the bottleneck in every plan, gold and food pile up. That is a balance question for the owner; `pullPerDay` and costs are data.
