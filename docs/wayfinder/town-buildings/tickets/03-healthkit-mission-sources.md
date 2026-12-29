---
type: research
status: closed
blocked-by: []
claimed: kiss-agent
---

# HealthKit sources for missions

## Question

What can iOS read for each starter mission? Check steps, running distance (workouts only), strength/HIIT/core workout types and their minutes, and Breathe mindfulness sessions (Mindful Minutes, new read permission). Report read types, units, delay, Watch versus phone, and any gap. Quote NOTES.md n2, q7. Findings go in research/03-healthkit-mission-sources.md.

## Resolution

Full findings: [research/03-healthkit-mission-sources.md](../research/03-healthkit-mission-sources.md).

- **Steps:** `stepCount`, a count. Phone and Watch both write it, so use a statistics query to avoid double counting.
- **Running miles:** `HKWorkout` of type running, distance from workout statistics (`HKWorkout.totalDistance` is deprecated). Plain distance samples include walking, so they do not fit "running only".
- **Strength minutes:** `HKWorkout` types functional strength, HIIT and core. Minutes are `HKWorkout.duration`. The list of counted types must be written out in data.
- **Breathe:** `mindfulSession` samples, minutes are end minus start. Needs a new read permission. Breathe cannot be told apart from other mindfulness apps by type. A denied read looks like zero.
- **Delay:** Watch-to-phone delay is not documented. Background delivery is hourly at best.
