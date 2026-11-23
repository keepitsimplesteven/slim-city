# Requirements: Slim City MVP

## Introduction

Slim City is an idle fitness city builder for iPhone. Your Apple Health activity pays for the city. Move, Exercise and Stand rings and steps become food, wood, stone and gold. You spend them on buildings, and people work in the buildings.

The MVP is the core loop: earn live from Health, place buildings, build them through scaffolds, feed people, and grow the Village Hall. Features past the core loop (Mission board, Marketplace, Records) exist as buildings with no effects, called stubs.

Source of these requirements: the wayfinder map at `docs/wayfinder/MAP.md` and its closed tickets. Where a later ticket changed an earlier one, the later text wins. Ticket numbers appear as `(T05)` for traceability.

Rules that apply to every requirement:

- Buildings, costs, upgrades, caps, rates, ring links, delays, hints and the first-run script are **data, not code**. Changing them must not need a code change.
- This spec describes slots and behavior. It makes no look-and-feel choices. Look and feel is decided by hand, in the app, by the owner.
- A hook that is built but switched off is marked **[HOOK: OFF]**. It is a named setting in the data file, set to off.
- Camera pan and zoom, and the HealthKit integration, stay as they are, except where a requirement extends them.

## Glossary

| Term | Meaning |
|---|---|
| Resource | One of four currencies: food, wood, stone, gold. |
| Source | The Health measure that feeds a resource: Move ring, Exercise ring, Stand ring, steps. Set in data. |
| Goal | The daily target for a source. Rings use the Health goal. Steps use a fixed data goal (10,000). |
| Progress | Source value today divided by the goal. A closed ring is 1.0. |
| Cap | The highest progress that pays. 1.5 by default, in data. |
| Base | Resources paid for progress 1.0, before buildings. Food 100, wood 30, stone 12, gold 100. |
| Add / Multiply | The two effect kinds. Total = sum of adds x product of multipliers. |
| Effect | One add or multiply, on a resource, people, capacity or food drain. |
| Catalog | The data list of building types. |
| Placed building | One copy of a catalog building on the grid. |
| Footprint | Width x height in cells. A quarter turn swaps them. |
| Anchor | The corner cell of a placed building: lowest column and row it covers. |
| Scaffold | A placed build or upgrade that is paid for but not finished. |
| Ring bar | One progress ring per cost resource on a scaffold. |
| Gathered | Amount of one cost resource already worked into a scaffold. Shown as "x of y". |
| Ready | All ring bars full. The building shows "!" and waits to be opened. |
| Open | The building was tapped open. Its effects run. |
| Construction worker | A person assigned to a scaffold. Counts against the construction worker cap. |
| Production worker | A person stationed in an open building. |
| Village Hall (Hall) | The core building. Five levels. Sets unlocks, grid size and the first construction worker. |
| Carpenter's Workshop (Workshop) | A building that raises the construction worker cap. Name not final. |
| State log | Timed, append-only list of city changes. Used to price exercise. |
| Sync | One read from Health that may pay new progress. |
| Clock | The time-source interface. Phone clock for now. |
| Stub | A normal building with no effects, with a shared "coming soon" sheet. |
| Hook | A named data switch for a feature that is built but not on. |
| Badge | A small data-driven marker on a building. |
| Router | The one small object that opens sheets, drawers and full-screen views. |
| Hint | A one-time tip shown in the dialog box. |

## Requirements

### Requirement 1: Live earning from Health

**User story:** As a player, I want my resources to grow as my Health data syncs, so that exercise pays right away without a collect step.

#### Acceptance Criteria

1. WHEN a sync finds new progress for a source on a day THEN the system SHALL credit `(base + sum of building adds) x paid progress x product of building multipliers`, where paid progress is the new capped progress since the last payment for that source and day. (T03)
2. WHEN progress rises above the cap THEN the system SHALL pay progress only up to the cap. Building multipliers SHALL apply after the cap, so a payout may pass the cap amount. (T03)
3. WHEN a sync repeats with no new progress THEN the system SHALL credit nothing.
4. WHEN a source value falls below the highest paid progress THEN the system SHALL NOT take anything back. Paid progress never goes down. (T03)
5. IF no exercise happened THEN the system SHALL credit nothing, even when buildings add to the base. (T03)
6. The system SHALL keep exact fractions inside. The screen SHALL show whole numbers cut off, never rounded. A cost check SHALL use the exact amount. (T03)
7. The system SHALL keep one wallet with four resources. There SHALL be no claim step and no once-per-day logic. (T10)
8. **[HOOK: OFF]** WHERE the ring overflow setting is on THEN the system SHALL pay half rate for progress from the cap up to 2.0. The default SHALL be off. (T11)

