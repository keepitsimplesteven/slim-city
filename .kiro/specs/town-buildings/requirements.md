# Requirements: Town buildings (Marketplace, Mission board, Dock)

## Introduction

Two "coming soon" stubs become real features, and a third building is added:

1. **Marketplace.** A place to swap gold for the other resources. It is a proof of concept, and a test of how easy gold is to exploit.
2. **Mission board.** Three daily missions (easy, medium, hard) made from real Health data, paid in resources.
3. **Dock.** The first step toward multiplayer. Offline for now: you make timed trade contracts with four simulated cities.

Source: the wayfinder map at `docs/wayfinder/town-buildings/MAP.md` and its ten closed tickets. Ticket numbers appear as `(T01)` to `(T10)`. Where a later ticket changed an earlier one, the later text wins. The owner's own words are in `docs/wayfinder/town-buildings/NOTES.md` and in the ticket resolutions.

Rules that apply to every requirement:

- Every tunable number is **data, not code**, in `SlimCityCore/Sources/SlimCityCore/Resources/game-data.json`: prices, targets, rewards, terms, shares, slots, delays, city profiles, unlock levels.
- This spec describes slots and behavior. It makes no look-and-feel choices. The owner decides the look by hand. Every UI item below is a slot.
- Each feature stores its own data under its `featureId` (MVP T09). Deleting its building erases that data. The one exception is the Mission board's collected flags (R3.12).
- Earning, the stockpile (the city wallet) and the timed log work as built today. This spec adds to them and does not change how rings pay.
- Playtest data may be reset. Bump `schemaVersion` so `wipeIfSchemaChanged` clears old saves.
- A hook that is built but switched off is marked **[HOOK: OFF]**.

## Glossary

| Term | Meaning |
|---|---|
| Stockpile | The city wallet (`CityState.wallet`). Workers pull from it onto scaffolds. |
| Ring base | `resources[r].base` in data: food 100, wood 30, stone 12, gold 100. |
| Mission kind | One of Patrol, Courier, Town repairs, Reflection. |
| Slot | One of the three daily missions: easy, medium, hard. |
| Tier | Easy, medium or hard. It picks the target and the reward size. |
| City | A simulated trade partner on the Dock. |
| Contract | A timed trade with one city: what you need, what you offer, and a term. |
| Term | A contract length: 24, 48 or 72 hours. |
| Share | The part of a city's earnings you receive. It depends on the term. |
| Offer | A proposed contract, sent by you or by a city. |
| Negotiation | One open offer thread. You may hold up to three. |
| Window | The time from when a contract is signed to when its term ends. |

## Requirements

### R1. Features and the stub contract (T09)

1. `FeatureRegistry.registered` contains `missionBoard`, `marketplace` and `dock`. An `open` building with one of these `featureId`s opens its own screen. The shared "coming soon" screen no longer shows for them.
2. Each building keeps one feature record under its `featureId` (R3.11, R2.7, R7.12). It is saved with `saveFeature` and erased with `deleteFeature` when the building is deleted (MVP R10.8). The one exception is R3.12.
3. A feature is usable only while its building is `ready` or `open`. A scaffold does nothing.
4. Only one of each of the three buildings may stand in a city.
5. The catalog entries are in R10.

### R2. Marketplace (T01)

1. The Marketplace swaps **gold** for **food, wood or stone**. One way only. There is no selling and no gold purchase.
2. The price is fixed, not rising with use, and has no daily cap.
3. The rate is one number in data, `exchangeRate`, starting at **5**. It means 5 gold ring bases buy 1 ring base of another resource. The gold cost of `n` units of resource `r` is `ceil(n x exchangeRate x goldBase / base_r)`, where `goldBase` is the gold ring base and `base_r` the ring base of `r`. With today's numbers that is 5 gold per food, about 16.7 per wood and about 41.7 per stone. The number is never changed in play in V1 (R10.5).
4. The screen has: a resource pick, a stepper for how many, the gold cost shown (rounded up to whole gold), and a Buy button. Buy is disabled when gold is short or `n` is 0.
5. A buy takes the gold from the stockpile and puts the resource in the stockpile at once. Workers still move it onto scaffolds. Building multipliers do not apply.
6. Every buy is logged in the `marketplace` record: time, resource, amount, gold spent. Entries older than `logRetentionDays` (7) are dropped.
7. The screen shows "Bought today" per resource, counted from the log.
8. **[Fog, not V1]** A cap on buying is out of scope (map, out of scope).

### R3. Mission board (T02, T03, T04, T05)

