# Map: Town buildings (marketplace, mission board, dock)

Label: `wayfinder:map`. Tracker: local markdown. Tickets are files in `tickets/`.

## Destination

A Kiro spec (`requirements.md`, `design.md`, `tasks.md`) that turns two "coming soon" stubs (Marketplace, Mission board) into real features and adds a new Dock building with offline, simulated trade partners. Reached when no open ticket remains and the fog is cleared or ruled out. Reached on 2026-12-30. The spec is in `.kiro/specs/town-buildings/`.

## Notes

- Raw brainstorm, verbatim: [NOTES.md](NOTES.md). Never edit it. Quote it from tickets.
- Builds on the closed MVP map: [../MAP.md](../MAP.md). Its tickets 03 (earning formula), 04 (timed log), 09 (stub contract, `featureId`, feature data) and 13 (screens) are the ground truth.
- Rule for every ticket: prices, targets, rewards, shares, partner lists and unlock levels are **data, not code**, in `game-data.json`.
- Slots and behavior only. The owner decides look and feel by hand.
- The stockpile change (earned resources go to the stockpile) is given. Marketplace buys and mission rewards pay into the stockpile.
- Both stubs already exist in `game-data.json` with `featureId` `missionBoard` and `marketplace`. The Dock is a new catalog entry.
- The marketplace is a test: the owner wants to see how easy it is to exploit gold. Keep prices easy to change, and log what is bought.
- Skills for HITL tickets: `grilling`, `domain-modeling`. Research tickets: `research`. Prototype tickets: `prototype`.
- Ticket format: front matter with `type`, `status` (open/closed), `blocked-by`, `claimed`. Frontier = open, unclaimed, every `blocked-by` closed.
- Find the frontier: `grep -L 'status: closed' docs/wayfinder/town-buildings/tickets/*.md`

## Decisions so far

- Settled while charting (grilling round 1, see [NOTES.md](NOTES.md)): one map for all three. Marketplace is gold to other resources, fixed price, one way. Missions are three daily slots with a seeded random kind, counted from midnight, collected by tap. Dock partners are fake, fixed, four to start, one trade each at a 25% share.
- [HealthKit sources for missions](tickets/03-healthkit-mission-sources.md): steps, running workouts, strength workouts and mindful sessions are all readable. Breathe is not separable from other mindfulness apps. Delivery is hourly at best.
- [Mission model and daily roll](tickets/02-mission-model.md): same day as the rings. Three slots with three different kinds, seeded by date. Progress is read live, only the roll and collected flags are saved. Done sticks, uncollected is lost at midnight, one board, collected flags survive a delete.
- [Mission targets and rewards](tickets/04-mission-targets-rewards.md): the owner's four kinds and targets. Reward is a quarter of a ring base at 1x, 2.5x, 6x, multiplied by the resource's producer multipliers at the collect tap. Daily totals count. No mindful permission means Reflection leaves the roll.
- [Marketplace swap rules](tickets/01-marketplace-rules.md): gold buys other resources at a flat 5:1 in ring terms, better with upgrades. No cap in V1. Lands in the stockpile at once, no multipliers, every buy logged for the exploit test.
- [Mission board screen](tickets/05-mission-board-ui.md): variant A, three stacked cards (easy, medium, hard) with progress bar, reward and a Collect button. States: in progress, done, collected. No Collect all in V1.
- [Dock partners](tickets/06-dock-partners.md): four fake cities with skill profiles, a seeded daily wobble, a day total, behind a `PartnerSource` interface. What you get arrives as a shipment at midnight. All four open, one trade at a time.
- [Dock trade rule](tickets/07-dock-trade-rule.md): a contract of 24, 48 or 72 hours at 25, 30 or 35%, starting when signed. Your own earnings are never touched. You get the share of what the city earned inside the window, paid as a lump when the term ends. Pending holds the payout. Cancel early pays nothing. Fake cities use a 06:00 to 22:00 curve.
- [Dock screen](tickets/08-dock-ui.md): city list when there is no contract. An offer is three rows (I need, I offer, For), with no amounts. The city accepts, declines or counters until both agree or someone cancels. Then a contract screen with a route, progress and a log.
- [Dock negotiation rules](tickets/10-dock-negotiation.md): fake cities always accept after a few seconds, even a counter. With no contract, a city sends 1 to 2 offers a day. Three negotiation slots, the first accepted contract voids the rest, offers waiting on you expire in 24 hours. A `NegotiationSource` seam for real players later.
- [Catalog entries and unlocks](tickets/09-catalog-and-unlocks.md): board and market unchanged. The Dock is the existing 2x3 pier asset, unlocked at Hall level 3, placed with at least half its tiles on water and drawn with water under it. The east-edge water needs widening so level 3 can reach a spot. The Mindful permission is asked at first run, and Reflection leaves the roll when there is no Mindful Minutes data in 30 days. No upgrades in V1.

## Open tickets (index only; detail lives in each file)

| Ticket | Type | Blocked by |
|---|---|---|

## Not yet specified

(Empty. The remaining fog was ruled out of scope by the owner on 2026-12-30.)

## Out of scope

- Upgrades for the Marketplace (a better rate) and the Dock (better shares, longer terms, auto-renew, more contracts). The owner will sort them out in a future map. Hooks stay in data.
- Real servers, accounts, and real players.
- Trading with gold or stock on the Dock. Only new earnings are shared.
- Selling resources back for gold on the Marketplace.

Ruled out of scope with the fog (owner decision, 2026-12-30). None of these is on the route to the spec:

- City decline and counter behavior, and negotiation depth. Only matters for real players, which are out of scope.
- Tuning of how often cities send offers, and what they ask for.
- The real-server flow for the pending state of a contract. The interface is ready for it. The server is out of scope.
- Dock partner filters: favorites, friends, random, close. Only a plain list for now.
- A "Collect all" button on the Mission board. Nice to have, not V1.
- A cap on Marketplace buying, perhaps 100% of your daily max per resource, to stop gold abuse. Not V1. Hangs on the exploit test.
- Tuning of marketplace prices and mission rewards. Hangs on play tests and on the exploit test.
- Dock upgrades or levels (more partners, bigger shares). Not charted until the base trade works.
- Mission streaks, rare missions, a mission reroll. Hangs on play tests.
- How a real server would replace the fake partners. The partner source must sit behind an interface, but the server itself is out of scope.
- Art for the Dock. The pier model already exists (`dock.usdz`).