### Requirement 2: Data-driven sources, goals and bases

**User story:** As the owner, I want each resource's source, goal and base in data, so that I can retune or swap trackers without code changes.

#### Acceptance Criteria

1. The system SHALL define for each resource a source, a goal rule and a base in the data file. (T07)
2. The system SHALL read the Move, Exercise and Stand goals from Health. (T01, T03)
3. The system SHALL use the steps goal from data (10,000 by default) and the Health daily step sum as the source value. (T07)
4. WHEN a day starts THEN the system SHALL fix that day's goals. A goal change during the day SHALL count from the next day. (T03)
5. IF the app was closed at midnight THEN the system SHALL use the first goal it sees that day. For a missed day it SHALL use the goal Health stored for that day. (T03)
6. The system SHALL NOT add a storage cap on any resource. The daily cap is the only limit. (T07)
7. Gold SHALL always be on. It SHALL be a normal cost on buildings and upgrades. (T07)

### Requirement 3: Pricing exercise by the state when it started

**User story:** As a player, I want a fair rule, so that nobody can build or move workers after a workout and get its boost.

#### Acceptance Criteria

1. WHEN new progress is paid THEN the system SHALL price each part of it at the city state as of the start time of the Health sample that produced it. (T04)
2. WHEN a workout spans a change THEN the system SHALL use the state from before the change. (T04)
3. The system SHALL use the Health ring total as the source of truth for amounts. It SHALL use samples only to split the new progress by time, in proportion to sample size. (T04)
4. IF no samples have arrived for new progress THEN the system SHALL price it at the state as of the last sync. (T04)
5. The system SHALL keep an append-only state log with a time on each entry. Entry kinds: placed, upgrade started, opened, moved, rotated, deleted, cancelled, people placed or moved, worker assigned or moved. (T04, T06, T12)
6. The system SHALL keep log entries for 7 days. The number SHALL be data. (T04, T10)
7. The system SHALL NOT delay changes. There SHALL be no delay setting. (T04)
8. The system SHALL get time from a Clock interface and keep the log behind a store interface, so server time and another database can replace them later. (T04)
9. **[HOOK: OFF]** WHERE the typed-in filter is on THEN the system SHALL leave out samples flagged `HKMetadataKeyWasUserEntered`. The default SHALL be off. (T04)

### Requirement 4: Days and catch-up

**User story:** As a player, I want missed days to pay when I come back, so that a few days away do not lose my exercise.

#### Acceptance Criteria

1. The system SHALL end a day at local midnight on the phone clock. Progress and cap reset then. (T03)
2. WHEN the app opens THEN the system SHALL look back up to 7 days and pay unpaid progress, with the cap applied per day. The 7 SHALL be data. (T03)
3. WHEN a player has a new or wiped save THEN the system SHALL pay only the retroactive window set by the first-run script (default: today only). (T16)

### Requirement 5: Data-driven building catalog

**User story:** As the owner, I want buildings defined only in data, so that I can add and tune them without touching code.

#### Acceptance Criteria

1. The system SHALL load the catalog from the data file. Each definition SHALL hold: id, display name, model name, footprint, base cost for all four resources, cost growth (with a shared default), unlock Hall level, starting effects, worker capacity, upgrades, optional `featureId`, art stage parts, and pieces per tile side. (T02, T09, T12, T18)
2. WHEN a copy is built THEN the cost SHALL be `base cost x growth^(copies owned)`. Growth SHALL default to 1.2 and a building MAY override it. The price SHALL follow only the copy count. (T02)
3. The system SHALL model an upgrade as a node with id, cost, effects, optional `needs`, optional `blocks`, and optional required buildings. Levels SHALL be a chain of nodes. (T02, T08)
4. An upgrade MAY raise worker capacity. (T02)
5. The system SHALL NOT keep a `score` on buildings. (T02)
6. The data file SHALL be checked on load. A bad reference (unknown building, resource or upgrade id) SHALL fail the load with a clear error, and tests SHALL catch it.