1. A **mission day** is the same local day the rings use, named by `DayKey`. It ends at local midnight on the phone clock.
2. Each day has three **slots**: easy, medium, hard. A seeded roll for the date gives three **different** kinds, one per slot. The roll is the same on any phone. It is worked out from the date and is not saved.
3. The kinds, targets and reward resource are in data (T04):

   | Kind | Resource | Easy | Medium | Hard |
   |---|---|---|---|---|
   | Patrol | gold | 1000 steps | 2500 | 7500 |
   | Courier | wood | 1 mile | 3 | 5 |
   | Town repairs | stone | 5 min | 10 | 15 |
   | Reflection | food | 1 min | 3 | 5 |

   Distance is stored in meters and shown as miles.
4. **Counting.** Missions count only while the Mission board is built (R1.3). Counting starts at local midnight of the mission day, so earlier activity that day counts even if the board was built later that day. Progress is read live from Health for today and is not saved.
   - Patrol: the day's steps.
   - Courier: the day's total distance from **running** workouts only. Walking does not count.
   - Town repairs: the day's total minutes (`HKWorkout.duration`) of the workout types in the data list `strengthWorkoutTypes`: functional strength, traditional strength, HIIT and core training.
   - Reflection: the day's total Mindful Minutes (end minus start of `mindfulSession` samples). Breathe cannot be told apart from other mindfulness apps. All of them count.
5. Typed-in Health data counts, under the same switch as the rings (MVP T04, `typedInFilter` **[HOOK: OFF]**).
6. **States.** `active`, `done`, `collected`. A mission becomes `done` when progress reaches its target. `done` stays even if Health data later falls. It is saved in the `missionBoard` record for that date.
7. **Reward.** Reward = tier amount x the resource's multipliers. The tier amount is `rewardBase x tierMultiplier`. `rewardBase` is set per kind in data (gold 25, wood 8, stone 3, food 25, about a quarter of the ring base). `tierMultiplier` is 1, 2.5, 6. The multipliers are the product of `workerMultiplier x connectedMultiplier x otherMultiplier` from `EarningEngine.Breakdown` for that resource, read at the moment of the collect tap. No adds and no progress factor. Starting amounts at multiplier 1:

   | Kind | Easy | Medium | Hard |
   |---|---|---|---|
   | Patrol (gold) | 25 | 63 | 150 |
   | Courier (wood) | 8 | 20 | 48 |
   | Town repairs (stone) | 3 | 8 | 18 |
   | Reflection (food) | 25 | 63 | 150 |

   Amounts are rounded to whole numbers, halves up (so 62.5 is 63 and 7.5 is 8). The owner's accepted table showed 62 for 62.5, which was a rounding slip in the ticket.
8. Tapping Collect on a `done` mission puts the reward in the stockpile once and marks it `collected`. A `collected` mission cannot be collected again.
9. An uncollected reward is lost at midnight. There is no catch-up for missed days.
10. Mission steps still fill the gold ring as before. Missions do not take progress from the rings.
11. **Saved:** the `missionBoard` record holds, per date, the `done` and `collected` flags (R3.6, R3.8). Nothing else.
12. Deleting the Mission board erases the record **except the collected flags for today**, so a rebuild on the same day cannot collect again. The flags for older days are dropped with the log retention (7 days).
13. **Reflection drops out** of the roll when Health holds no Mindful Minutes sample in the last 30 days (`reflectionLookbackDays`). The roll is then three of the other three kinds. The board shows the note: "No Mindful Minutes found in the last 30 days. Do a Breathe session, or allow access in Settings, Health, Data Access, to get Reflection tasks." iOS hides a denied read, so this data signal is the only one the app has (T03, T09).
14. The Mindful Minutes read is asked at first run with the other Health reads (MVP T16). It is not asked later.
15. **Screen (T05, variant A).** Title "Mission board" and "New missions at midnight", with hours left until midnight. Three stacked cards in order easy, medium, hard. A card shows: kind icon and name, a tier tag, a one-line description, a progress bar, "progress / target unit", the reward, and one button. The button is disabled while `active`, shows Collect while `done`, and shows "Collected" afterward. Done cards have an outline. Collected cards are dimmed. With all three collected, a line says "All done for today. Come back after midnight." A line says rewards include building multipliers when any is above 1. With no Mission board built, a one-line empty state says to build one. A "Collect all" button is **not** in V1.

### R4. Health reads for missions (T03)

1. The app reads, per local day: steps; running workouts' distance; the minutes of the listed workout types; Mindful Minutes. Steps and workouts are already authorized. `mindfulSession` and `distanceWalkingRunning` are new read types, requested at first run. An install that was asked before sees the ask once more, because the read set changed (decision 35).
2. Running distance comes from workout statistics (`distanceWalkingRunning` for `.running` workouts). `HKWorkout.totalDistance` is not used (deprecated).
3. Steps use a statistics query so Watch and phone are not counted twice.
4. A late-synced sample keeps its own times. Read-only. Delivery follows background delivery (about hourly at best). Missions are "as live as Health allows".
5. A read that fails gives zero and a retry on the next sync. It does not crash the board.

