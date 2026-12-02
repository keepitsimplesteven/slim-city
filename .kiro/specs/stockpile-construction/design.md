# Design: Stockpile construction

Read first: `docs/prototype/construction-model-overview.md` section 1 ("How it works now") and section 2 (what changes by layer). This file replaces its section 4 (open decisions) with the owner's answers and the defaults below. `tasks.md` in this folder is the work list.

Branch base: `proto/6-feedback-1`. This is feedback-1 bullet 8, no longer on hold.

## 1. Goal

1. Saved-up resources should feel meaningful.
2. It should be clear what is adding progress to a building under construction.

Hard rules from the owner (do not break):

- **No effort metric.** A cost is resources only. Build time comes from the pull rate and what you earn. Do not add an effort, time-cost or duration field to a building.
- **Levers live in data.** Rates, caps, weights and modes sit in `game-data.json`, not code.
- **Styling is not in this spec.** Slots and behavior only. Look and feel is decided by prototype rounds with the owner.
- **Stubs behind hooks** for anything still undecided.

## 2. Rules

### R1. Placing is free; a few scaffolds at once
- Placing a new building or starting an upgrade (Hall included) costs nothing at placement. The cost is fixed at placement time (`Pricing.cost`, unchanged math).
- At most `construction.maxOpenScaffolds` scaffolds are open at once. Default 3. A new building, an upgrade and a Hall upgrade each count as one. A scaffold that is `ready` (waiting for the player to tap to open) no longer counts.
- Placing past the cap throws a new `PlacementError.tooManyScaffolds`.
- The Hall gate and unlock levels are unchanged.

### R2. Exactly two sources of progress
Every unit on a scaffold's bar came from one of these, and the UI names which.

| Source | When | Name in the UI |
|---|---|---|
| **Earned** | Resources earned from rings, applied at the time they were earned | "from workouts" |
| **Pull** | Workers move resources from the stockpile onto the scaffold over time | "from stock" |

There is no third source. A stockpile that grows only comes from R5.

### R3. Earned resources go to scaffolds first
When rings pay out a resource type (an *earn event* with a time and an amount):

1. Split the amount over open, not-yet-full scaffolds that still need that resource, using the allocator (R4) with weight `workers + construction.scaffoldBaseWeight` and cap = what the scaffold still needs of that resource.
2. Whatever is left goes to the stockpile (`wallet`).

`scaffoldBaseWeight` defaults to 0. So 2, 1 and 0 workers give the ratio 2:1:0, and the 0-worker scaffold gets nothing. Setting it to 1 gives 3:2:1. If every scaffold's weight is 0, everything goes to the stockpile.

**Food reserve.** Types listed in `construction.reserveResources` (default `["food"]`) are kept for people first. Before earned food goes to scaffolds, the stockpile is topped up to the next food interval's need (`FoodService.intervalNeed`). This is the one exception to "scaffolds first". It is a default, not an owner ruling (see section 8).

### R4. The allocator (one function, used twice)
`Allocator.split(amount, among: [(id, weight, cap)]) -> (shares, leftover)`

- Water-filling: share by weight; any item that would exceed its cap gets exactly its cap, and the rest is re-split among the others; repeat until nothing changes.
- Items with weight 0 or cap 0 get nothing.
- All amounts are `Decimal`. Round to `construction.precision` decimal places (default 3). Hand out rounding remainders one unit of the last place at a time by largest remainder, ties by placement order, never exceeding a cap.
- Pure and deterministic. The same input gives the same output on every run.

