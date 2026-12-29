# Requirements: Terrain and roads

## Introduction

Today the place a building stands on is purely cosmetic. This spec makes placement matter with two systems:

1. **Terrain.** A fixed 18x18 map of plains, woods, mountains, fields and water. A producer earns more the more of its footprint sits on its own terrain.
2. **Roads.** A building connected to the Village Hall through finished buildings and roads gets a big multiplier on its resource. Players try to connect everything with as few roads as possible.

Source: the wayfinder map at `docs/wayfinder/terrain-and-roads/MAP.md` and its four closed tickets. Ticket numbers appear as `(T01)` to `(T04)`. Where a later ticket changed an earlier one, the later text wins. The owner's own words are in `docs/wayfinder/terrain-and-roads/NOTES.md`.

Rules that apply to every requirement:

- Every tunable number is **data, not code**, in `SlimCityCore/Sources/SlimCityCore/Resources/game-data.json`: terrain layout, per-tile adds, connected effects, road price, unlock level.
- This spec describes slots and behavior. It makes no look-and-feel choices. The owner decides the look by hand. Every UI item below is a slot.
- The stockpile change (earned resources always go to the stockpile, workers pull from it) is built separately by the owner. This spec treats it as given.
- A hook that is built but switched off is marked **[HOOK: OFF]**.
- Playtest data may be reset (T04). No save migration is needed. Bump `schemaVersion` so `wipeIfSchemaChanged` clears old saves.

## Glossary

| Term | Meaning |
|---|---|
| Terrain | The type of one map tile: plains, woods, mountains, fields or water. Static. |
| Terrain map | The fixed 18x18 grid of tiles, in the same centered cell coordinates as the building grid. |
| Matching tiles | Tiles of a building's footprint that sit on the terrain named by its `terrainBonus`. |
| Terrain add | `perTile x matching tiles`, an add effect on the building's resource. |
| Road | A 1x1 building with id `road`. It builds instantly. |
| Road tile | Any cell under an `open` building, roads included. A `scaffold` cell is not one. |
| Connected | A building whose footprint is joined to the Hall's footprint by a chain of road tiles that share edges. |
| Connected effect | An effect a building gains only while it is connected. Listed per building in data. |
| Root | The building connections run to. The Village Hall, set in data. |

## Requirements

### R1. The terrain map (T01)

1. There is one fixed terrain map, stored in `game-data.json` as a `terrain` block: rows of letters and a legend. `P` plains, `W` woods, `M` mountains, `F` fields, `~` water. More types can be added as data later.
2. The start grid is **10x10** (`grid.start` goes from 8 to 10, owner decision). It still grows one ring per Hall level, so level 5 is 18x18 (`start + 2 x growth x (L - 1)`). The map is that size: **18x18**, covering cells `-9...8` on each axis, centered on (0, 0) like the building grid. Every cell the grid can ever reach has a tile. The map size is not typed in code. It is the grid side at the top Hall level, and `validate()` checks it (R9).
3. The whole map is known from the start. Tiles outside the current Hall grid are shown but cannot be built on. A visible edge marker (fence or similar) shows the end of the buildable range. **Slot only.**
4. Terrain never changes in play.
5. The first layout is a placeholder the owner will edit.
   - **Terrain clusters.** Woods, mountains and fields each form a few connected areas, such as one forest that is mostly woods. They are not scattered tile by tile. Everything else is plains.
   - **Start grid.** The center 10x10 must hold: plains with room for the Hall (3x3) and houses; woods with room for a 2x3 Lumber mill; mountains with room for a 4x2 Quarry; fields with room for a 3x3 Farm. The first layout has no water in the start grid, so water first shows past the rim.
   - **A test enforces the cluster rule on the first layout:** no woods, mountains or fields tile stands alone. Each has at least one edge neighbor of the same type.
6. Terrain is data only. It is not saved with the city, so editing or randomizing the map later needs no save change.

### R1a. Water (owner decision)

