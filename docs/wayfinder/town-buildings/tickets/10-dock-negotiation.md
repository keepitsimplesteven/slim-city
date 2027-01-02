---
type: grilling
status: closed
blocked-by: []
claimed: kiss-agent
---

# Dock negotiation rules

## Question

Contracts are now agreed by a back-and-forth (ticket 08, round 2). You send an offer (what I give, what I want, the term). The fake city can accept, decline or counter. This repeats until both accept or someone cancels. Decide: how a fake city chooses its reply (a rule from its profile, any randomness, seeded or not), what a counter may change (what they give, what they want, the term), how long a reply takes and whether it works while the app is closed, a limit on rounds, whether an open offer expires, whether you may have an offer open while a contract runs, and how the real-server version would fit `PartnerSource`. Quote NOTES.md n3 and the owner's round 2 message in ticket 08. This supersedes "the fake city agrees on the spot" in ticket 07.

## Resolution

Grilling round 1. The owner simplified most of it. Quote the owner's round 1 answers.

**Fake cities always agree.** Negotiation rules are for human players later. A fake city:
- Accepts every offer you send, after a delay of a few seconds (data, 5 s to start).
- Accepts a counter you send back to an offer it sent, the same way.
- Never declines, never counters, and gives no reason.
- Has no score, no mood and no randomness in its reply. There is no round limit.

**Offers from cities.** When you have no active contract, a city sends you an offer now and then.
- 1 to 2 offers a day at most (data). Which city, when, and what is in the offer come from a seeded roll per date, so every phone sees the same.
- An offer holds: what the city gives (its strongest resource), what it asks (a resource it is weak in) and a term. The offer shape follows ticket 08: I need, I offer, For.
- You can accept, decline, or counter. A counter is accepted at once, after the few seconds.
- A notification says a city sent an offer.
- Arrival is worked out at sync time, the same way as other timed events.

**Slots.**
- You can hold up to 3 negotiations at once, counting offers you sent and offers you got.
- At 3, you cannot send a new offer and no city sends you one.
- The first accepted contract voids every other open negotiation.
- Only one contract runs at a time.

**Expiry.** An offer waiting on you expires after 24 hours (data). The negotiation then closes and frees its slot. Your own offers get an answer in seconds, so they do not wait.

**Seam.** `NegotiationSource` sits next to `PartnerSource`. It takes an offer and gives back a reply, now or later, and it can also deliver offers made by others. The fake one follows the rules above. A real server would carry real players. The threads and their slots are saved in the `dock` feature data.

**Data.** `negotiationSlots` (3), `replyDelaySeconds` (5), `offersPerDay` (1 to 2), `offerExpiryHours` (24).

**Supersedes** "the fake city agrees on the spot" in ticket 07 only in that there is now a short delay, an offer step and slots. Contract terms, shares and payout in ticket 07 stand.
