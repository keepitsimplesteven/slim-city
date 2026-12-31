---
type: grilling
status: open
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
