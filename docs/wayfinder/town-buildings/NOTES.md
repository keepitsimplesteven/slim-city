# Notes: Town buildings (raw brainstorm, verbatim)

Never edit. Quote it from tickets.

> This may or may not need to be wayfinder-ed, but let's get going on fleshing out the current "coming soon" buildings. Right now let's work on marketplace, mission board, and scope out a new "dock".

**n1. Marketplace**

> Contrary to the original plan, marketplace will actually just be a place to swap materials. For starters it should just be gold that can be used to purchase the other resources as proof of concept. With the current state of scaling there's a good chance you can just load up on banks then buy whatever materials you want faster than you'd gain them naturally, but i'd like to see how easy that is to exploit.

**n2. Mission board**

> Mission board for starters should give out three tasks per day (reset at midnight when the rings do), easy medium and hard.  Each task should come with easy/medium/hard editions, with scaling rewards each. Some starter examples:
>
> "Patrol": Walk 1000/2500/7500 steps. Reward: flat gold
> "Courier": Run 1/3/5 miles. Reward: flat wood
> "Town repairs": Do a 5/10/15 minute strength exercise (Any of "functional strength training", "HIIT", "core training" etc. from the workouts app). Reward: flat stone
> "Reflection": do a 1/3/5 minute "breathe" mindfulness session. Reward: flat food
>
> A lot of this will come down to what's possible by iOS. Start with these, or similar.

**n3. Dock**

> The dock is the multiplayer experience where you can link with other players. For now it'll be offline-only with simulated cities you can pair with. The basic idea is that you choose another player, and choose materials to "trade". The way it works is that you'll give a percentage of the resource you choose to the other player, while generating 100% for yourself. Example: You and player 2 offer to trade wood for food. You gain 100% of your wood from exercise, and player 2 gets 25% (configurable) of what you earned. On the flip side, they gain 100% of their food from move calories, and you get 25%.

## Settled while charting (grilling round 1)

- **q1.** One map, one spec for all three buildings.
- **q3.** Marketplace swaps gold for the other three resources at a fixed price from data. One way only, no selling.
- **q4.** Mission progress counts from midnight on. Done missions wait for a tap to collect. Uncollected rewards are lost at midnight.
- **q5.** Each day has three slots (easy, medium, hard). Each slot picks one of four kinds. The pick is random, seeded by date. The tier sets target and reward. Kinds: Patrol, Courier, Town repairs, Reflection.
- **q6.** Flat reward per tier from data. Starting guess 1x, 2.5x, 6x of a base per resource.
- **q7.** Add the mindful-minutes permission. Courier counts running workouts only.
- **q8.** Dock partners are fake cities made by us: a fixed list, each with a name and a daily effort level on a simple fake curve. One partner at a time, one trade each. Four to start.
- **q9.** You pick what you send and what you receive. You get 100% of yours. The partner's share is 25% from data. You get 25% of what they earn in their chosen resource. A trade lasts until changed. Only new earnings count, not stock.
- **q10.** Out of scope: real servers, accounts, real players, trading with gold or stock.
