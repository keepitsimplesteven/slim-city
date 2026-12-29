# Terrain and roads, slice g: verify

Branch `terrain/g-verify`, cut from `terrain/f-app-views`. Tasks 7.1 to 7.3 of `.kiro/specs/terrain-and-roads/tasks.md`.

## 7.1 Headless run, all three packages

| Package | Result |
|---|---|
| SlimCityCore | 316 pass |
| SlimCityPersistence | 30 pass |
| SlimCityAppLogic | 183 pass |

`xcodebuild` for the iOS Simulator (generic destination, signing off) builds, as in slice f.

## 7.2 Economy sim

`sim.py` and `sim_stockpile.py` in `docs/wayfinder/prototypes/11-economy/` now read the terrain adds and the connected multiplier from `data.json`. Section "Round 6" of that README has the tables and the reading. In short, for a city of 3 of each producer at one workout day: food 173 before, 205 with terrain and no roads, 692 with everything connected. `--placement flat 1 0` reproduces the old sim output exactly.

## 7.3 Device check and play test: not done

- `scripts/deploy-device.sh` stops with "set SLIMCITY_DEVICE_ID or pass a UDID". The agent shell does not have that variable. The owner runs it, or sets the variable for the agent.
- The simulator and the phone were not launched, so the terrain colors, the edge marker, the road line and the popover lines were not seen on a screen.

### Numbers most likely to need tuning

| Number | Now | Where |
|---|---|---|
| Farm, Lumber mill, Quarry per tile | +2 food, +1 wood, +0.5 stone | `terrainBonus.perTile` |
| Connected multiplier (Farm, Lumber mill, Quarry, Bank) | x1.5 each, compounding | `connectedEffects` |
| Road price and growth | 3 wood, 1.1x per copy | `road.baseCost`, `road.costGrowth` |
| Road unlock | Hall level 2 | `road.unlockLevel` |
| Start grid | 10x10, +1 ring per level | `grid.start` |
| Terrain layout | placeholder | `terrain.rows` |

The sim says the connected multiplier on food is the first to look at. Compounding on three Farms gives x3.4, and food has no sink.
