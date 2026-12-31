---
type: grilling
status: closed
blocked-by: []
claimed: kiss-agent
---

# Effect vocabulary

## Question

What can an upgrade change? Today an `Effect` adds or multiplies a resource, `people`, `capacity`, `constructionWorkers` or `foodDrain`, and can `replace` another effect. Decide which new hooks the upgrades in NOTES.md need, and which others to allow:

- Terrain add per matching tile (storage hutch: +1 wood per forest tile).
- Per-person multiplier change (axe sharpener: +0.05 per active worker) versus replace.
- Worker capacity (extra axe: +1 assignable worker).
- People (large family: +3).
- Construction workers (carpenter: +1 person, +1 max worker).
- Connected effect changes (stronger or extra connection factors).
- Marketplace rate, Dock shares, terms and slots (hooks left in data by town-buildings).
- Mission reward or target changes.
- Does an upgrade stack with itself across buildings of the same type (`scope: type`)?

Output: the list of allowed effect targets and how each folds into `total = (base + adds) x multipliers`.

## Resolution

Fold stays `total = (base adds + terrain add) x (per-person x connected x other multipliers)`. Use what is in place. New hooks are kept to a minimum.

**Per-person multiplier is additive.** A worker's factor is `1 + sum of bonuses`. The base building gives 0.1 (1.1). The axe sharpener adds 0.05, so each worker counts 1.15. The factor still compounds per worker. Today's `replaces` upgrades (`farm.1`: 1.1 to 1.2) become a +0.1 bonus step. New effect field: `bonus` on a per-person multiply, added to the factor, never multiplied in.

**Terrain add.** The building definition already holds `terrainBonus` (terrain, target, `perTile`). The add is `perTile x matching tiles` (so 6 tiles at 1 per tile is +6). It lands in the terrain part of the adds, before the multipliers. The storage hutch raises that building's `perTile` by its amount (+1), so the effect is the same as +1 per matching tile. If a building has no `terrainBonus`, the effect carries its own terrain name and target.

**Reused hooks, no change.** Extra axe is `add capacity`. Large family is `add people`. House "+1 person, +1 max worker" is `add people` plus `add constructionWorkers`.

**Connected.** An upgrade effect may be tagged `connected: true`: it only counts while the building is connected. It may add a factor or `replaces` the 1.5x one.

**Per copy.** Upgrade effects are always `scope: self`. The same upgrade in three hotspots stacks three times. `scope: type` stays for base effects only.

**Feature hooks.** An effect may target a feature key (`market.rate.<resource>`, `dock.share`, `dock.slots`, `mission.slots`). The feature store reads the total with the same fold. Tickets 07 to 09 name the exact keys.

**No other conditions.** No "next to X" bonuses and no ox carts for now. `neighbors` stays off (owner is still eyeing it, today it only applies to roads).

**Passed on.** Tickets 04 to 10 write their choices with these hooks. Ticket 03 sets costs and unlocks.
