# Raw brainstorm: terrain and roads

Verbatim from the owner. Never edit. Quote it from tickets.

## First message (2026-12-18)

* I think resources should always be collected to the stockpile, and building always comes with its own drain. Think of it like you bring the resources to the stockpile, then the workers have to get those resources from the stockpile to construct those buildings. This maintains the "you have to move to progress" goal in mind. In my playtests so far it's not satisfying going days at a time with your resources stuck at 0, since they're all being funneled into different buildings
* I'd like for there to be some purpose to where you place your buildings, right now it's purely aesthetic. Some ideas I have are that distance from buildings to stockpile should matter (close = faster gain, faster build?), and "roads" can be introduced that are 1x1 each and connect buildings to each other. If a building is connected via roads to its village hall it gains some boost. This opens up some design space to play around proximity as a game mechanic. Other placement ideas: buildings that boost others - something like "ox carts" which, for any quarry or lumber mill 1 or 2 tiles away from it drastically improves collection speed. Environments - plains, farms placed on it gain a boost. Woods: lumber mills placed on it gain a boost. Mountains: quarries placed on it gain a boost. Etc. not sure if these would be randomized per world or if it'd be one static map for fairness. Maybe a switch to keep your progress but randomize the map layout or something
* Also open to other proximity based mechanics that might make sense

## Grilling round 1 answers (2026-12-28)

q1: yes, new map. Not entirely sure about the destination. The stockpile change honestly feels very minimal, collected resources would just go to the stockpile and the worker timing queue would take over. If anything it would primarily be code removal. I'm actually making this change now. What I'm more concerned with is fleshing out the upgrade system and seeing how to make building placement matter. Let's make this map first about the terrain and road systems, then once that's in a good place see how upgrades can slot into that.
q2: Yes
q3: yes
q4: My hunch is to say that it improves the bonuses offered by that building if it's closer and/or attached via road. Earning was never strictly tied to the rings alone. It's just the base number that's multiplied by production buildings. That's the whole "idle game" mechanic at work
q5: For now, the village hall. Might make it its own building at once point but let's leave it combined for now
q6: Resources yes, build time no. It's fine if these are instant. For starters let's say a building connected via roads to the village hall get a separate 1.5x multiplier. Side note, if buildings are touching, they should count as being "road-connected". Essentially, treat every tile with a (completed) building on it as a road in code
q7: Fixed map right now, it should be set up such that the entire map is "known" but the boundaries expose more terrain as you upgrade. Shuffle, archetypes as fog. Could be potential for multiple cities down the road with "forest" "mountains" biomes that randomize with emphasis on those terrain tiles.
q8: Let's file ox carts away as a potential upgrade to quarries down the road. Just get roads dialed in for now. As long as there's still a boosters stub that's fine for now.
q9: None of these (yet) but they're good thoughts

## Ticket 01 grilling, round 1 answers (2026-12-28)

Q1: yes
q2: yes
q3: yes
q4: No, only lumber mills can be placed in woods, only quarries on mountains. Might take extra artwork but I want the buildings to "blend" into the terrain. Can build anything on plains. When I say "built on", I mean their buildable area can overlap with the terrain pieces. More overlap gives a bigger bonus
q5: yes, there should be a "fence" or other signifier that it's out of your buildable range
q6: Yes, this would make it easy to randomize/customize later
q7: yes
q8: yes, for now

## Ticket 01 grilling, round 2 answers (2026-12-28)

Yes to all, use your recommendations

## Ticket 02 grilling answers (2026-12-28)

Round 1:
q1: yes, might rethink this later but this is a good start
q2: Let's actually make this the additive bonus. Instead of being the flat 10 or whatever, it should be like +10 per tile on relevant terrain. Use This makes farms lobsided since they'll always be fully on plains, but that can be tweaked later. One thought is to add a "fields" terrain so that farms also need to be placed intentionally
q3: yes
q4: max of what? This is different now with q2, just have it be a flat additive bonus per overlapping tile
q5: yes, similar to how workers are assigned it collects based on how many overlapping tiles there are when the sync happens
q6: Yes, I think. This can potentially take over the current flat bonus when you place a building. Though this number will likely be modifiable when upgrades come along

Round 2:
q1: Make it 0 when you place it, farms +2 per tile, lumber +1 per tile, quarry .5 per tile
q2: No, that's not how it works, the base value is what you earn when there's nothing placed. A building with no matching terrain will just not increase that base number. The worker multiplier is applied to the sum of that base number plus all buildings' terrain bonuses
q3: yes
q4: No, add fields as terrain
q5: yes

Round 3:
Q1: yes
q2: yes
q3: For now yes, depending how playtesting goes I may remove the restrictions

## Ticket 03 grilling answers (2026-12-29)

Round 1:
1 yes
2 no, let's have it scale. That's part of the optimization process is to try to do it with as few roads as possible
3 yes
4 yes
5 yes
6 yes
7 yes

Round 2:
1 yes
2 yes
3 level 2

## Ticket 04 grilling answers (2026-12-29)

Round 1:
1: for now let's have it be another 1.5x multipler (like workers) to the associated building per resource. It should be a big boost to encourage you to keep buildings connected
2 all buildings should have room to benefit in some form. TBD on specifically what.
3 yes
4 "connection" should be somewhat modular. It should be a flexible data strucutre so that different buildings can have different "connected" effects. It just so happens that each basic production building does the same thing
5 Yes for now, that will likely come with the next building pass
6 We're still early enough that broader API changes are fine, the playtest data is fine to reset. But yes, add a "connected". Reminder that it should be custom per building as to what that does
7 yes, though these badges are getting cluttered fast. Will revisit later

Round 2:
1 yes. Simple example formula:

(30 base + 3 farm1 + 4farm2) * 1.1^(workers) * 1.5 * 1.5 (connected bonuses for both farms)

2 yes