### Requirement 6: Effects

**User story:** As the owner, I want effects to add and multiply in one simple rule, so that I can predict totals.

#### Acceptance Criteria

1. The system SHALL compute each resource total as `(sum of all adds from all open buildings) x (product of all multipliers from all open buildings)`. (T02)
2. An effect SHALL name a kind (add or multiply), a target (a resource, people, capacity or food drain), and a scope (this building, or all buildings of the type). (T02)
3. WHERE an effect has `perPerson` THEN the system SHALL repeat it once per person stationed in that building, up to its capacity. (T02, T05)
4. A scaffold SHALL have no effects until it is opened. (T12)
5. **[HOOK: OFF]** The scope list SHALL hold a reserved `neighbors` value. Nothing SHALL evaluate it. (T06)

### Requirement 7: People

**User story:** As a player, I want houses to give people who work in my buildings, so that population is something I grow.

#### Acceptance Criteria

1. WHEN a house is opened THEN the system SHALL add the people given by its effect. A house upgrade MAY add more. (T05)
2. Before the Hall exists the player SHALL have 1 person. The Hall's level effects add people after that. The numbers SHALL be data. (T05, T10)
3. The system SHALL place each person in one building or leave them free. (T05)
4. The building sheet SHALL offer a plus and a minus for people. There SHALL be no drag and drop. (T13)
5. The system SHALL limit people in a building to its worker capacity. There SHALL be no diminishing curve. (T05)
6. Flat adds SHALL need no people. Only per-person multipliers SHALL need people. (T05)
7. WHEN people are placed or moved THEN the system SHALL write a state log entry. Moving SHALL be free. (T05)
8. WHEN a house is deleted and fewer people remain than are placed THEN the system SHALL free the most recently placed people first and log it. (T05)

### Requirement 8: Food

**User story:** As a player, I want my people to eat, so that food matters and keeping my Move ring up has a reason.

#### Acceptance Criteria

1. The system SHALL take food at a regular interval through the day. The interval SHALL be data and SHALL start at 60 minutes. The daily total SHALL be `people x food rate`, less any slower-drain effects. (T05, T15)
2. The system SHALL use a separate food rate for free people. It SHALL default to the same value. (T05)
3. The system SHALL NOT let food go below 0. (T05)
4. IF food cannot cover an interval THEN the system SHALL warn the player and start one grace day. (T05)
5. WHEN the app opens after a gap THEN the system SHALL replay each missed interval in order, within the 7-day window. (T15)
6. **[HOOK: OFF]** WHERE the food penalty is on THEN the system SHALL apply the penalty after the grace day. The penalty is not decided. The default SHALL be off, and no penalty SHALL run. (T05)

### Requirement 9: Grid, footprints and placement

**User story:** As a player, I want buildings of different sizes that I can place, turn and confirm, so that my city looks the way I want.

#### Acceptance Criteria

1. The grid SHALL start at 8x8 and grow by one ring on every side at each Hall level. Both numbers SHALL be data. (T06, T08)
2. The system SHALL store cell positions from the grid center, with negative numbers allowed, so growth never moves a building. (T06, T10)
3. The system SHALL store each placed building with its anchor (corner cell) and its rotation in quarter turns. (T06, T10)
4. WHEN a quarter turn happens THEN the system SHALL swap width and height. (T06)
5. WHEN the player picks a building THEN the system SHALL show a preview of the whole footprint. The preview SHALL show valid or blocked. The player SHALL tap a cell to move it, rotate, then confirm or cancel. The preview SHALL NOT be dragged, so one-finger pan stays free. (T06, T14)
6. IF any footprint cell is off the grid or taken THEN the system SHALL refuse the placement. (T06)
7. The system SHALL allow only one Village Hall. (T06)
8. The system SHALL NOT limit the count of other buildings. The rising price is the limit. (T06)
9. IF the building is locked by Hall level THEN the system SHALL refuse the placement. (T08)

