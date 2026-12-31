---
type: prototype
status: open
blocked-by: [07]
claimed: kiss-agent
---

# Dock screen

## Question

How should the Dock look and behave? Partner list, trade picker, current trade, what you gave and got today. A click prototype, linked from the ticket. Slots and behavior only.

## Prototype

[prototypes/08-dock.html](../prototypes/08-dock.html): three variants (A cities first, B sentence builder, C tabs). A side panel fakes time and earnings, and can set the city data to pending. Verdict: pending.

**Round 1 verdict.** None of A, B or C. B was closest. The owner asked for a different flow, built as round 2: [prototypes/08-dock-v2.html](../prototypes/08-dock-v2.html).

Flow: with no contract, you see only the list of cities. Pick a city and send an offer ("I give x, I want y", plus a term). The city can accept, decline or counter. A counter can be accepted, declined, or countered back. This goes on until both accept or someone cancels. A signed contract shows B's second screen (route diagram, progress, so far sent and received, log). The city's reply rule is a placeholder, set in ticket 10. Verdict on round 2: pending.