### R5. The Dock building and where it stands (T09)

1. The Dock is a normal catalog building: id `dock`, `featureId` `dock`, model `dock`, footprint **2 wide, 3 tall**, rotatable, unlock **Hall level 3**, one per city. It is a pier. The model is `SlimCity/SlimCity/Models/dock.usdz` and its layout is `art/layouts/dock.json`.
2. It lists `water` and `plains` in `allowedTerrain`. A placement is legal when **at least half of the footprint tiles are water** (`minTerrainShare`: water, 0.5; so 3 of 6) and every other tile is plains. No other building may stand on water.
3. Water stays terrain data. A dock does not change the map.
4. **Look.** The terrain layer draws water under the whole footprint of a dock, so a half-on-water pier looks right. This changes the picture only.
5. **The map must reach water by Hall level 3.** The grid is 10x10 at Hall level 1 and grows 2 per level, so level 3 is 14x14. Today's map has one water tile in that range. The east-edge water in `game-data.json` is widened so at least one pier spot exists at level 3. For example, rows 8 to 10 (from 0): columns 15 to 17 water in rows 8 and 10, columns 14 to 17 water in row 9. The water stays one body that touches the map edge (terrain R1a.2). A test proves a legal spot exists at level 3.
6. The Dock is not needed for any Hall level.
7. Cost (placeholder): 60 wood, 12 stone, 90 gold. Tuned in play tests.

### R6. Cities and the partner seam (T06)

1. Four cities are in data, each with a name, an icon, a one-line tag and a profile (how full each ring is on a normal day):

   | City | Food | Wood | Stone |
   |---|---|---|---|
   | Greenmere (farmers) | 100% | 40% | 50% |
   | Ironhaven (miners) | 50% | 60% | 100% |
   | Timberfall (loggers) | 60% | 100% | 50% |
   | Goldcrest (traders) | 40% | 50% | 40% |

   Gold is in the data too (60, 40, 50, 100) but is not tradable (R7.2).
2. A city's day total of resource `r` is `ring base x profile x cityMultiplier x wobble`. `cityMultiplier` is 1.0 for all and stands for its buildings. `wobble` is a seeded roll per city, per resource, per date: 0.8 to 1.2. It is the same on any phone and is not saved. This formula is only for the fake cities.
3. Inside a day, a city's earnings spread evenly from **06:00 to 22:00** local time. Nothing is earned outside those hours.
4. A **`PartnerSource`** interface answers: for a city, a resource and a time window, what did the city earn, and is the answer **final** or **pending**. The fake source computes it from R6.2 and R6.3 and is always final. A real server would replace it later. Nothing outside the seam knows which source is used.
5. The Dock lists all four cities as soon as it is built. The list is plain. There are no filters.

### R7. Contracts (T07)

1. A contract has: a city, what you **need** (the resource you receive), what you **offer** (the resource you send), and a term.
2. Resources are food, wood and stone, in any pair. The same resource both ways is allowed. Gold is not tradable.
3. Terms and shares are in data: 24 hours at 25%, 48 hours at 30%, 72 hours at 35%.
4. A contract starts the moment it is signed (R8.5), not at midnight. Only one contract runs at a time.
5. **You receive** the share of what the city earned of your needed resource inside the window (R6.4). Your own earnings are never touched. No multipliers apply to it.
6. **The city receives** the share of what you earned of your offered resource inside the window. This is display only. Nothing is saved for the city and your stock is not touched.
7. Your earnings in the window are the `EarnEvent`s of that resource whose time is between the start and the end. The app adds them up at each sync, while the contract runs, into the `dock` record.
8. A term **settles at the first sync after it ends**, so late Watch samples with an earlier time still count.
9. **Payout.** One lump of the resource, into the stockpile, when the term settles. If the app was closed, it lands when the app opens. A notification says the contract ended (R11).
10. **Pending.** If `PartnerSource` answers pending for the window, the payout is held. The Dock shows "Waiting for <city>". The next sync tries again. The fake source is never pending.
11. **Cancel.** Cancelling a running contract early pays nothing. The screen asks again and says so first.
12. **After a term** the contract is over. You may sign a new one at once. There is no auto-renew.
13. A log of finished contracts is kept for 7 days in the `dock` record: city, term, what you sent, what you received.
14. The daily summary (overnight report) shows, for each contract that settled in the gap: "You sent 25 wood to Ironhaven / You received 7 stone from Ironhaven". The Dock screen shows the same lines in its log.
15. The contract runs on the phone clock (MVP T04), behind the `Clock` interface. Moving the phone clock forward can cut a term short. Server time fixes it later. Known gap.
16. Deleting the Dock ends the contract and erases its data. A payout not yet made is lost.