### Requirement 10: Edit mode

**User story:** As a player, I want to move, turn and delete buildings safely, so that I can reorganize my city.

#### Acceptance Criteria

1. The system SHALL offer two entry points to edit mode: the footer Edit and the Edit button in the building sheet. (T14)
2. WHILE one building is being edited THEN the system SHALL lock all other buildings from selection. (T14)
3. WHILE editing THEN the system SHALL show only the footprint highlight, Rotate, Done and a small Delete. There SHALL be no Move button. A tap on a cell SHALL move the footprint. (T14)
4. In the 3D city, rotate arrows and the confirm control SHALL sit on the building. Delete SHALL sit on the building and need an extra confirm. (T14)
5. WHEN a building is turned THEN the system SHALL keep its corner cell unless it does not fit. (T10)
6. WHEN a building is moved or turned THEN the system SHALL write a state log entry. Moving SHALL be free. (T06)
7. WHEN a building is deleted THEN the system SHALL refund the cost paid for that copy and for each upgrade on it, at once and in full. (T02, T06)
8. WHEN a building is deleted THEN the system SHALL erase its feature data. A rebuild SHALL start fresh and un-upgraded. (T09)
9. The Village Hall SHALL be movable and turnable but not deletable. (T06)
10. The system SHALL allow editing of a scaffold: move, turn and cancel. (T12)

### Requirement 11: Village Hall levels

**User story:** As a player, I want the Hall to unlock new buildings and land, so that there is a clear path of growth.

#### Acceptance Criteria

1. The Hall SHALL be a normal catalog building, 3x3, with 5 levels as a chain of upgrade nodes. (T08)
2. Each level SHALL list the buildings it unlocks, in data. Starter list: L1 House, Farm. L2 Lumber mill, Quarry, Carpenter's Workshop (placeholder level). L3 Mission board. L4 Marketplace, Bank. L5 Records. (T08, T11)
3. WHEN the player presses upgrade THEN the system SHALL check once that they own one of each building unlocked at the current level. Deleting one later SHALL NOT stop a running upgrade. (T08)
4. A Hall upgrade SHALL be a build like any other. It SHALL cost resources paid up front, and each cost resource SHALL have a ring bar. There SHALL be no separate effort number. (T08 correction, T12)
5. The system SHALL run only one Hall upgrade at a time. (T08)
6. The top level SHALL offer no upgrade. (T08)
7. The Hall SHALL give 1 construction worker to the cap. (T12)
8. Each Hall level SHALL give effects (people, grid size, unlocks) from data. (T08)

### Requirement 12: Construction scaffolds

**User story:** As a player, I want every build to need both resources and real exercise, so that the city grows from effort.

#### Acceptance Criteria

1. WHEN a build or upgrade is started THEN the system SHALL charge the full resource cost at once, and place a scaffold on the full footprint. (T12)
2. IF the wallet cannot pay the exact cost THEN the system SHALL refuse. (T03, T12)
3. The scaffold SHALL have one ring bar per cost resource. (T12, T14)
4. WHEN a sync pays progress for a source THEN the system SHALL fill the matching ring bar by `base x new progress x assemble rate x worker curve(workers)`, at base rates, before building bonuses, up to the cap. The assemble rate (2.0) and the worker curve SHALL be data. The fill SHALL use the worker count at the time the exercise started. (T04, T12, T14)
5. The bar SHALL be full when the gathered amount equals that resource's cost. (T12 clarification)
6. WHEN there are zero workers on a scaffold THEN the system SHALL fill nothing. (T12)
7. The system SHALL allow several scaffolds to run at once, each with at least one worker to fill. (T12)
8. The same exercise SHALL both pay resources and fill bars. (T12)
9. WHEN a scaffold is cancelled or deleted THEN the system SHALL return all resources and drop all gathered progress. The system SHALL warn before cancelling. (T12)
10. The system SHALL NOT show an effort number anywhere. The panel SHALL show, per cost resource, a ring, "x of y", and the real-life work left (exercise minutes, stand hours, move kcal or steps). The remaining work SHALL update when the worker count changes. (T14)
11. The fill rule SHALL be one replaceable piece chosen in data. Only the ring-fill rule SHALL ship. (T12)
12. **[HOOK: OFF]** The data MAY name two other fill rules (steps as effort for everything, and drawing the cost from the stockpile bit by bit). They SHALL NOT be built in the MVP. (T12)
13. IF a scaffold has 0 workers where one is needed THEN the system SHALL show the Needs workers badge. (T15)

