# Map: Slim City MVP

Label: `wayfinder:map`. Tracker: local markdown. Tickets are files in `tickets/`.

## Destination

A Kiro spec (`requirements.md`, `design.md`, `tasks.md`) for the MVP: the core live-earning gameplay loop plus empty stubs for the advanced features. Reached when no open ticket remains and the fog is cleared or ruled out.

## Notes

- Raw brainstorm, verbatim: [NOTES.md](NOTES.md). Never edit it. Quote it from tickets.
- The user wants strong hands-on control of final look and feel. Specs describe slots and behavior, not styling. Styling is decided by prototype (ticket 14).
- Rule for every ticket: buildings, costs, upgrades, caps, rates, resource-to-ring links, and delays are **data, not code**. Easy to tweak during development.
- Stable, leave alone: HealthKit integration, camera controls (pan/zoom). Everything else is a draft and may change when a closed ticket says so, including the frozen APIs in `.kiro/steering/slim-city-constraints.md`.
- Skills for HITL tickets: `grilling`, `domain-modeling`. Research tickets: `research`. Prototype tickets: `prototype`.
- Ticket format: front matter with `type`, `status` (open/closed), `blocked-by`, `claimed`. Frontier = open, unclaimed, every `blocked-by` closed.
- Find the frontier: `grep -L 'status: closed' docs/wayfinder/tickets/*.md`
- Spec feed: Destination + Decisions so far -> `requirements.md`. Closed tickets -> `design.md`. `tasks.md` is written last.

## Decisions so far

- [Scope and ground rules](tickets/00-scope-and-ground-rules.md): MVP is the live-earning loop, four resources, per-building footprints, edit mode with full refund on delete, all buildings placeable with later ones as stubs.

- [HealthKit capabilities](tickets/01-healthkit-capabilities.md): goals, sample timestamps, steps and user-entered flags are readable. No awards API. Delivery is not truly live (hourly at best), and background delivery is not set up in the app yet.

