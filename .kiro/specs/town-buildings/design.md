# Design: Town buildings (Marketplace, Mission board, Dock)

Read `requirements.md` first. Rule numbers are `R<n>` from it. File paths are under `SlimCityCore/Sources/SlimCityCore/` unless stated. Code facts below were read on `origin/prototype` at `c6622fe` (after PR #47). Names marked **(confirm)** were not read in full and must be checked in code before use.

## 1. Approach

Three small features, each with its own **pure Core engine**, one **saved record** under its `featureId`, one **AppLogic model**, and one **view**. Nothing new is added to `CityState`. The wallet is changed the way placing a building changes it: directly, then `saveCity`. The wallet is not rebuilt from the timed log (`CityState+Apply` says it never touches the wallet), so no new `StateChange` is needed.

```
game-data.json  ->  GameData (missions, marketplace, dock)
                       |
   Health ---> MissionHealthProviding ---> MissionEngine ----> MissionRecord  (missionBoard)
                       |                                           |
   tap Buy  ---------> Marketplace ---------------------------> MarketLog     (marketplace)
                       |                                           |
   sync events ------> ContractEngine <-- PartnerSource           DockRecord   (dock)
                       ^                  NegotiationSource            |
                       +---- OfferScheduler (seeded)                   |
                                                                       v
                                        wallet (CityState) + notifications + overnight report
```

Rule for all three: **seeded things come from the date, not from storage.** The mission roll, the cities' daily wobble, and incoming offers are all computed from a stable seed, so they are the same on any phone and are never saved (R3.2, R6.2, R8.4).

## 2. Shared pieces (Core)

### 2.1 Stable seeded random

Swift's `Hasher` and `SystemRandomNumberGenerator` are not stable across launches. Add:

```swift
/// FNV-1a over UTF-8, then SplitMix64. Same output on every device and run.
public struct SeededRandom: Sendable {
    public init(seed: String)             // FNV-1a 64 of the string
    public mutating func nextUInt64() -> UInt64
    public mutating func unit() -> Decimal          // 0..<1, from the top 53 bits
    public mutating func int(in range: ClosedRange<Int>) -> Int
    public mutating func shuffle<T>(_ items: [T]) -> [T]   // Fisher-Yates
}
```

Seeds are plain strings: `"missions|<DayKey>"`, `"wobble|<cityId>|<resource>|<DayKey>"`, `"offers|<DayKey>"`. A test pins a few outputs so a change breaks the build.

### 2.2 Feature records

Each record is `Codable` and stored with `PersistenceController.saveFeature(_:payload:)` as JSON. `loadFeature` returns `nil` when none exists, which is the empty record. A record never holds a derived value. A small `FeatureStore` helper in AppLogic wraps load, save and delete with a `JSONEncoder` using sorted keys and ISO dates.

### 2.3 Data (`game-data.json`)

```json
"missions": {
    "tierMultipliers": [1, 2.5, 6],
  "reflectionLookbackDays": 30,
  "strengthWorkoutTypes": ["functionalStrengthTraining", "traditionalStrengthTraining", "highIntensityIntervalTraining", "coreTraining"],
  "kinds": [
    { "id": "patrol",     "name": "Patrol",       "resource": "gold",  "metric": "steps",          "rewardBase": 25, "targets": [1000, 2500, 7500] },
    { "id": "courier",    "name": "Courier",      "resource": "wood",  "metric": "runDistance",    "rewardBase": 8, "targets": [1609.344, 4828.032, 8046.72] },
    { "id": "repairs",    "name": "Town repairs", "resource": "stone", "metric": "strengthMinutes","rewardBase": 3, "targets": [5, 10, 15] },
    { "id": "reflection", "name": "Reflection",   "resource": "food",  "metric": "mindfulMinutes", "rewardBase": 25, "targets": [1, 3, 5] }
  ]
},
"marketplace": { "exchangeRate": 5, "payWith": "gold", "sells": ["food", "wood", "stone"] },
"dock": {
  "negotiationSlots": 3, "replyDelaySeconds": 5, "offersPerDay": { "min": 1, "max": 2 }, "offerExpiryHours": 24,
  "activeHours": { "from": 6, "to": 22 }, "wobble": 0.2,
  "tradable": ["food", "wood", "stone"],
  "terms": [ { "hours": 24, "share": 0.25 }, { "hours": 48, "share": 0.30 }, { "hours": 72, "share": 0.35 } ],
  "cities": [
    { "id": "greenmere",  "name": "Greenmere",  "icon": "sunflower", "tag": "Farmers",  "multiplier": 1.0, "profile": { "food": 1.0, "wood": 0.4, "stone": 0.5, "gold": 0.6 } },
    { "id": "ironhaven",  "name": "Ironhaven",  "icon": "pick",      "tag": "Miners",   "multiplier": 1.0, "profile": { "food": 0.5, "wood": 0.6, "stone": 1.0, "gold": 0.4 } },
    { "id": "timberfall", "name": "Timberfall", "icon": "pine",      "tag": "Loggers",  "multiplier": 1.0, "profile": { "food": 0.6, "wood": 1.0, "stone": 0.5, "gold": 0.5 } },
    { "id": "goldcrest",  "name": "Goldcrest",  "icon": "crown",     "tag": "Traders",  "multiplier": 1.0, "profile": { "food": 0.4, "wood": 0.5, "stone": 0.4, "gold": 1.0 } }
  ]
}
```

Icons are names only. Art is the owner's call. The data block is decoded with `decodeIfPresent` and defaults, so an old data file still loads (as the terrain spec did). `schemaVersion` 3 to 4.

Types: `MissionRules`, `MissionKindRule`, `MarketplaceRules`, `DockRules`, `CityRule`, `TermRule`, each `Equatable, Codable, Sendable`, Foundation only.

## 3. Marketplace (R2)

```swift
public enum Marketplace {
    /// ceil(n * exchangeRate * goldBase / base_r). Zero for n <= 0.
    public static func goldCost(of n: Int, resource: ResourceType, data: GameData) -> Int
    /// Returns the new wallet, or throws when gold is short. Pure.
    public static func buy(_ n: Int, resource: ResourceType, wallet: ResourceBundle, data: GameData) throws(MarketError) -> ResourceBundle
}
public enum MarketError: Error { case notSellable, noAmount, notEnoughGold }
public struct MarketLog: Codable, Equatable, Sendable {
    public var entries: [MarketEntry]                 // time, resource, amount, goldSpent
    public func boughtToday(now: Date, calendar: Calendar) -> [ResourceType: Int]
    public mutating func append(_ e: MarketEntry, now: Date, retentionDays: Int)
}
```

`Decimal` math with `NSDecimalNumber` rounding `.up` for the cost. The ring base comes from `data.resources[r].base`. Gold is never in `sells`.

AppLogic `MarketplaceModel`: holds the pick and the count, shows `goldCost`, disables Buy on `notEnoughGold` or `n == 0`. On Buy it takes the wallet from `CityViewModel.state`, calls `Marketplace.buy`, saves the city and the log. Resources land in the wallet, so workers see them at once (R2.5).

## 4. Mission board (R3, R4)

### 4.1 Core

```swift
public struct MissionTotals: Equatable, Sendable {      // one local day, from Health
    public var steps: Decimal
    public var runMeters: Decimal
    public var strengthMinutes: Decimal
    public var mindfulMinutes: Decimal
}
public struct MissionSlot: Equatable, Sendable, Identifiable {
    public let tier: Int                // 0, 1, 2
    public let kind: MissionKindRule
    public let target: Decimal
    public let progress: Decimal
    public let state: MissionState      // .active, .done, .collected
    public let reward: Int
}
public enum MissionEngine {
    /// Three different kinds, one per tier. `reflectionAvailable` false removes Reflection first.
    public static func roll(day: DayKey, reflectionAvailable: Bool, rules: MissionRules) -> [MissionKindRule]
    public static func slots(day: DayKey, totals: MissionTotals, record: MissionRecord,
                             reflectionAvailable: Bool, multiplier: (ResourceType) -> Decimal, rules: MissionRules) -> [MissionSlot]
    /// Marks reached targets as done in the record. Returns the changed record.
    public static func settle(_ record: MissionRecord, day: DayKey, slots: [MissionSlot]) -> MissionRecord
    public static func collect(kind: String, day: DayKey, record: MissionRecord, ...) throws(MissionError) -> (MissionRecord, ResourceType, Int)
}
public struct MissionRecord: Codable, Equatable, Sendable {
    public var days: [String: [String: Flag]]    // DayKey string -> kind id -> {done, collected}
    // pruned to logRetentionDays
}
```

- `roll` filters the kind list (Reflection out when not available), then `SeededRandom(seed: "missions|\(day)")` shuffles it and takes three. The order is the tier order: first is easy, second medium, third hard.
- `reward = roundHalfUp(rule.rewardBase x tierMultiplier[tier] x multiplier(resource))`. At multiplier 1 this gives gold and food 25, 63, 150, wood 8, 20, 48, stone 3, 8, 18. A test pins this.
- `multiplier(resource)` is `workerMultiplier x connectedMultiplier x otherMultiplier` of the building breakdown for that resource **(confirm the call the building sheet uses to get `EarningEngine.Breakdown`)**. Resources with no producer give 1.
- `state`: `collected` if the record says so, else `done` if the record says done or `progress >= target`, else `active`. `settle` writes `done`, so a later fall in Health data does not undo it.

### 4.2 Health reads (App target)

`HealthDay` stays as it is. A new protocol keeps the new reads apart:

```swift
public protocol MissionHealthProviding: Sendable {
    func missionTotals(for day: DayKey) async throws -> MissionTotals
    /// True if any mindfulSession sample ends on or after `since`.
    func hasMindfulSamples(since: Date) async throws -> Bool
}
```

`HealthKitMissionProvider` (App, `Health/`) implements it:

- steps: `HKStatisticsQuery` on `.stepCount`, cumulative sum, for the day interval.
- run distance: an `HKSampleQuery` on `HKWorkoutType` with `HKQuery.predicateForWorkouts(with: .running)` and the day predicate, then `HKStatisticsQuery` on `.distanceWalkingRunning` with `HKQuery.predicateForObjects(from: workout)` per workout, summed. Not `HKWorkout.totalDistance`.
- strength minutes: `HKSampleQuery` on workouts for each type in `strengthWorkoutTypes`, summing `duration / 60`.
- mindful minutes: `HKSampleQuery` on `HKCategoryType(.mindfulSession)`, summing `endDate - startDate`.
- The typed-in switch (`typedInFilter` **[HOOK: OFF]**) drops samples with `HKMetadataKeyWasUserEntered` when on.

Authorization: add `HKCategoryType(.mindfulSession)` to the read set in `HealthKitService` (the set at `HealthKitService.swift:33`) so the **first-run** ask covers it (R3.14). No later ask. `UnavailableHealthProvider` gets a matching empty `MissionHealthProviding`.

Because a denied read looks like zero (research T03), `reflectionAvailable = try await hasMindfulSamples(since: now - 30 days)`. A thrown error counts as `true` (do not drop Reflection on a failed read).

### 4.3 AppLogic and screen

`MissionBoardModel` is refreshed at each sync and when the board opens. It calls `missionTotals(for: today)`, builds the slots, runs `settle`, saves the record if it changed, and exposes the three cards in R3.15. Collect calls `MissionEngine.collect`, adds the reward to the wallet, saves city and record. The empty state, the hours-left label, the "multipliers included" line and the Reflection note are plain strings from the model.

Delete: `CityViewModel` already calls `store.deleteFeature(featureId)` on delete (`CityViewModel.swift:529`). For `missionBoard` it instead rewrites the record to keep only today's flags (R3.12).

## 5. Dock

### 5.1 Placement and look (R5)

`BuildingDefinition` gets one optional field (decoded with `decodeIfPresent`, default `nil`):

```swift
public struct TerrainShare: Equatable, Codable, Sendable { public let terrain: Terrain; public let atLeast: Decimal }
public let terrainRequired: TerrainShare?
```

`Placement.checkTerrain` keeps its per-cell `allowedTerrain` check, then, when `terrainRequired` is set, counts the cells on that terrain and throws `.terrain` if `count < ceil(atLeast x cells.count)`. For the pier: `allowedTerrain: [.water, .plains]`, `terrainRequired: { water, 0.5 }`, so 3 of 6. Rotation changes only the cell list. The error already exists (`PlacementError.terrain`).

`game-data.json` gets the `dock` building (id `dock`, model `dock`, footprint 2x3, `unlockLevel` 3, `featureId` `dock`, cost 60 wood, 12 stone, 90 gold, `workerCapacity` 0). Its `art` block is the parts list from `art/layouts/dock.json`, copied the way the other buildings' `art` blocks are (**confirm** how `art/layouts/*.json` reach `game-data.json`: look for the script that does it before copying by hand).

**Map change (R5.5).** Edit the `terrain.rows` of `game-data.json` so water reaches the level 3 range. The rows are 18 characters. Using row indexes from 0, the suggested change makes rows 8 and 10 end in `~~~` at columns 15 to 17 and row 9 end in `~~~~` at columns 14 to 17. Then a 2x3 pier on rows 8 to 10, columns 14 to 15, has four water tiles. `TerrainMap.validateWater()` (R1a.2) must still pass. Add a Core test `DockPlacementTests`: with Hall level 3 grid bounds, at least one legal dock placement exists, and none exists with all-plains cells or with two water tiles.

**Look (R5.4).** `Render/TerrainLayer.swift` builds one ground tile per cell and draws water as a flat sunken box. Add:

```swift
/// Swaps these cells' ground for the water look and hides their detail. Passing [] restores the map.
func setWaterOverride(_ cells: Set<GridPosition>)
```

`Cell` already keeps `ground` and `detail` per cell, so the override swaps materials and shapes and restores them from the map. The scene calls it with the union of the footprints of every placed or being-placed `dock` (the placement ghost included), whenever buildings change. Xcode only; not verifiable headlessly.

### 5.2 Cities and partner seam (R6)

```swift
public struct EarnedAnswer: Equatable, Sendable { public let amount: Decimal; public let isFinal: Bool }
public protocol PartnerSource: Sendable {
    func cities() -> [CityRule]
    func earned(city: String, resource: ResourceType, from: Date, to: Date, calendar: Calendar) -> EarnedAnswer
}
public struct FakePartnerSource: PartnerSource { let data: GameData }
```

`FakePartnerSource.earned` loops the local days from `from` to `to`. For each day `d` it takes `dayTotal = ringBase x profile x multiplier x (1 + wobble x (2 x u - 1))`, where `u` is `SeededRandom(seed: "wobble|city|resource|d").unit()`. It multiplies by the fraction of the 06:00 to 22:00 window that falls inside `[from, to]` on that day. The sum is the answer. `isFinal` is always `true`. A pure function of its inputs, so it is the same on any phone.

### 5.3 Contracts (R7)

```swift
public struct Offer: Equatable, Codable, Sendable { public let need: ResourceType; public let offer: ResourceType; public let termIndex: Int }
public struct Contract: Equatable, Codable, Sendable {
    public let city: String; public let offer: Offer; public let signedAt: Date
    public var sent: [ResourceType: Decimal]     // running total of your earnings in the window
    public var hoursTerm: Int { ... }; public var endsAt: Date { ... }
}
public enum ContractEngine {
    /// Adds the events of one sync that fall in [signedAt, endsAt] to `sent`.
    public static func record(_ events: [EarnEvent], into contract: Contract) -> Contract
    /// nil while the term runs. Otherwise the settlement, or `.waiting` when the partner is pending.
    public static func settle(_ contract: Contract, now: Date, partner: PartnerSource, rules: DockRules, calendar: Calendar) -> Settlement?
}
public enum Settlement: Equatable, Sendable {
    case paid(resource: ResourceType, amount: Int, sent: Int, log: ContractLogEntry)
    case waiting
}
```

- `received = round(partner.earned(city, need, signedAt, endsAt) x share(termIndex))`, whole numbers, round half up.
- `sent` shown in the log is `round(sent[offer] x share)`: the city's share of what you earned (display only, R7.6).
- `settle` returns `nil` before `endsAt`. At or after `endsAt` it asks the partner. A non-final answer returns `.waiting`.
- A live "so far" figure for the screen uses `partner.earned(city, need, signedAt, min(now, endsAt))` and `contract.sent`, both x share.

### 5.4 Negotiation (R8)

```swift
public struct Negotiation: Equatable, Codable, Sendable, Identifiable {
    public let id: String                      // "me|<time>" or "<date>#<n>" for city offers
    public let city: String
    public var thread: [OfferMessage]          // by: .me or .city, offer, at
    public var turn: Turn                      // .city (waiting for a reply) or .me (waiting on you)
    public var replyDueAt: Date?               // for a fake reply
    public var expiresAt: Date?                // for an offer waiting on you
}
public protocol NegotiationSource: Sendable {
    /// What the city does with an offer you sent, and when.
    func reply(to offer: Offer, from city: String, sentAt: Date, rules: DockRules) -> NegotiationReply
}
public struct NegotiationReply: Equatable, Sendable { public let action: Action /* .accept only for the fake */; public let at: Date }
public struct FakeNegotiationSource: NegotiationSource { /* always .accept at sentAt + replyDelaySeconds */ }
```

The fake source always answers `.accept` at `sentAt + replyDelaySeconds`. A counter you send to a city's offer is treated the same. There is no decline, no counter and no reason on the fake side.

`OfferScheduler.due(on day: DayKey, rules:, now:) -> [ScheduledOffer]` uses `SeededRandom(seed: "offers|\(day)")`: the count in `offersPerDay`, then per offer a time inside the active hours, a city, a term, and the two resources (the city gives its strongest tradable resource and asks its weakest one). The id is `"<day>#<n>"`.

### 5.5 `DockService` (AppLogic)

`DockRecord` (saved as `dock`):

```swift
public struct DockRecord: Codable, Equatable, Sendable {
    public var contract: Contract?
    public var negotiations: [Negotiation]       // at most negotiationSlots
    public var handledOfferIds: Set<String>      // scheduled city offers already taken or skipped
    public var log: [ContractLogEntry]           // 7 days
}
```

`DockService.afterSync(report, now)` runs **after** `LiveSyncCoordinator.apply` (it gets `SyncReport.result.events`). In order:

1. **Record** the events into a running contract.
2. **Fake replies** that are due (`replyDueAt <= now`): an accepted negotiation becomes the contract with `signedAt = replyDueAt` and `sent` empty. All other negotiations are removed (R8.7). Events from the same sync are recorded only for time after `signedAt`.
3. **Settle** the contract if `endsAt <= now`. On `.paid`: add the amount to the wallet, append the log entry, clear the contract, queue a `contractEnded` notification. On `.waiting`: keep it and queue the notification once.
4. **Expire** negotiations whose `expiresAt <= now`.
5. **City offers**: for each day from the last handled day to today, take the due offers (`time <= now`) not in `handledOfferIds`. If there is no contract and a free slot, add the offer as a negotiation (`turn: .me`, `expiresAt = offerTime + offerExpiryHours`) and queue a `dockOffer` notification. Otherwise skip it. Add the id to `handledOfferIds` either way. Prune ids older than 7 days.
6. Save the record and the city once.

The same method runs on a short timer while the Dock screen is open, so the five-second reply shows at once. When the app is closed, the next sync handles it.

Overnight report: `OvernightReport.make` gets an optional list of `ContractLogEntry` that settled in the gap, and the daily summary view prints the line in R7.14. This is the only change to the report.

Deleting the Dock rewrites its record to empty (R7.16). A contract that was running pays nothing.

### 5.6 Notifications

Add `dockOffer` and `contractEnded` to `NotificationKind`. `NotificationLimiter` already counts per kind per day, so no logic changes. Add the text strings with the others. Permission is already asked once (MVP R16.8).

## 6. Screens (R9, R3.15)

Three SwiftUI views behind `FeatureRegistry`. `FeatureRegistry.registered` becomes `["missionBoard", "marketplace", "dock"]` and `BuildingSheetView` routes an `open` building with a registered feature to its view (R1.1; **confirm** where the sheet decides between stub and feature, near `SheetBodyKind.stub`). Each view is a slot layout built from the prototypes `docs/wayfinder/town-buildings/prototypes/05-mission-board.html` (variant A) and `08-dock-v2.html`. The Marketplace has no prototype: a resource pick, a stepper, a cost line, a Buy button, and the "Bought today" lines. Styling follows the existing Kenney UI skin (`Views/KenneyUI.swift`) without new choices.

## 7. Testing

All Core and AppLogic tests are deterministic and use `FixedClock` and fixed seeds.

- `SeededRandom`: pinned outputs for three seeds.
- `Marketplace`: cost for each resource at rate 5 (5, 17, 42 per unit rounded up for one unit), buy debits gold and credits the resource, short gold throws, gold cannot be bought.
- `MissionEngine`: the roll gives three different kinds, the same for the same day and different across days, Reflection never appears when unavailable, reward at multiplier 1 matches the table (round half up), multiplier scales the reward, `done` sticks when progress falls, `collect` works once, a new day starts fresh.
- Health provider: a fake `MissionHealthProviding` for AppLogic tests. The real HealthKit code is Xcode / device only.
- `Placement`: dock needs 3 of 6 water, rotation, plains for the rest, no other building on water, and at least one legal spot at the Hall level 3 grid (R5.5).
- `FakePartnerSource`: wobble stays within 0.8 to 1.2, a window outside 06:00 to 22:00 earns 0, a 24 hour window starting at 15:00 sums two partial days, a same-seed rerun is identical.
- `ContractEngine`: only events inside the window count, a late sample with an old time still counts when synced after the end, settlement pays `round(earned x share)`, pending holds the payout, cancel pays nothing.
- `DockService`: a sent offer is accepted after the delay and voids the others, slots cap at three (none sent, none received), an offer expires after 24 hours, incoming offers only arrive with no contract, the same seeded offers on a second run, a catch-up across several days.
- `GameData.validate()` cases from R12.
- Persistence: each record round-trips, `deleteFeature` erases it, the mission record keeps today's flags after a board delete.

## 8. Risks and open points

- **Wallet is not in the timed log.** Mission, market and contract credits change the wallet directly. If a later change rebuilds the wallet from the log, these credits would be lost. Today it does not.
- **Reflection needs data.** Someone who allows access but has never done a Breathe session sees no Reflection until their first one (R3.13).
- **Phone clock.** A contract term can be cut short by moving the clock (R7.15).
- **Water look.** The override is Xcode-only. Its look on a moving dock ghost is unproven.
- **Map edit.** Widening the water changes the first layout. The terrain cluster tests must still pass.
- **Multiplier call.** The exact API to read a resource's multipliers is marked **(confirm)** in section 4.1.
- **`art` block source.** How the pier's parts get into `game-data.json` is marked **(confirm)** in section 5.1.