### Requirement 13: Construction workers and the Carpenter's Workshop

**User story:** As a player, I want to build several things at once by adding a workshop, so that the Hall is not my only build at a time.

#### Acceptance Criteria

1. The construction worker cap SHALL be the sum of cap effects from open buildings. The Hall gives 1. The Workshop adds 1, and each Workshop upgrade adds more. All amounts SHALL be data. (T12)
2. Until the Hall is opened, the cap SHALL be 1 and the player SHALL have 1 person. (T10)
3. A construction worker SHALL be a person from the same pool as production workers. A cap of 3 with 2 people SHALL give 2 workers. (T05, T12)
4. WHEN workers are assigned or moved THEN the system SHALL write a state log entry. (T12)
5. The system SHALL limit workers per scaffold by one data number, `maxWorkersPerScaffold`, set to 3. The owner wanted no limit at first, so the number SHALL be easy to raise. (Decided 2026-11-22)

### Requirement 14: Opening a finished build

**User story:** As a player, I want to open a finished build with a tap, so that completion feels like an event.

#### Acceptance Criteria

1. WHEN all ring bars are full THEN the system SHALL free the workers and set the building Ready. A Ready building SHALL show the "!" badge and earn and boost nothing. (T12)
2. WHEN the player taps a Ready building and opens it THEN the system SHALL set it Open and start its effects, and write a state log entry. (T12)
3. WHEN an upgrade finishes THEN the same Ready and open flow SHALL apply, except that the building stays Open the whole time. The upgrade's new effects SHALL start when the player opens it. (T12, decided 2026-11-22)
4. WHEN the app is not open and a build becomes Ready THEN the system MAY send a local notification (Requirement 26). (T15)
5. WHILE an upgrade is being built THEN the building SHALL stay Open and fully functional: it keeps producing, keeps its people, and keeps its old effects. Cancelling the upgrade SHALL refund its resources and drop its progress, and SHALL NOT touch the building. (Decided 2026-11-22)

### Requirement 15: Stubs

**User story:** As the owner, I want future features present as buildings, so that real features can drop in later without reshaping the data.

#### Acceptance Criteria

1. The Mission board, Marketplace and Records SHALL be normal catalog buildings. They SHALL be placed, moved, turned and deleted like any building. (T09)
2. Their starter data SHALL give them no effects. (T09)
3. WHEN a stub is tapped outside edit mode THEN the system SHALL open one shared sheet with the building name, a short "coming soon" line, and the usual building card (upgrades, people). (T09)
4. WHERE a definition names a `featureId` and a feature is registered under it THEN tapping SHALL open the feature. Otherwise it SHALL open the shared stub sheet. The registry SHALL start empty. (T09)
5. Each feature SHALL keep its saved data under its `featureId`, apart from the city. A stub SHALL save nothing. (T09)

### Requirement 16: First run and Health permission

**User story:** As a new player, I want a short start that explains Health access, so that I trust the app and get to my first building.

#### Acceptance Criteria

