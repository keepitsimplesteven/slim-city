# Construction model flip: overview (read-only analysis)

Read from `proto/5-art-wrapup` (f0d314c). Nothing changed or committed.
Core path prefix: `SlimCityCore/Sources/SlimCityCore/`.

## 1. How it works now

**Flow:** earn resources from rings -> pay full cost at placement -> scaffold fills from ring progress -> `.ready` -> player taps to open.

| Piece | Where | Today |
|---|---|---|
| Place | `Game/ConstructionEngine.place` + `Placement.check` | Throws `.notEnoughResources` unless `wallet.canAfford(Pricing.cost)`. Takes the cost from `wallet`. Creates `PlacedBuilding(status: .scaffold, scaffold: Scaffold(cost:))`. |
| Price | `Game/Pricing.cost` | `baseCost * costGrowth^copies` (1.2 global, per-def override). |
| Scaffold | `Game/CityState.Scaffold` | `target`, `cost`, `gathered`, `workers`, `ready`. `costPaid` on the building is the refund basis. |
| Fill | `Earning/EarningEngine.apply` | Per ring-progress slice: `rule.base * part * construction.assemble * curve(workers)` goes into `rawFills[buildingID]` for the matching resource only. Capped at `cost`. Same slice also pays the wallet. |
| Ready | `EarningEngine` emits `StateChange.ready`; `CityState.apply` sets status/`scaffold.ready` | `gathered == cost` for all resources. |
| Open | `ConstructionEngine.open` -> `.opened` | Ribbon cut. Effects start here. |
| Upgrade | `startUpgrade` + `Placement.checkUpgrade` | Same pay-up-front. `.upgradeStarted(id,node,cost)`. |
| Cancel | `ConstructionEngine.cancel` | Refunds the full `scaffold.cost`. Progress is lost. |
| Delete | `ConstructionEngine.delete` | Refunds `costPaid` (+ upgrade cost if upgrading). |
| Workers | `Game/People`, `ConstructionEngine.addWorker/removeWorker`, `StateChange.workersChanged` | Manual assign. `maxWorkersPerScaffold` 3, `constructionCap` from Hall effects, `People.shrinkChanges` trims on delete. |
| Curve | `EarningEngine.curve`, data `construction.workerCurve [0,1,1.5,1.8]`, `assemble 2.0` | Diminishing returns per scaffold. |
| Earning | `EarningEngine`, `PaidProgress`, `Days`, data `earning` (cap 1.5, overflow hook off) | `PaidKey(source, day)` stores what was already paid. Samples are split by time so `StateLog.state(at:)` gives the right effects. |
| Log | `Log/StateLog`, `StateChange`, `TimedChange` | Replay of structural changes. Fill is NOT logged: it is derived from ring progress. |
| Food | `Earning/FoodService.consume`, `intervalNeed` | Hourly walk over `lastFoodAt`. Uses today's people. |
| Display | `Earning/WorkLeft` (`RealLifeWork.left`), `PaidProgress` | "x of y gathered, z minutes left" in real units. |
| Badges | `Rules/Rules.swift` `BadgeEvaluator`; data `badges` (ready, needsWorkers, needsFood) | `needsWorkers` = scaffold with 0 workers. |
| Persistence | `SlimCityPersistence`: `StoredCity` (wallet, `lastSyncAt`, `lastFoodAt`), `StoredBuilding` (`scaffoldJSON`, `costPaidJSON`), `StoredPaidProgress`, `CitySnapshot.schemaVersion` | Scaffold is JSON in one blob. |
| Sync | `Sync/LiveSyncCoordinator.apply(days:now:)` -> `SyncReport`, `CollectedPayload` | Calls `EarningEngine.apply`, then `FoodService`, then saves. |
| App | `ViewModel/CityViewModel` (`beginPlacement`, `confirmPlacement`, `addWorker`, `cancelConstruction`, `workLeft`, `buildProgress`, `sheetModel`), `PresentationModels` (`ResourcePopoverModel`, `CollectedView`, `WorkLeftText`, `BuildVisual`), `Views/BuildingSheetView.scaffoldPart` + `RingView`, `Views/SceneOverlays.BuildingMarkers`, `Render/SharedScaffold` | Rings per cost resource. Build menu greys out what you can't afford. |

Note: the hook `alternativeFillRules` in `game-data.json` already reserves a "stockpile-drawn fill" slot. It has no code behind it.

## 2. What must change, by layer

