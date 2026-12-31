---
type: prototype
status: closed
blocked-by: [07]
claimed: kiss-agent
---

# Dock screen

## Question

How should the Dock look and behave? Partner list, trade picker, current trade, what you gave and got today. A click prototype, linked from the ticket. Slots and behavior only.

## Prototype

[prototypes/08-dock.html](../prototypes/08-dock.html): three variants (A cities first, B sentence builder, C tabs). A side panel fakes time and earnings, and can set the city data to pending. Verdict: pending.

**Round 1 verdict.** None of A, B or C. B was closest. The owner asked for a different flow, built as round 2: [prototypes/08-dock-v2.html](../prototypes/08-dock-v2.html).

Flow: with no contract, you see only the list of cities. Pick a city and send an offer ("I give x, I want y", plus a term). The city can accept, decline or counter. A counter can be accepted, declined, or countered back. This goes on until both accept or someone cancels. A signed contract shows B's second screen (route diagram, progress, so far sent and received, log). The city's reply rule is a placeholder, set in ticket 10. Verdict on round 2: accepted.

## Resolution

Round 2, with the owner's form change, is accepted. Quote the owner's round 2 messages.

- **No contract.** The screen is only the list of cities (name, tag, strengths). The log sits below it.
- **Offer form.** Strictly three rows, no sentence: "I need [resource]", "I offer [resource]", "For [24, 48 or 72 hours]". No amount and no percent anywhere in the offer. Info text: "The longer the contract, the greater the share of goods you receive."
- **Negotiation.** Send an offer. The city can accept, decline or counter. A counter shows what changed. You can accept and sign, counter back, decline, or cancel. This repeats until both accept or someone cancels. The thread of offers is shown. Rules for the city's reply are ticket 10.
- **Contract screen.** A route diagram (you, the resources, the city), the term, time left, a progress bar, "so far you sent" and "so far you will receive", and a Cancel button that asks again and says you get nothing. A "Waiting for <city>" pill shows when the payout is pending.
- **Log.** "With <city> (48 h): You sent 25 wood / You received 7 stone."
- **Resources.** Food, wood and stone only.
- **Prototype** stays as the primary source: [prototypes/08-dock-v2.html](../prototypes/08-dock-v2.html).

## Amendment (from ticket 10)

The city list also shows incoming offers from cities (accept, decline, counter) and a count of open negotiations out of 3. Offers waiting on you show a 24 hour timer. The screens are otherwise as accepted above.