1. WHEN the app is first installed THEN the system SHALL show one intro screen, once per install, with no skip. It SHALL say all Health data is read only and nothing is written. It SHALL have one button that starts the Health ask. (T16)
2. The system SHALL request read access only, for: activity summary, workouts, active energy, exercise minutes, stand hours and step count. (T16)
3. WHEN access is given THEN the system SHALL show an empty grid with a ghost Village Hall. Confirm SHALL place the Hall at level 1, already built, with its ribbon ready to cut: the "!" shows and the Hall earns and boosts nothing until the player taps it open. The Hall costs nothing. (T16, T10, decided 2026-11-22)
4. The starting wallet (wood 30, gold 100 in the starter data), starting people and construction cap SHALL be data. The starting wallet SHALL cover a first house. (T10, T11, decided 2026-11-22)
5. WHEN the Hall is placed THEN the system SHALL start tracking and pay today's progress so far, priced at the state at placement. How many past days pay SHALL be data (default: today only). (T16)
6. The whole first run SHALL be an ordered script in data: steps, text, starting wallet, people, workers, retroactive days, and which Hall start to use. The default SHALL be a retroactive today and the Hall already done (ready to cut). The alternative SHALL be a Hall paid as a normal scaffold, with 1 person and 1 construction worker. The data script SHALL pick between them. (T16, decided 2026-11-22)
7. WHEN a returning player has a wiped save THEN the system SHALL treat them as new. It SHALL skip the Health ask if the system already has an answer. (T16)
8. WHEN the first scaffold is placed THEN the system SHALL ask once, in the drawer, for notification permission. There SHALL be no second ask. (T16)
9. WHEN the new version first launches THEN the system SHALL wipe old saves. Nothing old SHALL be kept. (T10)

### Requirement 17: Blocked without Health

**User story:** As the owner, I want the game to refuse to run without Health data, so that the earning rules are never faked.

#### Acceptance Criteria

1. IF no data returns after the Health ask THEN the system SHALL treat access as blocked, because Health does not report "denied". (T16)
2. WHILE blocked THEN the system SHALL show a blocking screen that says Slim City needs Health access and where to check it (Settings > Health > Slim City). (T16)
3. WHEN the app returns to the foreground THEN the system SHALL check again. (T16)
4. WHERE the build is a debug build THEN the system MAY use a fake feed instead. (T16, T10)

### Requirement 18: Header and popovers

**User story:** As a player, I want to see my resources and people at a glance, so that I know what I can afford.

#### Acceptance Criteria

1. The header SHALL show food, wood, stone and gold as whole numbers, and people as `used/total`. (T13, T15)
2. WHEN a resource is tapped THEN the system SHALL open a popover right under it, not a drawer. It SHALL read "x collected today" and "y% remaining". At the cap it SHALL read "Daily max reached". It SHALL show no base-rate line. (T15, T14)
3. WHEN the day's cap is reached THEN the header number SHALL change color. The color SHALL be a data value. (T15)
4. WHEN food is at or below 0 THEN the header food number SHALL be red. (T15)
5. WHEN people is tapped THEN the system SHALL open a popover with food consumed per interval, free people with their food, and working people with their food. The empty state SHALL say "Build a house for more people". (T14, T17)
6. The header SHALL show a sync-age icon. Tap SHALL show "last synced xx ago". The icon SHALL fade when old. The fade age SHALL be data (about 1 hour). (T15)

### Requirement 19: Collected modal

**User story:** As a player, I want to see what I earned since I was last here, so that the background earning is visible.

#### Acceptance Criteria

1. WHEN the app opens after a gap, or a sync lands while open THEN the system SHALL show a center modal. (T15)
2. The modal SHALL show resources gained, food eaten, daily max reached (with distinct text), and time since last collected. It SHALL NOT show build bars or a day ledger. (T14)
3. WHERE the minimal-form option is on THEN the system SHALL instead count the header number up with a floating "+N", merging syncs that land close together. The default SHALL be the modal. The option SHALL be data. (T15)
4. WHEN a sync lands with nothing new THEN the system SHALL show nothing.

### Requirement 20: Building badges and rings

**User story:** As a player, I want to see on the city what needs me, so that I do not open every building.

#### Acceptance Criteria

1. A building SHALL show several badges at once, each separate. There SHALL be no "+N" overflow. (T15)
2. Each badge SHALL be a data row: id, icon, priority, reason text, and the sheet part it opens. (T13)
3. The MVP badge list SHALL be: `!` (ready), needs workers, needs food. A `?` badge for quests is later. (T15)
4. WHILE a building is under construction THEN the system SHALL show one progress ring per cost resource on it, always, with no tap needed. (T13, T14)
5. WHEN a badge is tapped THEN the system SHALL open the building sheet at the matching part. (T13)
6. A building SHALL show one worker head for each worker assigned. (T14)
7. In the 3D city the "!" SHALL hover above the building and the rings SHALL float on it. (T14)
8. A locked building SHALL have no badge, because it cannot be placed. (T15)