1. `water` is a terrain type. No building may stand on it yet: no building lists it in `allowedTerrain`. A dock building is planned and will list it. The dock itself is out of scope here.
2. Water is one body. When the map has any water tile, **all water tiles form one group joined by shared edges**, and **at least one water tile is on the outer edge of the map**, so ships can sail in and out.
3. `validate()` rejects a map that breaks R1a.2. A map with no water at all is valid.
4. Using water to connect cities is out of scope.

### R2. Where buildings may stand (T01, T02)

1. Each building lists `allowedTerrain` in data. The default is `["plains"]`.
2. Starting data:

| Building | Allowed terrain |
|---|---|
| Farm | plains, fields |
| Lumber mill | plains, woods |
| Quarry | plains, mountains |
| Hall, road, House and every other building | plains |

3. Every cell of a footprint must be allowed for that building. A House touching one woods tile is refused. A Lumber mill covering plains and woods is allowed. A Lumber mill touching a mountain tile is refused.
4. There is no minimum overlap. A Lumber mill on plains only is legal and adds nothing.
5. The rule applies to a new placement, a move and a rotation. It fails with the new `PlacementError.terrain`.
6. The owner may remove these restrictions after playtests (T02). Keeping them in data (R2.1) makes that a data change.

### R3. Terrain adds (T02)

1. A producer may list `terrainBonus` in data: `terrain`, `target` (a resource) and `perTile`.
2. Its flat add on placement is 0. It earns `perTile x matching tiles` of `target` as an add.
3. Starting data:

| Building | Footprint | Terrain | Per tile | Full cover |
|---|---|---|---|---|
| Farm | 3x3 | fields | +2 food | +18 |
| Lumber mill | 2x3 | woods | +1 wood | +6 |
| Quarry | 4x2 | mountains | +0.5 stone | +4 |

4. No other building has a terrain bonus. Numbers are tuned in playtests.
5. The count is worked out from where the building stands in the city state. It is never saved. A move changes it from that moment, through the timed log (R7.3).
6. As with every effect today, only `open` buildings count. A scaffold adds nothing.

### R4. Roads (T03)

1. `road` is a building in the catalog: footprint 1x1, plains only, unlock level 2 (so it joins the Hall level 2 list, T08 of the MVP map). It has no effects, no upgrades, no workers.
2. It builds instantly: the stockpile pays the cost at placement and the road is `open` at once. It has no scaffold. This holds in `.timed` mode too, so the Hall-gated queue of scaffolds is not used by roads.
3. The price is `baseCost x costGrowth^(copies owned)`, the same rule as every building (`Pricing`). Roads use base 3 wood and their own `costGrowth` of 1.1. The 10th road costs about 7 wood and the 20th about 18. Both numbers are data.
4. Deleting a road refunds what that copy cost. The next road's price drops one step.
5. After a road is placed, placement mode stays on so the player can lay a line. **Behavior only.**
6. A road cannot be placed without enough in the stockpile. This fails with `PlacementError.notEnoughResources`.

### R5. Connection (T03)

1. A cell is a **road tile** if an `open` building covers it. A `scaffold` cell is not a road tile. (Finished buildings open on their own, R11.)
2. Touching means sharing an edge. Four directions, no diagonals.
3. A building is **connected** when a chain of road tiles joins its footprint to the Hall's footprint. The Hall is connected when it is `open`. When the Hall is not `open`, nothing is connected.
4. Buildings that touch each other form the chain, so roads only fill gaps.
5. Connection is worked out from the city state each time. It is never saved. Place, move, delete and finish are timed changes, so it follows the same timed-log rule as workers (R7.3).

### R6. Connected effects (T04)

1. A building may list `connectedEffects` in data: a list of `Effect` values (kind, target, amount). The default is none. Different buildings may have different connected effects.
2. They apply while the building is connected and `open`.
3. Starting data: Farm, Lumber mill, Quarry and Bank each get `multiply 1.5` on their own resource. Every other building has none. Connected effects for the other buildings come with the next building pass.
4. Each connected building puts its own multiplier into the product for its resource, so they compound. The owner's example, two connected Farms:

   `(30 base + 3 farm1 + 4 farm2) x 1.1^(workers) x 1.5 x 1.5`

