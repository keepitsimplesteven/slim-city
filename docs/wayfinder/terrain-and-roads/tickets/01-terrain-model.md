---
type: grilling
status: closed
blocked-by: []
claimed: kiss-agent
---

# Terrain model and reveal

## Question

What is the terrain? Decide: the tile types (starting with plains, woods, mountains), how a tile's type is stored (data file, per cell), the size of the full fixed map, how much of it is shown at each Hall level (the known map versus the revealed boundary from MVP tickets 06 and 08), and whether buildings may be placed on any terrain or only some. Quote NOTES.md q7.

## Resolution

**Map.** One fixed terrain map, 16x16, the size of the Hall level 5 grid (MVP ticket 08: start 8x8, one ring per level). The start 8x8 sits in the center. Each Hall level reveals one more ring. Cell positions are stored from the center, as in MVP ticket 06.

**Known map.** The player sees all 16x16 terrain from the start. Tiles outside the current Hall grid show but cannot be built on. A fence or similar signifier marks the edge of the buildable range. How it looks is the owner's call (slot only).

**Tile types.** Three: plains, woods, mountains. Each tile has exactly one. More types can be added as data later.

**Terrain is static.** It never changes in play. Anything that changes terrain is a later idea.

**Storage.** A `terrain` block in `game-data.json`: rows of letters (`P`, `W`, `M`) plus a legend. It is data, not saved per player, so an edited or randomized map needs no save change. The first layout is a placeholder written for the owner to edit. The center 8x8 must hold a mix of all three types, with room for a 2x3 building on each of woods and mountains, plus enough plains for the Hall and the other buildings.

**Where buildings may go.**
- Plains take any building.
- Woods take only the Lumber mill. Mountains take only the Quarry.
- A Lumber mill or Quarry may also stand on plains, with no terrain bonus there.
- Every tile of a footprint must be allowed for that building. A House touching one woods tile is illegal. A Lumber mill on mixed plains and woods is legal. A Lumber mill touching a mountain tile is illegal.
- The Village Hall and roads go on plains only. Buildings on woods or mountains connect to the Hall by touching other buildings (see ticket 03).
- Each building lists its allowed terrain in `game-data.json`. The default is plains.

**Bonus (passed on to ticket 02).** The bonus scales with how much of the footprint overlaps the matching terrain. More overlap gives a bigger bonus.

**Art (fog).** The owner wants buildings to blend into the terrain. That may need extra art. Not decided here.

**Code.** `SlimCityCore` gets a `Terrain` type and a new `PlacementError.terrain` case. This is the one allowed change to the frozen API for this map. Everything else stays frozen.

**Existing saves.** Not wiped. Buildings already on woods or mountains stay put and get no bonus. Any move follows the new rules.

## Amendment from ticket 02 (2026-12-28)

- **Four tile types, not three:** plains (`P`), woods (`W`), mountains (`M`), fields (`F`). The owner added fields so farms are placed on purpose.
- **Fields take only farms.** A Farm may also stand on plains, where it adds nothing.
- **Correction:** the text above said plains give no bonus to anything. The right rule is that each producer's bonus comes from its own terrain: farm from fields, Lumber mill from woods, Quarry from mountains. Plains give no bonus.
- **Zero overlap is legal** (ticket 02). Placement is limited only by which terrain each building may stand on.
- **Start area:** the center 8x8 needs fields with room for a 3x3 Farm, as well as woods, mountains and plains.
- **Restrictions may go:** the owner may remove the terrain restrictions after play tests.

## Amendment from ticket 04 (2026-12-29)

The owner says the playtest data can be reset. So no migration work is needed for this map. The "Existing saves" rule above is dropped.
