---
type: grilling
status: closed
blocked-by: []
claimed: kiss-agent
---

# Mission targets and rewards

## Question

Fix the four starter kinds: targets per tier, reward resource and size per tier (starting guess 1x, 2.5x, 6x of a base), and swaps for any kind iOS cannot support (ticket 03). Quote NOTES.md n2, q6, q7.

## Resolution

Grilling round 1. Q3 was changed by the owner; all other answers accepted. Quote NOTES.md n2, q6, q7.

**Targets** (data; distance in meters, time in minutes, shown as miles):

| Kind | Resource | Easy | Medium | Hard |
|---|---|---|---|---|
| Patrol | gold | 1000 steps | 2500 | 7500 |
| Courier | wood | 1 mile | 3 | 5 |
| Town repairs | stone | 5 min | 10 | 15 |
| Reflection | food | 1 min | 3 | 5 |

**Reward.** Base is a quarter of the resource's full ring base, paid 1x, 2.5x and 6x by tier:

| Kind | Easy | Medium | Hard |
|---|---|---|---|
| Patrol (gold) | 25 | 62 | 150 |
| Courier (wood) | 8 | 20 | 48 |
| Town repairs (stone) | 3 | 8 | 18 |
| Reflection (food) | 25 | 62 | 150 |

**Multipliers (changed).** Not flat. Reward = tier amount x that resource's multipliers, the same producer multipliers as the live earning formula (MVP ticket 03). It takes no adds and no progress factor. The multipliers are read from the city at the moment of the collect tap. Mission rewards scale with the city, so they stay worth a tap. All numbers are data.

**Counting.**
- Mission steps still fill the gold ring too.
- Courier: the day's total miles from running workouts. Walking does not count.
- Town repairs: the day's total minutes from functional strength, traditional strength, HIIT and core workouts. The list is data.
- Reflection: any Mindful Minutes session. Breathe cannot be told apart (ticket 03).
- If the mindful permission is denied, Reflection leaves the roll and the three slots pick from the other three kinds.

## Amendment (from ticket 09)

iOS hides whether a Health read was denied. So Reflection cannot leave the roll on a denial, as written above. It always stays in the roll, and its card shows a hint while progress is 0. See ticket 09.

## Amendment (from ticket 09)

Superseded: see the second amendment in ticket 09. Reflection leaves the roll when no Mindful Minutes sample exists in the last 30 days.