### Requirement 21: Build carousel

**User story:** As a player, I want to pick what to build from a list that shows what is locked, so that I know what to work toward.

#### Acceptance Criteria

1. WHEN Build is tapped THEN the system SHALL open a carousel of buildings at the bottom. (T13)
2. A locked entry SHALL stay visible with a lock and the Hall level it needs. (T13, T17)
3. Each entry SHALL show its current cost (including copy growth). It SHALL NOT show effort. (T14)
4. IF nothing can be built THEN the carousel SHALL show locked rows with their Hall levels. (T17)
5. An expanded all-buildings grid SHALL NOT be built in the MVP. (T13)

### Requirement 22: Building sheet

**User story:** As a player, I want one sheet per building that changes with the building's state, so that I always find the right controls.

#### Acceptance Criteria

1. The system SHALL use one sheet with a body per state: scaffold, ready, open, stub. An open building with an upgrade in progress SHALL use the open body plus the upgrade progress part. (T13, decided 2026-11-22)
2. The scaffold body (a new building only) SHALL show the rings, "x of y", real-life work left, workers plus and minus, and Cancel with its warning. (T12, T14)
3. The ready body SHALL show the open action. For a finished upgrade it SHALL show the open action above the normal building card. (T12)
4. The open body SHALL show effects, workers plus and minus, an Edit button, and an Upgrade button. Upgrade SHALL show a menu of choices in the sheet. (T14)
5. WHILE an upgrade is in progress THEN the sheet SHALL show the normal open body and, below it, the upgrade progress part: rings, "x of y", real-life work left, upgrade workers plus and minus, and Cancel upgrade with its warning. The Upgrade button SHALL be replaced by that part. (Decided 2026-11-22)
6. The upgrade menu content beyond the data SHALL be left for a later ticket. (T14)
7. The Edit button SHALL start edit mode for that building. (T13)

### Requirement 23: Hints and Settings

**User story:** As a new player, I want short tips the first time something happens, so that I learn without a tutorial mode.

#### Acceptance Criteria

1. The system SHALL show a hint in the dialog box as text with a pulsing outline on the target element. A hint SHALL be a plain event. There SHALL be no tutorial mode. (T17)
2. The hints SHALL be data rows (trigger, text, target). The five MVP hints SHALL be: go exercise (Hall placed), what the rings mean (first scaffold), no workers (scaffold has 0), what the "!" is (first ready building), food short (food first hits 0). (T17)
3. WHEN "Got it" is tapped THEN the system SHALL close the hint for good and save it in a seen list. (T17)
4. WHEN "Don't show tips" is tapped THEN the system SHALL turn all tips off. (T17)
5. The system SHALL provide a Settings sheet from a gear button with a "Show tips" switch and "Show all tips again". Nothing else SHALL be in Settings. (T17)
6. WHERE the app is a debug build THEN a debug action SHALL reset the seen list. (T17)
7. Characters, portraits, story, quests, replayable tutorials and a help screen SHALL NOT be built. (T17)
8. The dialog box SHALL exist as a reusable element: text, optional portrait, tap to continue. (T13)

### Requirement 24: Navigation, dialog and drawer slots

**User story:** As the owner, I want navigation behind one router, so that full-screen modes can be added later.

#### Acceptance Criteria

1. The city SHALL be the home view. Everything else SHALL be a sheet, popover, modal or drawer over it. There SHALL be no tab bar. (T13)
2. One router SHALL open every screen. A full-screen takeover SHALL be addable without reshaping the city screen. (T13)
3. The footer SHALL hold Build and Edit. The header SHALL hold resources and people. A gear button SHALL open Settings. (T13, T17)
4. A debug button SHALL show in the corner in debug builds only. (T13)
5. A bottom drawer element SHALL rise to about half or two thirds of the screen and hold any content passed in. (T13)
6. Other people's towns, the Watch glance, Records, Marketplace and Mission board content SHALL NOT be built. (T13, Out of scope)

### Requirement 25: Art stages

**User story:** As the owner, I want every building to show build progress in four stages from day one, so that scaffolds look right before real art exists.

#### Acceptance Criteria

