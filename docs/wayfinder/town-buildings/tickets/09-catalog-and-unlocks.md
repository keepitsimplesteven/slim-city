---
type: grilling
status: closed
blocked-by: []
claimed: kiss-agent
---

# Catalog entries and unlocks

## Question

Set the catalog data: Hall level, footprint, cost and terrain for Marketplace and Mission board (existing stubs) and the new Dock. Set the Dock stub contract (`featureId`), and what each feature stores under its `featureId`. Quote MVP tickets 08 and 09.

Added by ticket 01: also set the Marketplace upgrade ladder, meaning the steps, costs, and the rate each step gives (base 5:1).

Added by ticket 07: also set the Dock base share, the three terms and shares (24/48/72 h at 25/30/35%), and the first upgrade ladder (what levels change: share, terms, auto-renew).

Added by ticket 10: also set the Dock constants in data: negotiationSlots 3, replyDelaySeconds 5, offersPerDay 1 to 2, offerExpiryHours 24.

## Resolution

Grilling round 1. Q3 was changed, Q4 and Q5 were deferred, Q7 was changed by the owner. Quote MVP tickets 08 and 09.

**Mission board** (`board`). No change: Hall level 3, 2x2, 30 wood, plains, one per city.

**Marketplace** (`market`). No change: Hall level 4, 3x3, 60 wood and 90 gold, plains, one per city. No upgrades in V1 (see below).

**Dock** (new, id `dock`, `featureId` `dock`).
- **Unlock.** Hall level 3 (changed from 5). It is early so that other players can later help you build further. No Hall level needs it.
- **Size.** 3x3. One per city.
- **Cost (placeholder, not set by the owner).** 60 wood, 12 stone, 90 gold, close to the Marketplace. Tuned in play tests.
- **Terrain (changed).** The dock lists `water` in `allowedTerrain`. It is legal to place when at least 50% of its footprint tiles are water. The rest of its tiles must be tiles a building could stand on: plains. The terrain data stays as it is.
- **Look.** The dock draws water under its whole footprint, so a half-on-water dock looks right, even where the map says plains. Only the picture changes, not the terrain data. The exact rendering is for the art plan.
- **Asset.** There is no dock asset yet. I searched the repo and the Kenney inventory (only a watermill matches). The art is new work (fog).
- **Needs from the terrain map.** The terrain map (the terrain-and-roads map) must put `water` tiles inside the range you can build on at Hall level 3, in a shape that fits a 3x3 dock at 50%. The terrain spec makes `water` a type that nothing may stand on yet and says a dock will list it, so this ticket is the one that adds it. The map layout needs a change, noted for `design.md`.

**Upgrades (deferred).** No Marketplace or Dock upgrades in V1. They get their own future map. Hooks stay in data: the Marketplace rate is one number (`exchangeRate`, 5) so a later upgrade can change it, and the contract shares (25, 30, 35%) are data.

**What each feature saves.**
- `missionBoard`: collected flags only. They survive a delete (ticket 02). The roll comes from the date.
- `marketplace`: the 7-day buy log.
- `dock`: negotiations, the contract, and the 7-day log. Incoming offers come from the date.

**Mindful permission (changed).** Asked at the very start, together with the other Health reads at first run (MVP ticket 16). A found fact changes the plan for a "disabled" note: iOS does not tell an app whether a read was denied (ticket 03: a denied read looks like zero minutes). So the app cannot know. Two parts follow:
- Reflection always stays in the roll (this reverses "denied drops Reflection" in ticket 04).
- A Reflection card shows a hint while its progress is 0: "Counts Mindful Minutes. If it stays at 0, allow Mindful Minutes in Settings, Health, Data Access." The app shows the hint only on Reflection cards.

**Dock constants** in data: three terms at 24, 48 and 72 h with 25, 30 and 35%. `negotiationSlots` 3, `replyDelaySeconds` 5, `offersPerDay` 1 to 2, `offerExpiryHours` 24. The four cities and their profiles from ticket 06.

**Hall requirements.** Unchanged. Hall level 4 needs the board. Level 5 needs the market and the bank. Level 3 still needs the mill and the quarry. The Dock is not required.

## Amendment (owner checked the merged `prototype` branch)

The dock asset exists on `prototype`: `SlimCity/SlimCity/Models/dock.usdz` and `art/layouts/dock.json`. The water terrain also landed (`water` type, an 18x18 map in `game-data.json`, flat blue water tiles). There is no `dock` entry in `game-data.json` yet.

**Footprint (changed).** The asset is a pier, **2 wide and 3 tall** (2x3, rotatable), not 3x3. The footprint is 2x3, six tiles. The other numbers in the Dock block above stand: Hall level 3, one per city, placeholder cost.

**Placement rule.** Legal when at least half of the footprint is water: 3 of 6 tiles. The other tiles must be plains. The terrain data is not changed by a dock. The terrain layer draws water under the whole footprint, so a half-on-water pier looks right. The pier stands on stilts (the model has pillars below ground level), which suits this look.

**A clash with the terrain map.** Today the map has water only on the east edge. The grid is 10x10 at Hall level 1 and grows 2 per level, so level 3 is 14x14. Inside that range there is exactly one water tile. A pier needs 3 water tiles, so with today's map the dock cannot be placed until Hall level 5. Hall level 4 is no better: 4 water tiles in range, but they are not in a 3 of 6 shape except in one spot.

**Fix, for `design.md` (map data only, no code).** Widen the water on the east edge so Hall level 3 can reach a pier spot. For example, in rows 8 to 10 (counting from 0), make columns 15 to 17 water in rows 8 and 10, and columns 14 to 17 water in row 9. Then a 2x3 pier on rows 8 to 10, columns 14 to 15, has 4 water tiles. The water stays one body that touches the map edge (terrain requirement R1a.2). The exact rows are a suggestion. The test is: at Hall level 3 at least one pier spot exists, and the terrain test confirms it.

**Mindful permission, second look (changed).** iOS hides a denied read, so the app cannot know. The best signal it has is data: no Mindful Minutes sample in the last 30 days. Rule: when there is none, Reflection leaves the roll, and the board says "No Mindful Minutes found in the last 30 days. Do a Breathe session, or allow access in Settings, Health, Data Access, to get Reflection tasks." This is the owner's "note on the board" and works for both a denial and a user who never meditates. The first Reflection can appear the day after the first session. This replaces the "always in the roll, hint at 0" line above. Ticket 04's amendment is replaced too.
