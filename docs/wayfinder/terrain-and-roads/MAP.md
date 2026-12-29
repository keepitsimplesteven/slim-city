# Map: Terrain and roads

Label: `wayfinder:map`. Tracker: local markdown. Tickets are files in `tickets/`.

## Destination

A Kiro spec (`requirements.md`, `design.md`, `tasks.md`) that makes building placement matter through two systems: a fixed terrain map with terrain bonuses, and roads with a Village Hall connection bonus. Reached when no open ticket remains and the fog is cleared or ruled out.

## Notes

- Raw brainstorm, verbatim: [NOTES.md](NOTES.md). Never edit it. Quote it from tickets.
- Builds on the closed MVP map: [../MAP.md](../MAP.md). Its tickets 02 (effects), 03 (earning formula), 06 (grid, reserved "neighbors" scope), 08 (Hall levels, grid growth) and 09 (stub contract) are the ground truth for this map.
- Rule for every ticket: tunable numbers (multipliers, costs, terrain layout, reveal rings) are **data, not code**, in `game-data.json`.
- Slots and behavior only. The owner decides look and feel by hand.
- The stockpile change (earned resources always go to the stockpile; workers pull from it) is being built by the owner outside this map. Treat it as given.
- The Village Hall is the stockpile for now. It may become its own building later.
- Earning is an idle-game formula: a base number multiplied by production buildings. A placement bonus plugs into those multipliers.
- Skills for HITL tickets: `grilling`, `domain-modeling`. Prototype tickets: `prototype`.
- Ticket format: front matter with `type`, `status` (open/closed), `blocked-by`, `claimed`. Frontier = open, unclaimed, every `blocked-by` closed.
- Find the frontier: `grep -L 'status: closed' docs/wayfinder/terrain-and-roads/tickets/*.md`

## Decisions so far

- Settled while charting (grilling round 1, see [NOTES.md](NOTES.md)):
  - Destination is terrain and roads only. Upgrades come in a later map.
  - Terrain is one fixed map, fully known, revealed in rings as the Hall levels up.
  - Roads cost resources and build instantly. A building connected by road to the Hall gets a separate 1.5x multiplier (starting number, data).
  - Every tile with a completed building counts as a road. Touching buildings are connected.
  - Placement bonuses improve what a building offers: closer to the Hall and/or road-connected gives a bigger bonus.
  - A boosters stub stays in the design. Ox carts are not in this map.

- [Terrain model and reveal](tickets/01-terrain-model.md): fixed 16x16 map of plains, woods, mountains and fields (fields added in ticket 02) in `game-data.json`, whole map visible, buildable range grows one ring per Hall level from the center. Woods take only Lumber mills, mountains only Quarries, plains anything. Hall and roads on plains. Bonus scales with overlap. New `Terrain` type and `PlacementError.terrain`. Saves are kept.
- [Terrain bonuses](tickets/02-terrain-bonuses.md): an add per matching tile, flat add is 0 on placement. Farm +2 on fields, Lumber mill +1 on woods, Quarry +0.5 on mountains. `total = (base + all terrain adds) x multipliers`. Zero overlap is legal. Counted live on the timed log. `terrainBonus` field in data, `EffectsEngine` takes a tile count.
- [Roads and connection rule](tickets/03-roads-and-connection.md): road is a 1x1 instant building on plains, unlocks at Hall level 2, base 3 wood at 1.1x per copy. Every `ready` or `open` building tile counts as road. Four-direction touching. Connected means a chain to the Hall. Live, on the timed log. Placement stays on after a road.
- [Distance and connection bonus](tickets/04-distance-and-connection-bonus.md): connection is a per-building list of `connectedEffects` in data. Farm, Lumber mill, Quarry and Bank get a 1.5x on their resource, one factor per connected building, compounding. Root is the Hall. Distance does not count for now. Boosters are a switched-off hook. A connected badge slot. Saves may reset, so no migration.

## Open tickets (index only; detail lives in each file)

| Ticket | Type | Blocked by |
|---|---|---|

## Not yet specified

- Placement feedback: how the player sees which tiles are boosted and which buildings are connected. Slots only. Likely a prototype ticket once 02 and 04 close.
- Terrain art: buildings that blend into woods and mountains, and the fence at the edge of the buildable range. Slots only. The owner decides the look.
- Placement preview for terrain rules: how an illegal terrain tile shows. Slot only.
- Upgrades that raise the per-tile numbers. Next map.
- Removing the terrain placement restrictions, if play tests say so.
- Connected effects for the other buildings (House, Carpenter, Hall and the rest). Next building pass.
- Distance to the Hall as a bonus. Hangs on play tests.
- Badge clutter: too many badges on buildings. The owner will revisit.
- Upgrading a building and what happens to its terrain add and connection. Upgrade map.
- Play-test tuning of all multipliers.

## Out of scope

- Stockpile change (stockpile-first, workers pull). Owner is building it.
- Upgrade system. Next map, after this one.
- Ox carts and other boosters. Filed as a possible quarry upgrade.
- Random or shuffled terrain, terrain archetypes, multiple cities and biomes.
- Other proximity ideas (houses near workplaces, same-type neighbor bonus, crowding penalty).
- Road build time. Roads are instant.
