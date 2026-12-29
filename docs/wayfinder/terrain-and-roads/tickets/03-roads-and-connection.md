---
type: grilling
status: closed
blocked-by: []
claimed: kiss-agent
---

# Roads and connection rule

## Question

How do roads and connection work? Decide: the road as a 1x1 building (cost in resources, instant build, data), the rule that every tile with a completed building counts as a road, whether connection uses 4 or 8 neighbors, whether the Hall is the root, how a scaffold counts, and when connection is recomputed (place, move, delete). Quote NOTES.md q6.

## Resolution

**The road.** A building with id `road`, 1x1, in the catalog. It costs resources, builds instantly (no scaffold, no workers, status `open` at placement), and has no effects and no upgrades. It goes on plains only (ticket 01). Unlocks at Hall level 2, so it joins the level 2 list from MVP ticket 08.

**Price.** Base 3 wood. It uses its own `costGrowth` of 1.1 per copy, not the global 1.2: the 10th road costs about 7 wood and the 20th about 18. The owner wants the optimization of using as few roads as possible, so the price scales. Both numbers are data, tuned in play tests. Deleting a road refunds what that copy cost (MVP ticket 02), and the next road's price drops one step.

**What counts as road.** Every tile with a `ready` or `open` building on it. A `scaffold` tile does not count. A finished building waiting for a tap counts as finished.

**Touching.** Sharing an edge. Four directions, no diagonals.

**Connected.** A building is connected when a chain of road tiles joins its footprint to the Hall's footprint. The Hall is always connected. Touching buildings form the chain, so roads only fill gaps.

**Live, not saved.** Connection is worked out from the layout. It follows the timed-log rule of MVP ticket 04, as terrain and workers do. Place, move, delete and finish are timed changes.

**Placement.** After a road is placed, placement stays on so the player can lay a line. Behavior only, no styling.

**Passed on to ticket 04.** The 1.5x connection multiplier and how it applies (NOTES.md q6).