### Core (pure)
**Changed**
- `Scaffold`: `cost` stays. `gathered` now means "pulled and spent". Add `lastPulledAt: Date?` only if the pull needs a per-scaffold clock (see decision 2).
- `ConstructionEngine.place` / `startUpgrade`: no wallet check, no wallet debit. `costPaid` stays 0 until done, then = `cost`. `Placement.check` drops the `canAfford` guards (building and upgrade).
- `ConstructionEngine.cancel`: refund = `scaffold.gathered`, not `cost` (decision 3). Same for `delete` of a scaffold or upgrade.
- `EarningEngine.apply`: stop writing `rawFills` from ring progress. Instead, boost step (below). `SyncResult.barFills` changes meaning.
- `EarningEngine.curve` and data `workerCurve`: now sets the pull rate, not a fill rate.
- `Pricing.cost`: unchanged math, but "copies" now counts scaffolds too (it already counts all placed). Cost is fixed at placement.
- `RealLifeWork.left` (`WorkLeft`): "minutes of activity left" no longer exists. Replace with "time left at current pull rate" (Date/hours) plus the boost hint.
- `BadgeEvaluator`: `needsWorkers` stays. Add `starved` (scaffold waiting on an empty stockpile) if wanted.
- `People.summary` / `shrinkChanges`: unchanged API. Workers are still assigned.

**New**
- `Game/PullEngine` (or in `ConstructionEngine`): `advance(state, from:, to:, data:)`. For each scaffold, `rate = pullPerHour * curve(workers)` per resource (split by cost ratio). Takes from `wallet` up to what is there, adds to `gathered`. Emits `.ready`. Deterministic, pure.
- `StateChange` cases: none strictly needed. Pull is derived from time + wallet, like fill is derived today. See replay.
- Boost share: `BoostPool` helper. Splits one payout slice evenly over open scaffolds that still need that resource. Largest-remainder rounding on `Decimal` (decision 8).
- `GameData`: new `ConstructionRules` fields (below).

**Deleted**
- The `rawFills` / `barFills` block in `EarningEngine.apply` and the `assemble` multiplier in fill.
- `PlacementError.notEnoughResources` for placement (keep the case if upgrades or Hall keep a gate).
- `RealLifeWork` ring-minutes text path (`WorkLeftText`).

### Data (`Resources/game-data.json`)
- `construction`: add `pullPerHourPerResource` (e.g. 10), keep `workerCurve`, `maxWorkersPerScaffold`. Add `boostShare` (0..1, "most/all"), `boostSplit: "even"`. Drop or repurpose `assemble`.
- `hooks.alternativeFillRules` -> remove (now real), add `hooks.liveRingBoost` if the live boost should be switchable.
- Bump `schemaVersion`. `GameDataTests`, `DataResourceTests` check required fields.
- Badge/hint copy for scaffold text.

### Persistence
- `StoredCity`: add `lastPullAt: Date?` (pull walk marker, like `lastFoodAt`). Lightweight migration (optional field).
- `StoredBuilding.scaffoldJSON`: `Scaffold` shape changes only if `lastPulledAt` is added. Decoding old JSON needs defaults.
- `CitySnapshot.schemaVersion` bump plus a migration rule for in-flight scaffolds from old saves (decision 10).
- No change to `StoredPaidProgress`.

### Replay / StateLog
- Today fill is not logged, so nothing in the log carries fill. Same stays true if pull is derived. But pull now reads the **wallet over time**, and the wallet is not in the log. Replay of "state at time t" cannot say what the stockpile was. Two options: (a) pull is a forward walk done at sync (like `FoodService`), results stored in the snapshot, log unchanged; (b) log a `.pulled(id, bundle)` change per walk. Recommend (b): add `StateChange.pulled(id:, amount:)` and `.boosted(id:, amount:)`, so `CityState.apply` stays the single source of truth and tests can replay.
- `EarningEngine.apply` uses `log.state(at: time)` for effects at each sample. That still works. `StateLog.pruned` baseline keeps `gathered` inside `Scaffold`, fine.
- `StateLogStore` / `TimedChange` Codable: new cases mean old logs still decode (additive).

### AppLogic / app
- `LiveSyncCoordinator.apply`: order becomes earn -> boost -> pull walk -> food walk. Food first or last is decision 7.
- `CityViewModel`: `beginPlacement`/`confirmPlacement` and `buildMenu` entries drop the affordability grey-out. `cancelConstruction`, `workLeft`, `buildProgress`, `sheetModel` change.
- `PresentationModels`: `ResourcePopoverModel` (add "reserved for building"?), `CollectedView` (show how much went to scaffolds vs wallet), `WorkLeftText`, `BuildVisual`.
- `BuildingSheetView.scaffoldPart` / `RingView` / `SceneOverlays.BuildingMarkers`: rings now show "pulled / cost" per resource. Text becomes "x of y pulled, about N h left". Worker +/- stays.
- Badges: add starved state.
- Watch app: untouched (do not touch embed).

### Tests that break
- Core: `ConstructionEngineTests` (place/upgrade debit, cancel refund), `PlacementTests` (`notEnoughResources`), `EarningEngineTests` (barFills, ready from fill, curve), `StateLogTests` (new cases), `GameDataTests`/`DataResourceTests` (schema/fields), `HooksTests` (`alternativeFillRules`), `RulesTests` (badges), `FoodServiceTests` if the order changes.
- Persistence: `SnapshotMappingTests`, `PersistenceControllerTests` (schema version, new field).
- AppLogic: `UISlotsTests` (placement gate, work left, sheet model), `AppLogicTests` (sync report, collected payload), `ArtTests` (only if `buildProgress` changes).

