# Stockpile slice g: scenarios, economy sim, verification

Branch `proto/7g-sim-verify`, cut from `proto/7f-app-views`. Nothing pushed. `pullPerDay` was NOT tuned; the sim only reports.

## Tasks
- 7.1 Scenario tests: done. `SlimCityCore/Tests/SlimCityCoreTests/StockpileScenarioTests.swift`, 4 tests.
  - The owner's story: three scaffolds with 2, 1 and 0 workers, a 30 wood workout 2 h into a 10 h gap, the app opened at the end. Checks the bars, the stockpile (77.2 wood), the ready times (A at 1.6 h, B at 2 h), that the 0-worker scaffold gets nothing, and the overnight report. The same story in one run or ten one-hour runs gives the same city.
  - Instant mode: the cost leaves the stockpile, the building is ready, nothing pulls, a short wallet is refused.
  - A workout across midnight: each day pays its own ring total, day 2 with no samples is stamped at midnight, a repeat sync pays nothing.
- 7.2 Economy sim: done. The sim was in the repo (`docs/wayfinder/prototypes/11-economy/sim.py`, data in `data.json`). I added `sim_stockpile.py` beside it (the old sim is untouched, so the old tables still reproduce). It uses the same personas, plans and costs, and reads `pullPerDay`, `maxOpenScaffolds`, `scaffoldBaseWeight` and the food reserve from `game-data.json`. Output: `stockpile-output.txt` and a day-by-day log `stockpile-log-normal-builder.txt`. Run `python3 sim_stockpile.py` (table) or `python3 sim_stockpile.py --log normal builder 5`.
- 7.3 Verify and deploy: done, see below. The final report for the whole stack is this file plus `docs/prototype/stockpile-README.md`.

## Commits
- `d3a8337` test(core): add stockpile scenario tests
- `a5a168a` docs(economy): add stockpile construction sim and its output
- plus decisions and these docs

## Tests (run)
- Core: 251 pass. Persistence: 30 pass. AppLogic: 163 pass.

## Simulator and device
- iOS Simulator Debug build: BUILD SUCCEEDED.
- `scripts/deploy-device.sh` (with `~/.zshrc` sourced): BUILD SUCCEEDED, app installed and launched on the phone. I did not see the phone screen.

## Sim findings (28 days, 30 seeds, perfect play, hour steps; old model = `sim.py` on the same data)

| Player / plan | Hall 2 day (old) | Hall 3 day (old) | Hall 4 (old) |
|---|---|---|---|
| normal / builder | 6.0 (7.8) | 16.2 (19.0) | day 26.7 in 26 of 30 runs (never) |
| normal / hoarder | 6.0 (7.8) | 14.3 (17.2) | day 26.0 in 29 of 30 (never) |
| hard / builder | 6.0 (6.0) | 13.1 (13.9) | day 19.1 in 30 of 30 (26.8 in 25) |
| light / builder | 10.6 (17.8) | not reached (not reached) | not reached |

- **Faster everywhere.** Placing is free and workers pull while earnings land, so Hall 2 comes 2 to 7 days earlier and Hall 3 about 3 days earlier. Normal players now reach Hall 4 near day 26; they never did before. Only the light player is still far from Hall 3.
- **Bottleneck material: wood.** In every plan, scaffolds with workers wait on an empty wood stockpile for 240 to 480 scaffold-hours per run. Food is second for the builder plan (50 to 76 hours). Stone and gold are almost never short (gold only for the hard builder, 178 hours). The hard players end with 0 wood in stock.
- **Hoarding.** Gold ends at 230 to 500 for normal and perfect players, 360 to 410 for light: it is earned and not used. Stone stays near 90 to 105. The economy plan hoards food (2,800 normal, 4,060 hard): farms outrun what the plan needs.
- **Stalls.** Light players have 370 to 410 scaffold-hours with no worker per run. Cause: when food runs short, the rescue rule puts people on farms and the open scaffolds get none, so they take no earned share and pull nothing. Light also hits the 3-scaffold cap on 4 to 5 days.
- **Spam.** None. The average number of open scaffolds is 1.0 to 1.7 of 3, and the cap binds on 0 to 6 days of 28 (6 for the perfect hoarder plan). Free placement did not lead to piles of scaffolds with these plans.
- **Hunger numbers are not comparable to the old sim.** This sim eats every hour, earnings come 06:00 to 20:00, and day 1 starts with 0 food, so overnight and day 1 count as hungry. The builder plan shows 4 to 5 hungry days (old: 0). Treat it as a sign that food needs a reserve overnight, not as a measured regression.

## Caveats for the sim
Hour steps, perfect placement at day start, income paid in 15 equal events, Hall bars equal to the Hall cost, food rescue as in the old sim. Day-by-day: `stockpile-log-normal-builder.txt`.

## Not verified
- On the phone: whether the header rings match the watch, the overnight card after a real night, a workout across midnight, the instant toggle, frame rate with 3 scaffolds. See the checklist in the README.
- The sim is a model of the rules, not of real play.
- I did not watch the phone or tap through any new screen on the simulator.

## Push and PR
```
git push -u origin proto/7g-sim-verify
gh pr create --base proto/7f-app-views --head proto/7g-sim-verify --title "test: stockpile scenarios, economy sim, verification (stockpile slice g)"
```
