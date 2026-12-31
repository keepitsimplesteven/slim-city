# Raw brainstorm: upgrades

Verbatim from the owner. Never edit. Quote it from tickets.

## First message (2026-12-31)

The updates to marketplace and dock are still being built, but let's start a $wayfinder on a full runthrough on upgrades for each building. Some things I'm trying to settle in on:

* Linear upgrades vs. branching paths vs "hotspots", which may allow the two to coexist. Like a sawmill has 2 "hotspots" on it, and you can put any one of 3 upgrades on each hotspot
  * Just house 1/2/3/4? or
  * House -> pick an upgrade: large family: +3 people OR carpenter: +1 person, +1 max worker or
  * sawmill -> 2 hotspots total, 3 potential upgrades: axe sharpener (+.05 mult per active worker), extra axe (+1 assignable worker), storage hutch (+1 wood per matching forest terrain)

Then once that's settled some upgrades for each building

## Grilling round 1 answers (2026-12-31)

q1: yes (destination: a spec plus a full upgrade list for every building)
q2: yes... I think. Basically a single hotspot and one choice is our current upgrade situation, right? That solution feels the most modular/expandable
q3: yes (Hall stays linear)
q4: they're mostly done now, you can treat the spec as the starting point to build upgrades off of
q5: yes (upgrades may touch terrain adds, connected effects, worker slots, house people)
q6: yes (local markdown, branch docs/wayfinder-upgrades)

## Ticket 01 grilling, round 1 answers (2026-12-31)

q1: yes
q2: yes
q3: not necessarily, but I may change on this. Like in my example you could pick 3 extra axes for your 3 hotspots and have 6 workers there. I can see this being hard to balance so I may change that up
q4: no, they should be deletable and refundable, the same as building. I envision the upgrade menu having blank + tiles when they're empty, and when something's upgraded it takes that slot. If you tap into that it either lets you upgrade or destroy it
q5: yes, I think
q6: yes
q7: yes

## Ticket 01 grilling, round 2 answers (2026-12-31)

Yes to all, for 7, maybe hotspots can be locked behind town hall upgrades. Like for lumber you get the first one when it unlocks, then 1 at town hall 3, then 1 at town hall 5

## Ticket 02 grilling, round 1 answers (2026-12-31)

1 additive to what the building offers, it would become 1.15 per worker
2 how is terrain bonus found? I imagine it just being additive to that. Like if it's terrain bonus 6, it gets +6 base. If that isn't known on the building then yes add perTile
3 yes, for now. Trying to use what's in place already before building out new effects
4 yes
5 yes
6 yes
7 yes, for now. Still eyeing the "neighbors" system but it currently only applies to roads
