---
type: grilling
status: closed
blocked-by: []
claimed: kiss-agent
---

# Marketplace swap rules

## Question

How does the Marketplace swap work? Decide: the price table (gold per unit of food, wood, stone), whether prices are flat or rise with use, any daily cap, the trade UI slots, how a buy lands in the stockpile, and what is logged so the owner can measure the bank exploit. Quote NOTES.md n1 and q3.

## Resolution

Grilling round 1. Q1 changed by the owner, Q2 amended by the owner, all else accepted. Quote NOTES.md n1, q3.

- **Rate (changed).** Very bad at the start, and an upgrade makes it better. The base rate is 5:1 in ring terms: 5 gold ring bases (500 gold) buy 1 ring base of another resource. At today's bases that is 5 gold per food, about 16.7 per wood and about 41.7 per stone. The rate is stored as one ratio in data (`5`), and the prices follow the resources' ring bases, so they move when those change. Gold is never sold.
- **Upgrades.** The rate is an effect an upgrade can change. The upgrade steps and their cost are set in ticket 09, not here.
- **Price shape.** Flat. No rise with use and no cap in V1.
- **Screen.** Pick a resource, a stepper picks how many, the gold cost shows rounded up to whole gold, a Buy button spends it. No buying past your gold.
- **Landing.** The stockpile, at once. Workers still move it onto scaffolds.
- **Multipliers.** None. A purchase is not earning.
- **Exploit test.** Every buy is logged in the `marketplace` feature data: time, resource, amount, gold spent. Kept 7 days. The screen shows "Bought today" per resource.
- **Needs the building.** Buying works only while a Marketplace is `ready`. Deleting it erases its log.
- **Fog (not V1).** A cap on buying, perhaps 100% of your daily max per resource. Needs more iterations. Written on the map.

## Amendment (from ticket 09)

No Marketplace upgrades in V1. The rate is a fixed 5:1. It stays one number in data (`exchangeRate`) so an upgrade map can change it later.