1. A building SHALL show 4 stages, at 25%, 50%, 75% and 100% of build progress. Progress SHALL be the share of total gathered across cost resources. (T12, T18)
2. Each building SHALL be one model of named parts. Each stage SHALL be a list of part names in data. (T18)
3. IF a building has no stage parts THEN the system SHALL use the shared scaffold, sized to the footprint. (T18)
4. IF a building has no model THEN the system SHALL draw a plain box. (T19)
5. The Village Hall and House SHALL get real art first. The others SHALL use a plain box plus the shared scaffold. (T18)
6. "Pieces per tile side" SHALL be a data number per building, starting at 2. A parts-per-building limit SHALL be data, starting near 40. (T18)
7. Each stage SHALL be merged into one mesh, so a building costs few draw calls. (T18)
8. A script SHALL build a building from a layout in data. (T18)
9. The system SHALL be measured at 30 staged buildings on a device. The result SHALL be recorded before the detail number is raised. (T18)

### Requirement 26: Notifications

**User story:** As a player, I want a nudge when a build is ready or food is short while the app is closed.

#### Acceptance Criteria

1. The system SHALL support two local notifications: build ready and food short. Both SHALL be off until the player allows them. (T15)
2. WHEN the app is open THEN the event SHALL show in the app and no notification SHALL be sent. (T15)
3. The system SHALL send at most one of each kind a day. The number SHALL be data. (T15)
4. The service SHALL sit behind an interface. (T15)

### Requirement 27: Sync delivery

**User story:** As a player, I want earning to arrive as fast as Health allows, so that the city feels live.

#### Acceptance Criteria

1. The system SHALL read Exercise and Stand goals, workouts, and samples with start and end times, and steps. (T01, T10)
2. The system SHALL turn on Health background delivery and carry the `com.apple.developer.healthkit.background-delivery` entitlement. (T01)
3. WHEN a background wake or app open happens THEN the system SHALL re-read the activity summary and run a sync. (T01, T10)
4. The system SHALL credit by sample or workout end time, because late samples keep their old end time. (T01)
5. The player-facing promise SHALL be "as fast as Health lets us", often about hourly. (T01)

### Requirement 28: Saving

**User story:** As a player, I want my city to survive restarts, so that I do not lose progress.

#### Acceptance Criteria

1. The system SHALL save: the wallet, placed buildings (anchor, rotation, state, upgrades, cost paid, people), scaffold progress per resource, paid progress per resource per day, fixed daily goals, the state log, the seen-hints list, and settings. (T10, T17)
2. Saving SHALL live in SlimCityPersistence. CloudKit sync SHALL stay off. (T10)
3. Feature data SHALL be saved apart from the city. (T09)
4. WHEN a save is loaded THEN the city SHALL equal the one saved.

### Requirement 29: Debug tools

**User story:** As the developer, I want debug tools that do not corrupt earning, so that I can test fast.

#### Acceptance Criteria

1. Debug tools SHALL be fake progress (not fake days), add resources, reset, and reset the seen-hints list. (T10, T17)
2. Debug additions SHALL go on top of what was earned and SHALL NOT change paid progress. (T10)
3. All debug code SHALL be under `#if DEBUG`. (T10)

### Requirement 30: Switched-off hooks

**User story:** As the owner, I want unfinished ideas present as named switches, so that I can turn them on after play tests.

#### Acceptance Criteria

1. The data file SHALL contain a `hooks` section listing each hook below with a boolean, all false.
2. The hooks SHALL be: food penalty (R8.6), neighbor bonuses (R6.5), typed-in filter (R3.9), ring overflow (R1.8), alternative fill rules (R12.12), minimal payout form (R19.3).
3. Each hook SHALL have a one-line note in the data saying what turns it on.
4. The system SHALL NOT show a placeholder screen for any hook. (T09)
5. WHEN a hook is false THEN the system SHALL behave as if the hook does not exist.

## Out of scope

Real networking and other people's towns. Bot trading. Quests and bounty content. Medals and reskins. Records content. The "pledge and lock your day" loop. Passive idle tick production. The Watch glance. A gold exchange. The chase (what happens when everything is built). A food shortage penalty. Neighbor bonuses.
