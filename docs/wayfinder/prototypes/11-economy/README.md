# Economy sim, round 1 (throwaway)

Run: `python3 sim.py` (table over 30 seeds) or `python3 sim.py --log normal builder 5` (day-by-day log of one run, seed 1).
All numbers live in `data.json`. Round 1 output: `round1-output.txt`. Round 2: `round2-output.txt` and `round2-log-normal-builder.txt`.

## What it models
- Players close rings at a fixed share each day: light 0.5, normal 1.0, hard 1.5, extreme 2.0.
- Pay: `(base + building adds) x progress x worker multipliers`. Progress is capped at 1.5 (or the half-rate overflow, `overflow.enabled`, up to 200%).
- A scaffold pays its cost up front. Each cost resource then has a bar. Bar fill per day = base x progress x 2 x worker curve. Bars ignore building adds and multipliers.
- Hall upgrades cost no resources. Their bars use the `hall.effort` numbers.
- Construction workers: 1 from the start, +1 per Carpenter. They come out of the same people pool.
- Templates are ordered move lists in `data.json`. A step waits until it is unlocked and affordable.
- A scaffold placed at the start of a day gets that day's progress. A finished build opens at the start of the next day.

## Round 1 reading (normal player, 28 days)
- The Hall bars are the gate. Most blocked days are "locked", waiting on the next Hall level. A normal player with the builder plan reaches Hall 2 on day 8, Hall 3 on day 16 and Hall 4 on day 26. Nobody reaches Hall 5 in 28 days.
- Gold piles up: 25,000+ unspent at the end. Base 1,000 a day against costs of 300 to 900 makes gold close to free.
- Wood, stone and food stay small next to gold. Wood is the only resource that ever blocks a placement.
- Food bites hard for a light player. With 12 people eating 24 a day each, a half ring does not cover it, so 26 of 28 days are hungry.
- A normal player is hungry on 16 days with the builder plan and 0 on the others. The builder plan has more houses than farms.
- The cap never bites for light, normal or hard players. The extreme player (200%) is capped on all 28 days.
- Idle construction workers are rare. People are the bottleneck only for the builder plan.

## Caveats
- Day steps, not hours. Food is eaten once a day here, not at intervals.
- Costs and effort are my guesses. This round shows shape, not final numbers.
- The sim places builds at day start with perfect play. Real players will be slower.

## Round 2 changes
- Bases are now food 100, wood 30, stone 12, gold 100 per full ring. Costs and Hall effort were scaled to match, so they are rough.
- Each ring varies per day around the player's average (sd 0.25), so a 50% player might do 75% move, 25% exercise. Results average 30 seeds. A `perfect` persona closes every ring at 100% every day, with no variance.
- Plans are priority lists. Each day the sim tries every step in order and skips locked ones. A step short on resources holds back the later steps.
- Side work: a new scaffold only starts if there is a construction worker for it (`limit_scaffolds_to_workers`). The Hall upgrade gets workers first, then other scaffolds get one each. With one construction worker, only the Hall moves. A Carpenter adds side work.
- Food rescue (stock behavior, `food_rescue` in the data): when food is under one day of eating, or the last day went hungry, farms get workers first, no new builds start except farms (up to 4), and the rest of the workers get what is left.

## Round 2 reading
- Perfect and normal players reach Hall 2 on day 7 to 8 and Hall 3 on day 15 to 20. A light player (50%) reaches Hall 2 only on day 18 to 20, and only some seeds make it.
- A light player is short on food on 5 to 7 days and in rescue on 14 to 19 days. Food is the thing that stops a light player.
- Gold still piles up (2,500 at the end for a normal player), even at 100 a day. Costs in gold are small. Next: either raise gold costs or cut the Bank/gold use.
- With one construction worker, side work barely happens. The Carpenter is the unlock for building while the Hall builds.

## Correction after round 2
There is no effort number. A Hall upgrade now pays `hall.cost` up front and its bars equal that cost (`data.json`, key `hall.cost`; it was `effort`). With the old effort values as costs, a normal player reaches Hall 2 on day 17 to 18, not day 8, because the cost must be saved first and people keep eating. The Hall costs need to come down in play tests or round 3. The tables above this section used the old rule.