5. There is one global setting: `connection.root`, the building id connections run to. It is `hall`.
6. Distance to the Hall does not change any bonus. Only connection does. Distance may return after playtests (T04).

### R7. Earning (T02, T04)

1. Total for a resource with the city as it is: `(base + all adds, terrain adds included) x worker multipliers x connected multipliers x other multipliers`.
2. The base paid with an empty city is unchanged. A terrain add or a connected effect never changes the base.
3. A sync is priced with the city as it was at the time each part of the workout happened (MVP T04). That state includes where buildings stand, so terrain adds and connections follow the same timed log with no new store.
4. The 1.1 worker factor in the example is the existing factor (MVP T03 and T05). This spec does not change it.

### R8. Showing it in the UI (owner note on T04)

All items are slots. Wording below is a default, not a decision on look.

1. **Resource popover (the one PR #35 built).** Below the existing lines, add a connected line when any connected multiplier applies:
   - `x 2.25 connected bonus (2 of 3 Farms connected)`
   The line sits between the worker line and the "other bonus" line, in the same order as the formula in R7.1.
2. In the same popover, when a producer of that resource is not connected and has a connected effect, add one line naming the first one: `Not connected: Farm (x1.5 Food)`. This tells the player what connecting is worth.
3. The "building bonus" line shows how much of it came from terrain: `Y base + Z building bonus (T from terrain)`. It is hidden when T is 0.
4. **Building card.** For a producer, show whether it is connected, and its terrain count: `4 of 9 tiles on fields`.
5. **Connected badge slot** on each building, as in the MVP badge list (MVP T13). The owner finds badges getting cluttered and will revisit them. Add the slot, with no look.
6. **Placement preview.** A footprint tile on a terrain the building may not stand on shows as not allowed, using the same green and red preview as overlap. The preview may also show the matching-tile count a producer would have there. **Slot only.**
7. **Edge marker** from R1.3.
8. Terrain art that blends buildings into the terrain is out of scope here (see Out of scope).

### R9. Data and validation (T01 to T04)

1. `GameData.validate()` rejects: a terrain block whose rows are not square, or not as large as the grid at the top Hall level (18x18 with the starting data), or that uses a letter missing from the legend; a map whose water breaks R1a.2; an `allowedTerrain` or `terrainBonus.terrain` that names an unknown terrain; a `connection.root` that is not a building id; a `connectedEffects` or `terrainBonus.target` that names an unknown target; a `terrainBonus.perTile` below 0.
2. A building without the new fields loads with the defaults above, so old data files still decode.
3. The Hall must be placeable on the start grid on plains.

### R10. Boosters stub (T04)

1. A named hook `boosters` exists in `hooks`, set to **[HOOK: OFF]**, with no screens. The reserved `neighbors` effect scope stays parsed and unevaluated, exactly as today.

### R11. Finished buildings open on their own (owner decision)

1. When a new building's scaffold is full, it becomes `open` at once. There is no `ready` state and no "tap to open" step for a new building.
2. An open building works with 0 workers. People add only the effects that repeat per person.
3. The Hall placed at the start is `open`, not `ready`.
4. The `ready` badge, the `firstReady` hint and the `hallStatus: "ready"` first-run setting in `game-data.json` go away or change to match.
5. Upgrades are not changed here. The upgrade map decides how a finished upgrade completes.
6. The debug `.instant` construction mode also opens a building at once.

## Out of scope

- The stockpile change. The owner is building it.
- The upgrade system, including upgrades that raise `perTile` or change connected effects. Next map.
- Ox carts and other boosters. Filed as a possible Quarry upgrade.
- Random or shuffled terrain, archetypes, biomes and multiple cities.
- The dock building, ships, and joining cities across water. Water exists only as a terrain type.
- Other proximity ideas: houses near workplaces, same-type neighbor bonus, crowding penalty.
- Distance to the Hall as a bonus.
- Connected effects for buildings other than Farm, Lumber mill, Quarry and Bank.
- Terrain art, building blend art, the fence's look, and the fix for badge clutter.
- Road build time. Roads are instant.
- How a finished upgrade completes. Left to the upgrade map.
- Save migration. Saves may reset.
