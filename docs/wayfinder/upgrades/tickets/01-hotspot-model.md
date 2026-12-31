---
type: grilling
status: closed
blocked-by: []
claimed: kiss-agent
---

# Hotspot model

## Question

Lock the upgrade model. Quote NOTES.md (first message, q2). Decide:

- A building has N hotspots. Each holds one upgrade chosen from a list. Is a linear chain a hotspot whose list unlocks in order (so today's `house.1` is one hotspot with one choice)?
- Where does N come from: fixed per building, or grown by building level or Hall level? Which buildings have how many?
- Can two hotspots take the same upgrade? Can one upgrade be limited to once per building?
- Can a choice be swapped or cleared later? What does it refund? (Respec starts here.)
- Do choices inside a hotspot exclude each other (`blocks`), and can a choice need another (`needs`, `requiredBuildings`)? Is that enough, or does the data shape change?
- How an upgrade is built: the scaffold and worker rules of the MVP map stay. Confirm.
- What happens to `house.1`, `farm.1`, `mill.1`, `quarry.1` and `bank.1` in existing saves.
- Which buildings are in scope for hotspots (all but the Hall).

## Resolution

**Hotspots.** A building has a fixed number of hotspots, set per building in `game-data.json` (tickets 04 to 10 set the numbers). Each holds at most one choice. The Hall is not a hotspot building and keeps its chain.

**Choices and ladders.** A choice is a ladder of one or more steps. Each step has its own cost, effects and optional `needs` and `requiredBuildings`. Steps add up unless a step names `replaces`. Today's `house.1` is a ladder of one step. A linear chain is one choice with many steps, a branch is a hotspot with many choices. `blocks` goes away, since one choice per hotspot does that job.

**Repeats.** The same choice may fill several hotspots of one building (three extra axes is legal). A choice may carry an optional `maxPerBuilding` in data, empty by default, as the balance lever.

**Hotspot tiles.** Every hotspot shows as a tile. Empty is a + tile. A hotspot not yet open shows locked with its reason. Tapping a filled tile offers Upgrade (next step, if any) or Destroy.

**Destroy.** Destroy takes the whole choice, never one step. It refunds the cost paid for every step on it, as deleting a building does (MVP ticket 02), and the next price drops one step. The tile is + again, so a swap is destroy then pick. Cancelling a scaffold works like cancelling a building scaffold today.

**Timed log.** Place, upgrade, destroy and finish are timed changes (MVP ticket 04). Past earnings are never rewritten. Workers over a new capacity limit go back to idle.

**Build.** Same as today: a scaffold, workers fill it, one scaffold at a time per building.

**Old saves.** May reset. No migration for `house.1`, `farm.1`, `mill.1`, `quarry.1`, `bank.1`.

**Passed on.**
- Ticket 03: the owner wants hotspots locked behind Hall levels, for example Lumber mill: first hotspot when it unlocks, a second at Hall level 3, a third at Hall level 5. Hall level is the likely unlock key. Cost shape and the refund-price detail are open there.
- Ticket 02: the effect list must cover a worker capacity drop on destroy.
- Tickets 04 to 10: hotspot counts and the Hall levels that open them, per building.
