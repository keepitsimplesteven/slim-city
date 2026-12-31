---
type: grilling
status: open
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