### R8. Negotiation (T08, T10)

1. A contract is agreed by an exchange of offers. An offer has the same three fields as a contract: I need, I offer, For (the term).
2. You may hold up to **three negotiations** at once (`negotiationSlots`), counting offers you sent and offers you received. At three, you cannot send an offer and no city sends you one.
3. You send an offer to a city. A fake city **always accepts**, after `replyDelaySeconds` (5 in data), and then the contract is signed. A fake city never declines and never counters. It gives no reason. It has no score and no mood.
4. A city sends you offers. When you have **no running contract** and a free slot, a city may send an offer. At most `offersPerDay` (1 to 2) arrive per day. Which city, when, and what is in the offer come from a seeded roll for the date, so they are the same on any phone and are not saved. An offer holds: what the city gives (its strongest resource), what it asks (a resource it is weak in) and a term. Arrival is worked out at sync time. A notification says an offer arrived (R11).
5. You may **accept**, **decline**, or **counter** an offer from a city. A counter is accepted at once by a fake city, after the reply delay. Signing a contract starts it (R7.4).
6. An offer waiting on you expires after `offerExpiryHours` (24). The negotiation then closes and its slot is free.
7. **The first accepted contract voids every other open negotiation.**
8. You may cancel an open negotiation at any time.
9. A **`NegotiationSource`** interface takes an offer and returns a reply, now or later, and can deliver offers made by others. The fake one follows R8.3 to R8.6. A real server would carry real players. Nothing outside the seam knows which is used.
10. Negotiations are saved in the `dock` record: the thread, whose turn it is, and the times.

### R9. Dock screens (T08)

1. **No contract.** The screen is the list of cities (name, tag, strengths), the count of open negotiations out of three, incoming offers (accept, decline, counter, with a 24 hour timer), and the log below.
2. **Offer form.** Strictly three rows: "I need [resource]", "I offer [resource]", "For [24, 48 or 72 hours]". No amount and no percent appears anywhere in the form. A line says: "The longer the contract, the greater the share of goods you receive." A Send button.
3. **Waiting.** Shows the thread and "Waiting for <city>". Cancel offer.
4. **Counter.** Shows the thread. Buttons: accept and sign, counter back (opens the form), decline, cancel.
5. **Contract.** A route picture (you, the resources, the city), the term, time left, a progress bar, "So far you sent ..." and "So far you will receive ...", and a Cancel button that asks again. A "Waiting for <city>" label while pending. The log below.
6. The screen is behind the same router as the other sheets (MVP T13).

### R10. Catalog and data (T09)

1. Mission board: `board`, unchanged (Hall level 3, 2x2, 30 wood, plains).
2. Marketplace: `market`, unchanged (Hall level 4, 3x3, 60 wood and 90 gold, plains).
3. Dock: R5.
4. Hall level requirements are unchanged: level 3 needs the mill and the quarry, level 4 needs the board, level 5 needs the market and the bank.
5. There are **no upgrades** for the Marketplace or the Dock in V1. `exchangeRate` and the shares stay as data so a later map can change them (map, out of scope).
6. Data blocks added to `game-data.json`: `missions` (kinds with target, reward resource and `rewardBase`, `tierMultipliers`, `strengthWorkoutTypes`, `reflectionLookbackDays`), `marketplace` (`exchangeRate`), `dock` (`cities`, `terms`, `negotiationSlots`, `replyDelaySeconds`, `offersPerDay`, `offerExpiryHours`, `activeHours`, `wobble`). `schemaVersion` goes from 3 to 4.

### R11. Notifications

1. New kinds: `dockOffer` (a city sent an offer) and `contractEnded` (a contract settled or is pending). They follow the existing limiter: none while the app is open, and at most `perDay` of each kind per day.

### R12. Validation

1. `GameData.validate()` rejects: a mission kind whose target list is not three increasing numbers; a reward resource that does not exist; a `rewardBase` at or below 0; a city profile missing a tradable resource or with a value below 0; terms that are not three, or not increasing in hours and share; `negotiationSlots` below 1; `exchangeRate` at or below 0; a map with no legal dock spot at Hall level 3 (R5.5).

## Out of scope

See `docs/wayfinder/town-buildings/MAP.md`, "Out of scope". In short: real servers, accounts and players; upgrades for the Marketplace and the Dock; selling for gold and gold trading; a Marketplace buy cap; a "Collect all" button; mission streaks, rare missions and rerolls; city filters; city decline and counter behavior; tuning of prices, rewards and offer frequency.
