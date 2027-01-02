---
type: grilling
status: closed
blocked-by: []
claimed: kiss-agent
---

# Dock partners

## Question

Who are the fake partners? Decide: the fixed list (four to start), name and effort level, the fake daily earning curve and which resources each earns, the seed, and the interface that a real server would replace later. Quote NOTES.md n3, q8.

## Resolution

Grilling round 1, all accepted. Q4 is dropped and Q7 is changed by the owner. Quote NOTES.md n3, q8.

- **Cities.** Four, in data. Each has a name, a one-line description and a profile (how full each ring is on a normal day):

| City | Food | Wood | Stone | Gold |
|---|---|---|---|---|
| Greenmere (farmers) | 100% | 40% | 50% | 60% |
| Ironhaven (miners) | 50% | 60% | 100% | 40% |
| Timberfall (loggers) | 60% | 100% | 50% | 50% |
| Goldcrest (traders) | 40% | 50% | 40% | 100% |

- **Their earnings.** Ring base x profile x a city multiplier (1.0 for all at the start, standing for its buildings). This formula is only for the fake cities' own gain curves.
- **Daily wobble.** Plus or minus 20% per city, per resource, per date, from a seeded roll. Same on any phone. Nothing is saved.
- **No time-of-day curve (Q4 dropped).** The owner said timing does not matter here. A city earns a day total.
- **Shipments (Q7 changed).** What you get from a partner is a shipment. It arrives at midnight, at the start of the next day, for the day that just ended. When a thing was earned inside the day does not matter.
- **What the city does with you.** The screen shows the city's share ("Ironhaven got 25 wood"). Nothing is saved for the city.
- **Open cities.** All four are open once the Dock is built. One trade at a time. Switching is allowed. The list is shown plain for now.
- **The server seam.** One small interface, `PartnerSource`. It lists partners and answers: what did this partner earn of this resource on this day? The fake one reads data and the seeded wobble. A real server replaces it later. Nothing else knows which one is used.

## Amendment (from ticket 07)

Ticket 07 brought back a time curve for the fake cities, because a contract window can start mid-day. A fake city spreads its day total evenly from 06:00 to 22:00 local. The interface `PartnerSource` now answers: what did this partner earn of this resource between time A and time B, and is it final or pending. The midnight shipment is gone; a contract pays when its term ends.
