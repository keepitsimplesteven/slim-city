---
type: grilling
status: closed
blocked-by: []
claimed: kiss-agent
---

# Dock trade rule

## Question

How does a trade work? Decide: pick partner, send resource and receive resource, the share (25%, data), how your gain from the partner's earnings is computed per sync (new earnings only), where it lands, how it is stored and logged on the timed log, what happens on change or cancel, and what is shown. Quote NOTES.md n3, q9.

Added by ticket 06: what you get from a partner is a shipment that arrives at midnight, for the day just ended. Decide how that fits the rule: when your own share to the partner is counted, where the shipment shows, and what happens to a shipment if you change or cancel the trade.

## Resolution

Grilling round 1, then the owner proposed contracts (round 2). Contracts replace the midnight shipment. Quote NOTES.md n3, q9.

**The contract.**
- Starts the moment you sign. One at a time. You pick the city, the resource you send, the resource you receive, and a term.
- Resources: food, wood and stone, in any pair. The same resource both ways is fine. Gold is left out (it feeds the Marketplace).
- Terms and shares (data): 24 h at 25%, 48 h at 30%, 72 h at 35%. Dock levels and upgrades will move these, set in ticket 09 or later.
- The fake city agrees on the spot.

**Who gets what.**
- You receive the share of what the city earned of your chosen resource inside the window. Your own earnings are not touched. No multipliers on the payout.
- The city receives the share of what you earned of your sent resource inside the window. This is display only. Nothing is saved for it and your stock is untouched.

**Counting inside the window (precise).**
- Your side: add up `EarnEvent`s with a time in `[start, end]`. Each event already carries the time of the Health sample that made it. Progress with no samples is priced at the last sync or day start, so those can be off by hours. This is accepted.
- The city side: `PartnerSource` is asked for what the city earned of a resource between time A and time B. The fake city brings back a time curve (reversing the "no curve" choice of ticket 06): its day total spreads evenly from 06:00 to 22:00 local. A real server would give real timestamps.
- A term settles at the first sync after it ends, so late Watch samples with an earlier end time still count.

**Payout.**
- One lump into the stockpile when the term ends, plus a notification. If you are away, it lands when you open the app.
- `PartnerSource` answers either final or pending. Pending means the city's data is not up to date through the end of the term. Then the payout holds and the Dock shows "Waiting for <city>". Fake cities are always final. A real server will use pending.
- The daily summary and the Dock show "You sent 25 wood to Ironhaven / You received 7 stone from Ironhaven". A 7-day log is in the `dock` feature data.

**Leaving.**
- Cancel early and you get nothing.
- After a term ends, the contract is over. Sign a new one at once if you want. No auto-renew in V1. An upgrade may add it later.
- Deleting the Dock ends the contract and erases its data. A payout not yet made is lost.

**Known gap.** The term runs on the phone clock (MVP ticket 04). Moving the clock forward could cut a term short. Server time fixes it later.

## Amendment (from ticket 08)

A contract is now reached by negotiation, not by the city agreeing on the spot. See ticket 10. Everything else here stands: terms, shares, windows, payout, pending, cancel.
