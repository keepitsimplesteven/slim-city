---
type: prototype
status: closed
blocked-by: []
claimed: kiss-agent
---

# Mission board screen

## Question

How should the Mission board look and behave? Three slots, progress, collect tap, reset time, empty and done states. A click prototype, linked from the ticket. Slots and behavior only; the owner picks the look.

## Prototype

[prototypes/05-mission-board.html](../prototypes/05-mission-board.html): three variants (A stacked cards, B one at a time with a big ring, C checklist with a day total). Fake HealthKit sliders, multiplier slider, next day, deny mindful, remove board. Open the file, switch with the bar or the arrow keys. Verdict: variant A wins.

## Resolution

Variant A, stacked cards, wins. The owner viewed all three.

- **Layout.** A sheet titled "Mission board" with "New missions at midnight" and a "hours left" pill. Under it, three cards stacked, in order easy, medium, hard.
- **Card.** Kind icon, name, a tier tag (Easy, Medium, Hard), a one-line blurb, a progress bar, and "progress / target unit". At the right: the reward, and one button.
- **States.** In progress (button off), done (green outline, Collect button pulses), collected (card dims, "Collected").
- **Footer.** All collected shows "All done for today. Come back after midnight." If mindful is denied, a line says there is no Reflection today. If any multiplier is above 1, a line says rewards include building multipliers.
- **Reward shown** is the final number: tier amount times the resource multiplier (ticket 04).
- **No building.** With no Mission board built, a one-line empty state says to build one.
- **Not in V1.** Collect all. The owner said it is nice, not needed.
- **Prototype** stays as the primary source on this branch: [prototypes/05-mission-board.html](../prototypes/05-mission-board.html).