## Round 4: Hall costs lowered
`hall.cost` is now level 2: food 200, wood 60, stone 24, gold 200. Level 3 is x2, level 4 x4, level 5 about x6.5. Output: `round4-output.txt`.
- Normal player: Hall 2 on day 8, Hall 3 on day 19 to 21, Hall 4 rarely in 28 days.
- Perfect player: Hall 2 on day 7, Hall 3 on day 17.
- Hard player (150%): Hall 2 on day 5, Hall 3 on day 10 to 13.
- Light player (50%): Hall 2 only around day 22, in 4 to 12 of 30 runs.

## Round 5: food eaten halved
People now eat 12 food a day (was 24). Hall costs went up x1.5 to keep a normal player at Hall 2 near day 8 (level 2: food 300, wood 90, stone 36, gold 300). Output: `round5-output.txt`.
- Light player (50%): Hall 2 around day 18 (was 22 and rare). Hungry days fall to about 1 and food rescue to about 4.
- Light player is now held back by wood and stone, not food.
- Floor: even with free food a light player needs about day 11, since bars fill from half-closed rings.

## Round 6: terrain and roads
Spec: `.kiro/specs/terrain-and-roads/`. `data.json` has a `placement` block and per-building `terrain` (`per_tile`, `tiles`) and `connected_mult`. Both sims read them through `building_bonus` in `sim.py`.
- **Rules in the sim.** Pay is `(base + adds) x progress x worker multipliers x connected multipliers`. In `terrain` mode a Farm adds 2 x 9 tiles, a Lumber mill 1 x 6, a Quarry 0.5 x 8, each times `cover`. A share of each type (`connected`) is connected and adds 1.5 per building. The Bank keeps its flat 10 gold and gets the connected 1.5. In `flat` mode the old numbers apply.
- **Run.** `python3 sim.py --totals` (one day, by hand). `python3 sim_stockpile.py --placement MODE COVER CONNECTED` (28 days, 30 seeds). `--placement flat 1 0` gives the same output as before this round (checked by diff against the old files).
- **Outputs.** `terrain-totals.txt`, `terrain-sim-flat.txt`, `terrain-sim-none-connected.txt`, `terrain-sim-all-connected.txt`, `terrain-sim-half-cover-all-connected.txt`.
- **Assumptions.** Every producer stands wholly on its terrain (`cover` 1) unless a run says 0.5. A road costs nothing here, and connection is a share, not a layout. So the all-connected rows are the ceiling, not a play result.

### One day at 100% of every ring (`terrain-totals.txt`)
A city of N of each producer, one worker on each.

| N each | Case | Food | Wood | Stone | Gold |
|---|---|---|---|---|---|
| 1 | flat adds (before) | 121.0 | 36.3 | 14.9 | 121.0 |
| 1 | terrain, none connected | 129.8 | 39.6 | 17.6 | 121.0 |
| 1 | terrain, all connected | 194.7 | 59.4 | 26.4 | 181.5 |
| 2 | flat adds (before) | 145.2 | 43.6 | 18.2 | 145.2 |
| 2 | terrain, none connected | 164.6 | 50.8 | 24.2 | 145.2 |
| 2 | terrain, all connected | 370.3 | 114.3 | 54.5 | 326.7 |
| 3 | flat adds (before) | 173.0 | 51.9 | 22.0 | 173.0 |
| 3 | terrain, none connected | 205.0 | 63.9 | 31.9 | 173.0 |
| 3 | terrain, all connected | 691.8 | 215.6 | 107.8 | 584.0 |

### Reading
- **Terrain alone is small.** Full cover and no roads adds 7 to 9% on food and wood at one of each, and 18% on food at three (173 to 205). Stone gains most (+18% at one, +45% at three), because the Quarry's footprint is large.
- **Connection is the big lever.** It compounds per building. Three connected Farms give x3.375 on food: 205 becomes 692, 3.4 times as much as unconnected. At two each, food goes 165 to 370.
- **In the 28-day sim (normal, builder plan).** Hall 3 on day 17.6 (flat), 17.1 (terrain, none connected), 14.3 (all connected). Hall 4 is reached in 16 of 30 runs (flat), 27 (none connected) and 30 (all connected), on day 25.1. A light player (50%) reaches Hall 3 in 10 of 30 runs with everything connected, and never otherwise.
- **Food and gold pile up when everything is connected.** A normal builder ends with 8,510 food (flat: 1,984) and about 9 gold. Food has no sink once people are fed, so the connected multiplier on food has nothing to spend on. This is where to look first when tuning: the Farm's connected 1.5, or a food sink.
- **Half cover** (every producer half on its terrain, all connected) lands between: Hall 3 on day 14.6, 7,322 food.