- [Building data model](tickets/02-building-data-model.md): one catalog of data. Each placed building owns its upgrades and people. Effects either add or multiply, and add x multiply gives the total. Costs grow by 1.2x per copy, tunable.
- [Live earning model](tickets/03-live-earning-model.md): earned = (base + adds) x min(progress, 1.5) x multipliers. Each sync pays only new progress. The day's goal is fixed at the start of the day. Midnight local reset. A returning player catches up on up to 7 missed days. A brand-new player gets today only (ticket 16).
- [Boost timing and anti-gaming](tickets/04-boost-timing.md): exercise is paid at the building state when it started. A timed log of changes (7 days) answers that. No delay. Phone clock for now, behind an interface so server time can replace it. Typed-in entries pass for now, with a switch.
- [People, workers and food](tickets/05-people-workers-food.md): houses add people, people are placed up to each building's capacity, everyone eats at regular intervals (ticket 15), a shortage warns and gives one day of grace. Deleting a house frees the most recently placed people.
- [Grid, footprints and edit mode](tickets/06-grid-and-edit-mode.md): buildings rotate in quarter turns. Place by tap, preview, rotate, confirm. Edit mode for move, rotate, delete. One Village Hall, not deletable. Grid grows by a ring on every side, positions stored from the center. Neighbor bonuses are a reserved, unused slot.
- [Gold, steps and the Bank](tickets/07-gold-and-bank.md): gold earns by the same formula. Source is steps, goal 10,000 fixed in data, base 100 per full ring (100 steps per gold, set by ticket 11). The Bank works like the other producers. No storage cap. Each resource has its own base, source and goal in data.
- [Village Hall levels and unlocks](tickets/08-village-hall.md): the Hall is a normal building with 5 levels. Starter unlock list is data. Grid 8x8 plus a ring per level. A Hall upgrade needs one of each current-level building, no resource cost, and fills one effort bar per source. New game: only the Hall can be placed, as a paid scaffold from the starting wallet (ticket 10). Tracking starts when it is placed, and today's progress pays retroactively (ticket 16).
- [Stub contract](tickets/09-stub-contract.md): a stub is a normal building with no effects. Tapping opens a shared "coming soon" screen, or the real feature if one is registered under its `featureId`. Deleting a building erases its feature data. Switched-off hooks stay as named settings in data.
- [Construction effort (scaffolding)](tickets/12-construction-effort.md): every build and upgrade is paid up front, then needs effort: one bar per cost resource, filled by the matching ring at base rates, times construction workers. Cancel refunds resources and loses effort. A finished build shows an "!" and opens when tapped. The Hall gives 1 construction worker and a Carpenter's Workshop adds more. The fill rule is swappable.
- [Migration from current code](tickets/10-migration-from-current-code.md): all once-per-day logic goes, one wallet, four resources, new building model with corner anchors, a change log, live sync built from `HealthKitResourceSync`. Old saves are wiped. The Hall is a paid scaffold, not free. Watch stays unused.
- [Kenney asset inventory](tickets/19-kenney-inventory.md): four CC0 3D packs, no USDZ in them. House exists, Marketplace fits best, others need pieces made or composed. Build stages are possible with towers, a Mini Forest hut and partial builds. Repo has an OBJ-to-USDZ route.
- [Screen inventory and navigation](tickets/13-screen-inventory.md): the city is home, everything else is a sheet or drawer, behind a router so full-screen views can come later. Header has resources and people. Footer has Build and Edit. Buildings show several badges and always-on progress rings. A build carousel, one building sheet with an Edit button, a dialog box and a bottom drawer. Look and feel is left to ticket 14.
- [HUD and live feedback](tickets/15-hud-and-feedback.md): resource popovers under the header, center modal for collected resources, food eaten and time since last collected (with a minimal +N option). The day ledger was dropped in ticket 14, runner icon for sync age, separate badges on buildings, food red at 0, no banner, in-app alerts or notifications if away. Food is eaten at intervals.
- [Build list, card and construction UI](tickets/14-build-and-card-ui.md): round 2 click prototype is the layout reference. Edit locks to one building with Rotate and Done. Scaffold panel shows rings and real-life work left, never effort. Upgrade is a menu in the building panel. Delete is a small icon in edit.
- [First run and permissions](tickets/16-first-run-and-permissions.md): one read-only intro screen, then the Health ask. No Health access means the game is blocked. Tracking starts at the Hall, but today pays retroactively. The whole first run is data, so it is easy to change. Notifications asked once after the first scaffold.
- [Guidance and empty states](tickets/17-guidance-and-empty-states.md): five one-time hints in the dialog box, each ended by "Got it", plus "Don't show tips". A small Settings sheet holds the tips switch. Four one-line empty states. Characters, story and a help screen are cut. Prototype: prototypes/17-hints.html.
- [Economy numbers](tickets/11-economy-numbers.md): throwaway Python sim with one JSON data file (`prototypes/11-economy/`). Starting numbers accepted as a first pass. Hall is the gate, food stops light players, gold piles up. Tuning continues in play tests.
- [Art plan: build stages and Kenney pieces](tickets/18-art-plan.md): one model per building made of named parts, with a data list of parts per stage. A shared scaffold look is the default. Village Hall and House get real art first. Detail is a data number per building, starting at 2 pieces per tile side. Device frame rate is untested.

## Open tickets (index only; detail lives in each file)

| Ticket | Type | Blocked by |
|---|---|---|

## Not yet specified

- Food shortage punishment: what happens after the grace day. A switched-off hook exists. Hangs on play tests.
- The chase: what happens when everything is built. Perfect weeks, perfect year, special buildings. Hangs on play tests.
- Medals: HealthKit cannot read watch badges (confirmed), so they must be built in. Rewards are out of scope for now.
- Switch-on points for hooks: food penalty (turns on after play tests, ticket 11), neighbor bonuses (when a neighbor ticket is charted), typed-in entry filter (when anti-cheat is built).
- Other people's towns view: a full-screen mode reached from the city. Needs networking. Out of the MVP but the router must allow it.
- Neighbor bonuses: a building that boosts nearby ones, or bonuses for touching groups. Reserved slot only, not MVP.
- Gold exchange: buying other resources with gold at a steep price, possibly a building with upgrades. Hangs on play tests.
- Carpenter's Workshop unlock level and numbers. Placeholders in the sim data (level 2); tune in play tests.
- Food interval length. Ticket 15 says food is eaten at intervals set in data, but the sim eats once a day. Pick the interval in play tests.
- Hall upgrade cost. The sim gives it effort only, no resources (ticket 08 update). Ticket 12 does not say this outright. Confirm in the spec.
- Mission board content. The stub is in place (ticket 09); the feature needs its own tickets.

## Out of scope

- Real networking: visiting villages, alliances, shared goals, requesting wood. Marketplace is a stub only.
- Bot trading partner.
- Quest and bounty content, randomized tasks.
- Medal rewards and reskins.
- Records content (statistics, milestones).
- The "pledge and lock your day" gameplay loop. Replaced by live earning.
- Passive/idle tick production. Earning is driven by HealthKit, not time.
