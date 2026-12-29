---
type: grilling
status: closed
blocked-by: []
claimed: kiss-agent
---

# Terrain bonuses

## Question

Which building gets which bonus on which terrain (farm on plains, lumber mill on woods, quarry on mountains)? Decide: the multiplier numbers (data), how the bonus scales with overlap (ticket 01: more of the footprint on the matching terrain gives a bigger bonus; linear in the share of tiles, or steps), how the bonus joins the multiplier product from MVP ticket 02. Ticket 01 settled that a building on plains gets no terrain bonus, and that only a Lumber mill can stand on woods and only a Quarry on mountains.

## Resolution

**Terrain bonus is an add.** A producer's flat add is 0 on placement. It earns a per-tile add for each footprint tile on its matching terrain.

| Building | Matching terrain | Add per tile | Full cover |
|---|---|---|---|
| Farm (3x3) | fields | +2 food | +18 |
| Lumber mill (2x3) | woods | +1 wood | +6 |
| Quarry (4x2) | mountains | +0.5 stone | +4 |

The numbers are data, starting values, tuned in play tests. No other building gets a terrain bonus.

**Formula.** The base is what the rings earn with nothing placed. The terrain adds from all buildings sum with that base, and then the building multipliers apply (the 1.1 and 1.2 factors, MVP ticket 02 and 03): `total = (base + all terrain adds) x all multipliers`. A building with no matching tiles adds nothing, but its multiplier still counts. People and workers stay as in MVP ticket 05.

**No minimum overlap.** A building with zero matching tiles is legal. It just adds nothing. Placement is limited only by the terrain rules in ticket 01.

**Live count.** Tiles are counted from where the building stands, not saved. The count follows the same timed-log rule as workers (MVP ticket 04): exercise is paid at the building state when it started. A move is a timed change.

**Data and API.** Each producer lists `terrainBonus` in `game-data.json`: a terrain type and a `perTile` amount. It replaces the flat add. `BuildingDefinition` gets this optional field. `EffectsEngine` takes a matching-tile count per building. Both are additive, so old data still loads. This is a second allowed API change for this map, with `Terrain` and `PlacementError.terrain` from ticket 01.

**Upgrades.** This map only stores `perTile` as data. Upgrades that raise it belong to the upgrade map.

**Restrictions may go.** The terrain placement restrictions are for now. The owner may remove them after play tests.
