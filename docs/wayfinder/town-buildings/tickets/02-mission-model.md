---
type: grilling
status: closed
blocked-by: []
claimed: kiss-agent
---

# Mission model and daily roll

## Question

How do daily missions work? Decide: the data shape (kind, tier targets, reward), the date-seeded pick for three slots, the midnight reset (same as rings), how progress is counted from midnight, the states (active, done, collected), what happens to uncollected rewards, and how the timed log or feature data stores it. Quote NOTES.md n2, q4, q5.

## Resolution

Grilling round 1, all answers accepted. Quote NOTES.md n2, q4, q5.

- **Day.** The same local day as the rings, named by `DayKey`. Midnight on the phone clock. No new mechanism.
- **Roll.** Three slots: easy, medium, hard. The seed is the date plus the slot. Each slot rolls one kind, and the three kinds differ, so there are no repeats in a day. Every mission can be finished the same day. The roll is the same on any phone.
- **Counting.** Missions count only once the Mission board is built (`ready`). Counting starts at midnight of that day, so early steps count even if the board was built at noon.
- **Progress is not saved.** It is read live from HealthKit for today. Only the day's roll and the collected flags are saved, under the `missionBoard` feature data.
- **States.** active, done, collected. Done sticks even if HealthKit data later falls. A tap collects once, and the reward goes to the stockpile.
- **Missed days.** An uncollected reward is lost at midnight. No catch-up.
- **Typed-in data.** Counts, under the same switch the rings use.
- **One board.** Only one can be built. Deleting it erases its feature data (MVP ticket 09), except the collected flags, which stay so that a rebuild cannot reroll rewards.
