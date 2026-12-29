---
type: grilling
status: closed
blocked-by: [03]
claimed: kiss-agent
---

# Distance and connection bonus

## Question

What does being near the Hall or road-connected do? Decide: the separate 1.5x connection multiplier (data), what it multiplies (the building's own effects, per NOTES.md q4), whether distance to the Hall also scales it or only connection matters, how distance is measured, and where it sits in the earning formula from MVP ticket 03.

## Resolution

**Connection is a list of effects per building.** Each building lists `connectedEffects` in `game-data.json`, using the existing `Effect` shape (kind, target, amount, scope). They apply while the building is connected (ticket 03). The default is none. Different buildings can have different connected effects. It is modular on purpose.

**Starting data.** Farm, Lumber mill, Quarry and Bank each get `multiply 1.5` on their own resource. Every other building has an empty list for now. Their connected effects wait for the next building pass. The owner wants every building to have room to benefit in some form.

**The only global setting** is `connection.root`, the building that connections run to. It is `hall`.

**It compounds.** Each connected building puts its own 1.5x into the product for its resource, like the existing multiplier factors. The owner's example:

`(30 base + 3 farm1 + 4 farm2) * 1.1^(workers) * 1.5 * 1.5`

where both farms are connected. It is meant as a big boost, to keep buildings connected. If it is too strong, lower the number in data. The 1.1 factor is the existing multiplier from MVP tickets 03 and 05. This ticket does not change it.

**Not distance.** Distance to the Hall does not change the bonus. Only connection does. Distance may return after play tests.

**Boosters stub.** A reserved, switched-off hook in the data file. No screens. The "neighbors" scope from MVP ticket 06 stays untouched. It will likely come with the next building pass.

**Display.** Each building gets a "connected" badge slot, as in MVP ticket 13. The owner finds the badges getting cluttered and will revisit them later.

**Code.** `EffectsEngine` takes a "connected" yes/no per building. Together with the tile count from ticket 02 and `Terrain` from ticket 01, that is the API change for this map. The owner says broader API changes are fine this early.

**Saves.** The playtest data may be reset. So this map needs no migration work. This overrides the "existing saves" line in ticket 01.