## 3. What stays
- Ring earning, caps, `PaidProgress`, `Days`, overflow hook, sample splitting, effects at sample time.
- Hall as gate, unlock levels, grid, placement geometry, move/rotate, edit mode.
- People, stationed workers, max 3 per scaffold, worker curve shape.
- Ready -> "!" -> tap to open (effects start on open). 4 visual stages (now driven by pulled share).
- Upgrade tree and `checkUpgrade` rules (minus the cost gate).
- Pure-Core / Persistence / app split, Watch decoupling, camera, art pipeline.

## 4. Risks and open decisions for the owner
1. **Rate curve.** What is "~10 wood/hr"? Per resource or total? Per worker with the existing `[0,1,1.5,1.8]` curve? Does 0 workers pull nothing (like now)?
2. **Pull clock.** Does the walk run on real time between syncs (needs a `lastPullAt`, offline catch-up) or only when the app syncs? Real time means a closed app still builds.
3. **Cancel refund.** Refund only what was pulled (recommended), or everything minus a loss? Delete of a finished building keeps today's `costPaid` refund?
4. **Empty stockpile.** Scaffold waits (badge "starved"), or does the pull go negative? Recommend wait. Which scaffold gets the next unit when several wait: oldest first, or even split?
5. **Competition with food.** Food eaten each hour comes from the same wallet. Does food rank above construction? If workers pull food, people can starve. Recommend: food resource is never pulled by scaffolds unless the cost has food; food walk runs first.
6. **Boost size.** "Most/all" of earned resources go to scaffolds: is it `boostShare` 1.0? Does it come out of the wallet payout (player sees less) or on top? Does the Collected modal show it?
7. **Order of operations in one sync.** Earn -> boost -> pull -> food gives different totals than food first. Pick one and test it.
8. **Even split and rounding.** `Decimal` split over N scaffolds leaves remainders. Rule: largest remainder, ties by placement order. A scaffold that needs less than its share returns the rest to the pool (loop until empty).
9. **Over-100% / overflow.** Boost past a scaffold's cost: cap it, return the spill to the wallet, or to other scaffolds. Does the ring overflow hook (1.5 to 2.0 raw) also boost?
10. **Old saves.** Existing in-flight scaffolds were paid up front. Migrate as `gathered = cost*share` or refund and re-place? (Prototype only: a wipe may be acceptable.)
11. **Anti-cheat.** Placing is free now, so a player can spam scaffolds to soak boost. Cap open scaffolds (Hall level)? Typed-in filter hook is off. Cost growth counts scaffolds, which makes spam expensive later but not at placement.
12. **Placement without gate.** Does the Hall gate/unlock still hold? Is there a cap on scaffold count so one resource isn't split too thin?
13. **Live boost vs pull.** If the ring gives a live boost AND the same resource enters the wallet, is the wallet credit skipped (no double count)? Pick: boost takes first, remainder to wallet.
14. **Wording.** The rings now mean "pulled from stockpile". The "minutes of exercise left" text from earlier feedback no longer works. Owner decides the new text and whether rings keep the concentric style.
15. **Hall.** Hall upgrades use the same model? Hall is the gate, so starving it blocks everything.

Technical risk: moderate. Money-like `Decimal` math across three engines, and replay must stay deterministic. Simulator for the economy (`project.economy_sim`) must be rerun: its numbers assume the old fill rate.

## 5. Ordered tasks (slices)
1. **Decisions.** Owner answers 1-10 (at least rate, refund, empty, order). Log in `implementation-decisions.md`.
2. **Data.** New `construction` fields, schema bump, remove `alternativeFillRules`, update data tests.
3. **Core: free placement.** Drop wallet gate and debit in `place`/`startUpgrade`/`Placement`. Update `PlacementTests`.
4. **Core: pull engine.** `PullEngine.advance` with rate, curve, wallet limit, `.ready`. Add `StateChange.pulled` + `apply`. Tests: rate, empty, many scaffolds, replay.
5. **Core: boost.** `BoostPool` even split with rounding. Rewire `EarningEngine.apply` (remove `rawFills`). Tests: split, spill, cap.
6. **Core: cancel/delete refunds** on `gathered`. Tests.
7. **Core: food order and badges.** Pick order, add `starved` badge, `WorkLeft` replacement. Tests.
8. **Persistence.** `lastPullAt`, schema bump, migration of old scaffolds. Tests.
9. **AppLogic.** `LiveSyncCoordinator` order, `CityViewModel` (no afford gate, work left, progress), `PresentationModels`, collected view. `UISlotsTests`/`AppLogicTests`.
10. **App views.** `BuildingSheetView`, `RingView`, `SceneOverlays`, build menu, new copy.
11. **Sim.** Update the economy sim, rerun personas, check for stalls and spam.
12. **Verify.** Package tests, simulator build, device deploy; the on-phone check stays with the owner.

Slices 3-7 are Core only and can be tested headless. 8-9 need the Persistence/AppLogic packages. 10 needs Xcode and a simulator and cannot be checked headlessly.

*Not checked: nothing was built or run. App-target files were read by grep for names only; the exact `CityViewModel` bodies were not read in full.*