It is used for R3 (earned) and for R6 (stock too small for everyone's pull).

### R5. The stockpile
The stockpile is the existing `wallet`. By design it is an overflow: it holds what scaffolds could not take, so no workout is wasted even when you had no plan. A player who builds to a plan keeps it near zero and sees real-world progress show up in the city quickly. The stockpile is also what the player spends on anything that is not a scaffold (food, and later other sinks).

### R6. Pull
Each open scaffold with workers pulls from the stockpile, per cost resource `r`:

```
rate(s, r) = (construction.pullPerDay[r] / 24) * workerCurve(workers(s))      units per hour
```

- `workerCurve` is the existing `[0, 1.0, 1.5, 1.8]`. Zero workers pull nothing.
- A scaffold never pulls more than it still needs of `r`.
- If the stock of `r` cannot cover everyone, split what is there with the allocator (weight = workers, cap = what each could pull in the step).
- `pullPerDay` is a map with one entry per resource. Each starts at that resource's `base` yield from `resources` (food 100, wood 30, stone 12, gold 100), so one worker (curve 1.0) pulling for a full 24 hours moves one day's base yield, before any boosts. Here "base yield" means `base` at a 100% ring, not the 1.5 cap and not building effects. The owner tunes the numbers. Do not tune them. Tests set their own values.
- The pull never takes the food reserve (R3).
- The player can be far ahead of the pull: with a big stock, raise `pullPerDay` and the build is near instant. That is a data change.

A scaffold becomes ready when `gathered == cost` for every cost resource. The `.ready` change carries the real time it filled.

### R7. Real time and offline catch-up
Progress happens on the clock, not on app opens. The result must be the same whether the app syncs every minute or once after a night.

`ConstructionReplay.run(state, events, from, to, data, mode)` walks a timeline from `from` (the stored `lastPullAt`) to `to` (now):

1. **Timeline events**, sorted by time (ties: earn events first, then food ticks):
   - earn events (R3);
   - food ticks at each `foodIntervalMinutes` boundary (the existing walk, now a step inside the replay, so food and pull share one timeline);
   - nothing else. Workers and placement cannot change while the app is closed.
2. **Between two events** every rate is constant. Find the next breakpoint, the earliest of: the next event, a scaffold's need for some `r` reaching 0, the stock of some `r` reaching 0. Move every scaffold forward to that point (pull amounts as a closed-form product of rate and time, limited by stock and need), then apply the event if there was one. Every step consumes an event, fills a scaffold or empties a stock, so the loop ends.
3. **Late data.** An earn event timed before `from` (a late Health sample for a past day) is applied at `from`. History is not rewritten.
4. At `to`, store `lastPullAt = to`.

Replay emits one aggregated change per scaffold per cause per run: `StateChange.pulled(id:, amount:)` and `StateChange.earned(id:, amount:)`, stamped at `to`. `.ready(id:)` is stamped at the true fill time. These feed the per-scaffold log (R12). Effects do not change on these, so replay of effects by `StateLog.state(at:)` is unaffected.

**Timestamps for earning** (changes to `EarningEngine`). Today each ring-progress slice is priced at its Health sample's start time, and progress with no samples is priced at `lastSyncAt`. That second case is the problem for a workout that crosses midnight: day 2 can have ring progress and no samples. New rule: progress with no samples is stamped at `max(lastSyncAt, start of reading.day)`, and never later than `now`. The Health day total stays the truth for how much each day pays. Samples only decide when.

### R8. Cancel and delete
- Cancel a scaffold: refund `scaffold.gathered` (what was actually pulled or earned onto it). The stockpile gets it back.
- Delete a finished building: refund `costPaid` as today. `costPaid` is set to `cost` when the build finishes (it was paid at placement before).
- Upgrade scaffolds follow the same two rules.

### R9. Instant mode (debug)
Purpose: test the "no scaffolds, build when you can afford it" design without a second code path.

- `ConstructionMode` is `.timed` (default) or `.instant`. It is a parameter to `ConstructionEngine.place`, `startUpgrade` and `ConstructionReplay.run`. It is not stored in the saved city and not in `game-data.json`. The app keeps it in a debug setting and passes it in.
- In `.instant`, placing requires the full cost in the stockpile (`PlacementError.notEnoughResources`), takes it, and the building is `ready` at once. The player still taps to open it. Scaffold cap does not apply. Workers are not needed.
- In `.timed` nothing in R1 to R8 changes.
- Debug toggle sits in `Debug/DebugPanel.swift` with the other debug tools. It is off by default and is hidden outside debug builds.

### R10. Overnight sync
The sync already reads the last 7 days and pays `ring total - already paid` on every open, foreground and background wake. Keep that. Add:

- `lastOpenedDay: DayKey?` stored with the city.
- On the first sync of a new local day (`lastOpenedDay != today`), the coordinator sets `rolledOver = true`, runs the normal sync plus replay, and produces an `OvernightReport`: per scaffold, what came from workouts and what came from stock; builds that became ready and when; resources that went to the stockpile; per-day payouts for the days in the window.
- The app shows the report as a "While you were away" card on open. Reuse the Daily summary sheet. If nothing happened, show nothing.
- Never freeze yesterday on the first open. The watch can deliver data hours late, so the 7-day window keeps paying.
- Local midnight is the day boundary, as in `Days` today.

### R11. Resource rings
- A ring around the icon of each resource that comes from a Health ring: **food = move, wood = exercise, stone = stand**. Gold (steps) has no ring and no special treatment yet.
- It mirrors the watch ring for today: fraction = `reading.total / reading.goal` from the same readings the engine pays on. One lap at 100%. A second lap from 100% to the pay cap (`earning.cap`, 1.5). The full second lap means "Daily max".
- It resets at local midnight with the rings.
- Data comes from the last sync (`TodayRings`: day, three fractions, `asOf`). It shows the stale note when `asOf` is old, like the existing stale-sync note. It refreshes on foreground.
- Slots only: ring colors default to the watch's red, green and blue. Thickness and style are decided in prototype rounds.

### R12. What the player sees on a scaffold
- Per cost resource: pulled-plus-earned over cost (the existing `RingView`).
- Status line: "waiting on: Wood" when a resource is out of stock and no earn is coming; otherwise "about N h left at this pace" when it can be computed, else nothing. Never show a made-up number.
- A short log of the latest causes: "+25 Wood from workouts", "20 Wood from stock".
- A scaffold with 0 workers shows "needs a worker" (the existing `scaffoldNoWorkers` hint and `needsWorkers` badge).
- Add badge `starved` (scaffold waiting on an empty stockpile).
- The "minutes of exercise left" text path (`WorkLeft`, `WorkLeftText`) is removed.

### R13. Buildings drawn 10% smaller
- Every building model is drawn at `art.buildingScale` (default 0.9) of its footprint, centered in the footprint. The grid, footprints, placement rules and overlap tests do not change. Only the drawn size changes.
- Why: in the stress test, buildings packed edge to edge were hard to tell apart. The gap is about 5% of the footprint on each side.
- Applies to finished buildings, scaffold stages, the placement ghost and the ready "!" marker position. Tap and drag hit areas keep the full footprint.
- Uniform scale on all three axes, so proportions hold. The parts-limit check from the stress test is not affected.

## 3. Data (`game-data.json`)

```json
"construction": {
  "workerCurve": [0, 1.0, 1.5, 1.8],
  "maxWorkersPerScaffold": 3,
  "maxOpenScaffolds": 3,
  "scaffoldBaseWeight": 0,
  "pullPerDay": { "food": 100, "wood": 30, "stone": 12, "gold": 100 },
  "reserveResources": ["food"],
  "precision": 3
}
```

- In `art`, add `buildingScale: 0.9`. Validation: between 0.5 and 1.0.
- Remove `assemble` and `hooks.alternativeFillRules`.
- The old fill path is deleted, not kept behind a hook. The only switch is `ConstructionMode` (R9).
- Bump `schemaVersion`. `GameData` validation: `maxOpenScaffolds >= 1`, `scaffoldBaseWeight >= 0`, every resource has a `pullPerDay` entry above 0, every `reserveResources` entry is a real resource, `precision` between 0 and 6.

## 4. Public API this spec changes (explicitly allowed)

| Where | Change |
|---|---|
| Core `Scaffold` | `gathered` means pulled plus earned. Doc comment changes. No new stored field. |
| Core `StateChange` | New cases `.pulled(id:amount:)`, `.earned(id:amount:)`. Additive, old logs still decode. |
| Core `PlacementError` | New `.tooManyScaffolds`. `.notEnoughResources` is now thrown only in instant mode. |
| Core `ConstructionEngine.place`, `startUpgrade` | New `mode: ConstructionMode = .timed` parameter. No wallet debit in `.timed`. |
| Core `EarningEngine.apply` | No longer fills bars or pays the wallet directly. Returns `[EarnEvent]` and the new `PaidProgress`. `SyncResult.barFills` is removed. |
| Core new | `Allocator`, `ConstructionReplay`, `ConstructionMode`, `EarnEvent`, `OvernightReport`. |
| Core `FoodService` | Adds a single-interval `step`. `consume(to:...)` is built on it and keeps working. |
| App render | `art.buildingScale` read from data; no Core API change. |
| Persistence | `CitySnapshot`/`StoredCity`: add `lastPullAt`, `lastOpenedDay`, `todayRings`. Schema version bump with migration (Task 8.1). |

Nothing else in the public API of Core or Persistence changes. Core stays free of UIKit, SwiftUI, SceneKit, HealthKit, WatchConnectivity and SwiftData. Persistence still depends one way on Core.

## 5. Order of operations in one sync

1. Health readings -> `Days.prepare` -> `EarningEngine.apply` returns earn events (each with a time) and updated `PaidProgress`.
2. `ConstructionReplay.run` from `lastPullAt` to `now`, with the earn events and the food ticks. This replaces the separate `FoodService.consume` call.
3. Append changes to the state log. Save snapshot (state, `lastPullAt`, `lastOpenedDay`, `todayRings`).
4. Build `SyncReport` and, on rollover, `OvernightReport`.

## 6. Worked examples (these become tests)

All numbers are examples for the tests, not balance.

**A. The owner's example.** One scaffold, cost 100 wood, 1 worker, test data with `pullPerDay.wood = 240` (10 an hour), `workerCurve[1] = 1`. Stockpile 30 wood at t=0. An earn event of 25 wood at t=0.5h. Run to t=2h.
- 0 to 0.5h: pull 5. Scaffold 5, stock 25.
- t=0.5h: earn 25 goes to the scaffold. Scaffold 30, stock 25.
- 0.5h to 2h: pull 15. Scaffold 45, stock 10.
- Result: gathered 45/100, stock 10.

**B. Stock runs dry.** Same, but stock 10 and no earn event, run to t=2h. Scaffold 10, stock 0. The pull stops at t=1h. Add an earn event of 25 at t=1.5h: scaffold 35, stock 0.

**C. Three scaffolds, weights 2, 1, 0.** An earn event of 60 wood, each scaffold needs 100. Shares 40, 20, 0. If scaffold 1 only needs 30 more: it takes 30, the other 10 go to scaffold 2 (now 30). If both are capped, the rest goes to the stockpile.

**D. Instant mode.** Stockpile 120 wood, a house costs 100. `.instant`: placing takes 100, building is `ready`, stock 20. With stock 90: throws `.notEnoughResources`.

**E. Replay equals live.** Running the replay in one call from t=0 to t=8h gives the same state as running it in eight calls of one hour each, given the same events.

**F. Midnight.** Ring progress for day 2 with no samples and `lastSyncAt` on day 1 evening is stamped at day 2 midnight.

**G. Late data.** An earn event timed before `from` is applied at `from`.

## 7. Risks

- `Decimal` math across the allocator, replay and food step. Mitigation: examples E and a property test (stock is never negative, `gathered <= cost`, total resources in = total out).
- Food now shares the replay timeline. Behavior of `FoodServiceTests` must not change for the old call.
- Many scaffolds with tiny shares: bounded by `maxOpenScaffolds`.
- Clock changes by the player move time forward: bounded by stock, because time cannot create resources.
- Old saves: handled by Task 8.1.
- The economy simulator assumes the old fill rate. It needs updating (Task 11.1) before anyone trusts balance.
- App views and the watch-ring match on a real device cannot be verified headless. Say so in reports.

## 8. Defaults chosen by the author, for the owner to confirm

These were not directly ruled on. Each is data or a small change.

1. **Cap counts upgrades and the Hall.** All scaffolds share the 3 slots.
2. **Food reserve.** People eat first. Earned food tops up the reserve before scaffolds get any.
3. **Cancel refunds what is on the scaffold**, not the full cost.
4. **Base weight 0.** A scaffold with no workers gets no earned share. Data lever.
5. **Old in-flight scaffolds** keep their `gathered` and get the unpulled part of the old up-front payment back to the stockpile.
6. **Ready still needs a tap to open.** Same in instant mode.
7. **"Base max yield"** in `pullPerDay` means each resource's `base` at a 100% ring. Using `base x cap` (1.5) instead would be a data change.
