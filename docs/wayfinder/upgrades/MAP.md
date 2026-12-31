# Map: Upgrades

Label: `wayfinder:map`. Tracker: local markdown. Tickets are files in `tickets/`.

## Destination

A Kiro spec (`requirements.md`, `design.md`, `tasks.md`) for the upgrade system, plus a full upgrade list for every building (house, farm, lumber mill, quarry, carpenter, bank, mission board, marketplace, dock, records). The Hall stays a linear level chain. Reached when no open ticket remains and the fog is cleared or ruled out.

## Notes

- Raw brainstorm, verbatim: [NOTES.md](NOTES.md). Never edit it. Quote it from tickets.
- Starting point: the town-buildings spec (`.kiro/specs/town-buildings/`) and its map [../town-buildings/MAP.md](../town-buildings/MAP.md). The marketplace and dock are mostly built. Treat their spec as given and build upgrades on top. Their upgrades were ruled out of that map: `exchangeRate`, partner shares, terms and slots stay as data hooks.
- Also builds on [../terrain-and-roads/MAP.md](../terrain-and-roads/MAP.md) (terrain adds, `connectedEffects`) and the MVP map [../MAP.md](../MAP.md) (effects, earning formula, timed log, Hall levels).
- Model leaning (owner, round 1): **hotspots**. A building has N slots. Each slot takes one upgrade from a list. A linear chain is a slot with one choice at a time. Ticket 01 locks it. Hall stays linear (it sets grid growth and unlocks).
- Current code: `UpgradeNode` has `needs`, `blocks`, `requiredBuildings`, `cost`, `effects`. Chains today: `hall.2` to `hall.5`, `house.1`, `farm.1`, `mill.1`, `quarry.1`, `bank.1`. Carpenter, board, market, records and road have none.
- Rule for every ticket: costs, amounts, slot counts and unlocks are **data, not code**, in `game-data.json`.
- Slots and behavior only. The owner decides look and feel by hand.
- Skills for HITL tickets: `grilling`, `domain-modeling`. Prototype tickets: `prototype`.
- Ticket format: front matter with `type`, `status` (open/closed), `blocked-by`, `claimed`. Frontier = open, unclaimed, every `blocked-by` closed.
- Find the frontier: `grep -L 'status: closed' docs/wayfinder/upgrades/tickets/*.md`

## Decisions so far

- Settled while charting (grilling round 1, see [NOTES.md](NOTES.md)): destination is a spec plus the full list. Hotspots are the one model. Hall stays linear. The town-buildings spec is the base. Upgrades may touch terrain adds, connected effects, worker slots and house people.
- [Hotspot model](tickets/01-hotspot-model.md): fixed hotspots per building in data, each holds one choice, a choice is a ladder of steps. Same choice may repeat, with an optional `maxPerBuilding`. Empty hotspots are + tiles, filled ones offer Upgrade or Destroy. Destroy takes the whole choice and refunds it all. Hotspots may open at Hall levels. Old saves may reset.
- [Effect vocabulary](tickets/02-effect-vocabulary.md): reuse what exists. Per-person factor is additive (1.1 plus 0.05 gives 1.15). Terrain add is `perTile x tiles`, upgrades raise `perTile`. Capacity, people and construction workers reuse existing hooks. `connected: true` tag. Upgrade effects are per copy and stack. Feature keys for market, dock and missions. No neighbor conditions.

## Open tickets (index only; detail lives in each file)

| Ticket | Type | Blocked by |
|---|---|---|
| [03 Cost and unlock curve](tickets/03-cost-and-unlock-curve.md) | grilling | none |
| [04 House and Carpenter](tickets/04-house-and-carpenter.md) | grilling | none |
| [05 Farm, Lumber mill, Quarry](tickets/05-gatherers.md) | grilling | none |
| [06 Bank](tickets/06-bank.md) | grilling | none |
| [07 Marketplace](tickets/07-marketplace.md) | grilling | none |
| [08 Mission board](tickets/08-mission-board.md) | grilling | none |
| [09 Dock](tickets/09-dock.md) | grilling | none |
| [10 Hall and Records](tickets/10-hall-and-records.md) | grilling | none |
| [11 Economy check](tickets/11-economy-check.md) | prototype | 03 to 10 |

## Not yet specified

- Upgrade screen: how the player sees slots, choices, costs and what each does. Likely a prototype ticket once 01 closes. Slots only.
- New building types that only exist as upgrade targets (for example ox carts, a storage hutch as its own tile). Hangs on 02.
- Play-test tuning of all numbers.

## Out of scope

- Road upgrades. Road has no effects. Revisit only if roads gain a role.
- Real servers, accounts and real players on the Dock.
- Art for upgrades. The owner decides the look.
