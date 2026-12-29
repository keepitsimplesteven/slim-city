# Design: Terrain and roads

Read `requirements.md` first. Rule numbers are `R<n>` from it. File paths are under `SlimCityCore/Sources/SlimCityCore/` unless stated. Code facts below were read on `origin/prototype` at `9fa4730` (after PR #35). The owner's `feat/workers-only-build` work changes construction code at the same time, so rebase on it before touching `Game/ConstructionEngine.swift`.

## 1. Approach

Terrain and connection are **derived from the city state and the data file**. Nothing new is stored in `CityState`. That is why they ride the existing timed log for free (R7.3): `StateLog.state(afterEntries:)` already rebuilds the city at any past time, and positions are part of that state.

```
CityState (positions, status) + GameData.terrain
        |
        v
CityLayout.make(state, data)            // once per state
   - matchingTiles[UUID] -> Int         // R3
   - connected: Set<UUID>               // R5
        |
        v
EffectsEngine (adds, multipliers)       // R3, R6, R7
        |
        v
EarningEngine.breakdown / apply         // R7, R8
```

## 2. New and changed Core types

All in `SlimCityCore`, Foundation only (project rule). Every change below is an addition unless marked.

### 2.1 Terrain (R1, R2)

```swift
public enum Terrain: String, Codable, Sendable, CaseIterable {
    case plains, woods, mountains, fields, water
}

public struct TerrainRules: Equatable, Codable, Sendable {
    /// Square rows of letters, as many as the grid side at the top Hall level (18), as in the data file.
    public let rows: [String]
    /// "P" -> plains, "W" -> woods, "M" -> mountains, "F" -> fields, "~" -> water.
    public let legend: [String: Terrain]
}

public struct TerrainMap: Equatable, Sendable {
    public func terrain(at cell: GridPosition) -> Terrain?   // nil outside the map
    public func tiles(under cells: [GridPosition]) -> [Terrain?]
}
```

- `GameData` gains `terrain: TerrainRules` and a computed `terrainMap`.
- Cell `(column, row)` maps to `rows[row + 9][column + 9]`. Cells run `-9...8`, matching `Grid.bounds` at Hall level 5 (`side = start + 2 x growth x (L - 1) = 10 + 8 = 18`). `grid.start` in the data file changes from 8 to 10. Any existing test that assumes an 8x8 start grid is updated to read the value from data. The first data row is the lowest row number, so the file reads like the grid on screen (row increasing downward). Check this against `GridPosition` and the renderer in task 1.1 and write the answer in the decisions log. Do not guess.
- `BuildingDefinition` gains `allowedTerrain: [Terrain]` (decode default `[.plains]`), `terrainBonus: TerrainBonus?`, `connectedEffects: [Effect]` (default empty) and `instantBuild: Bool` (default false).

```swift
public struct TerrainBonus: Equatable, Codable, Sendable, Hashable {
    public let terrain: Terrain
    public let target: String      // a resource id
    public let perTile: Decimal
}
```

### 2.2 Placement (R2)

- `PlacementError` gains `case terrain`. This is the one new case.
- In `Game/Placement.swift`, `check(...)` gets one more guard after `outOfBounds` and before the overlap loop: every cell of `cells` has a terrain in `definition.allowedTerrain`, else `throw .terrain`. It runs for new placements, moves and rotations, because those already share `check`.
- Upgrades are unchanged.
- Existing check order is kept so current tests still see the same first error.

### 2.3 Layout: tile counts and connection (R3, R5)

```swift
public struct CityLayout: Equatable, Sendable {
    public let matchingTiles: [UUID: Int]
    public let connected: Set<UUID>
    public static let empty = CityLayout(matchingTiles: [:], connected: [])
    public static func make(_ state: CityState, data: GameData) -> CityLayout
}
```

`make`:

1. Cells of every `open` building form the **road tiles** set. Use `Grid.cells(footprint, anchor, rotation)`.
2. Find the root: the building whose `definitionID == data.connection.root` and status is `open`. If none, `connected` is empty.
3. Flood fill over road tiles from the root's cells, moving to the four edge neighbors. Collect the visited cells.
4. A building is connected when any of its cells is in the visited set. All its cells are joined to each other, so one cell is enough. A `scaffold` building is never connected, since its cells are not road tiles.
5. `matchingTiles[id]` is, for every building with a `terrainBonus`, the number of its cells where `terrainMap.terrain(at:) == bonus.terrain`.

Cost: one pass over buildings and cells, a flood fill over at most 324 cells. `EarningEngine.apply` already caches by log entry count (`rates[count]`), so `CityLayout` is built once per distinct state, in the same place.

### 2.4 Effects (R3, R6, R7)

`Game/EffectsEngine.swift` today builds `applied(target:in:catalog:)` from every open building's effects. Change:

- Every public function (`adds`, `multiplier`, `multiplierParts`, `total`, `capacity`) gains a **required** `layout: CityLayout` parameter. It is required on purpose. A missed call site then fails to compile, so nothing silently ignores terrain or connection. The callers today are `Earning/EarningEngine.swift` (four sites), `Earning/FoodService.swift`, `Game/People.swift`, `Game/ConstructionEngine.swift`, `SlimCity/ViewModel/PresentationModels.swift`, `SlimCity/Views/BuildingSheetView.swift` and 20 test references. The compiler finds them all. Do not add a default value.
- Inside `applied`, for each open building:
  - Terrain add: if `def.terrainBonus` has `target == requested target` and `matchingTiles[id]` is above 0, append `Effect(kind: .add, target:, amount: perTile x tiles)` with source `.terrain`.
  - Connected effects: if `layout.connected.contains(id)`, append each effect in `def.connectedEffects` with source `.connected`.
- `applied` returns a source tag next to each effect: `.base`, `.terrain` or `.connected`. `multiplierParts` returns three parts, `(perPerson, connected, other)`, and their product still equals `multiplier`. The adds split into `(base adds, terrain adds)` the same way through a new `addParts`.
- Connected effects with `scope: .neighbors` stay unevaluated, as today.
- `Effect` itself is unchanged.

### 2.5 Earning (R7)

In `Earning/EarningEngine.swift`:

- `Breakdown` gains `terrainBonus: Decimal` (the part of `buildingBonus` from terrain) and `connectedMultiplier: Decimal` (1 when none). `total` becomes `(base + buildingBonus) x workerMultiplier x connectedMultiplier x otherMultiplier`.
- It also carries a small `connection` summary for the popover (R8.1 and R8.2): `connectedCount`, `producerCount` and `firstUnconnected: (definitionID, multiplier)?`, counted over open buildings that have a connected effect on this resource.
- `breakdown(_:in:data:)` builds the layout and passes it down. `apply(...)`, in the `rate(type, at:)` closure, builds `CityLayout` from the same `log.state(afterEntries:)` it already uses, so past parts of a workout are priced with the layout of that time. No other change to `apply`.

### 2.6 Roads (R4)

A road is a building in data with `instantBuild: true`, `footprint 1x1`, `baseCost {wood: 3}`, `costGrowth 1.1`, `unlockLevel 2`, no effects. Behavior:

- `ConstructionEngine.place`: when `def.instantBuild`, behave as `.instant` for this building only, and create it with `status: .open`, `costPaid: cost`, `scaffold: nil`. The stockpile pays the cost. The existing `.instant` path (a debug mode that makes the building `ready`) is not reused as is, because a road needs no tap to open.
- `Placement.check`: for an `instantBuild` definition the funding check is `wallet.canAfford(cost)`, whatever the mode, and it does not count against `maxOpenScaffolds`.
- Delete, move and rotate use the existing paths. Refund is `costPaid`. Pricing is unchanged, so the next road costs one step less after a delete.
- "Stay in placement mode" (R4.5) is app behavior (section 4).

### 2.7 Finished buildings open on their own (R11)

- In `Game/ConstructionEngine.swift`, a new building whose bars fill goes straight to `open`. `markReady` and `open(_:in:)` are replaced for new buildings by one step that applies `.ready` and `.opened` at the same moment, so the timed log stays complete. Keep `BuildingStatus.ready` in the enum only for the upgrade path, which this spec does not change.
- `place(..., ready: true)` (the free Hall start) creates the Hall with status `.open`.
- In `.instant` mode the building is placed `.open`.
- `game-data.json`: remove the `ready` badge and the `firstReady` hint, or point them at nothing, and set `onboarding.hallStatus` to `"open"`. The hint text "Tap the ! to cut the ribbon" is gone. The first-run script (MVP T16) must still read well. Check it and log any wording that needs the owner.
- This touches the same construction code as `feat/workers-only-build`, so cut it after that branch merges (section 7).

### 2.8 Data (R9, R10)

New and changed parts of `game-data.json`:

```json
"grid": { "start": 10, "growthPerLevel": 1 },
"terrain": { "legend": {"P":"plains","W":"woods","M":"mountains","F":"fields","~":"water"}, "rows": ["...18 rows of 18 letters..."] },
"connection": { "root": "hall" },
"hooks": { "boosters": { "on": false, "note": "Reserved for buildings that boost nearby buildings. No screens." } }
```

Per building (only where it differs from the default):

| Building | Added fields |
|---|---|
| farm | `allowedTerrain ["plains","fields"]`, `terrainBonus {fields, food, 2}`, `connectedEffects [multiply food 1.5]`, remove the flat `add food 10` |
| mill | `allowedTerrain ["plains","woods"]`, `terrainBonus {woods, wood, 1}`, `connectedEffects [multiply wood 1.5]`, remove the flat `add wood 3` |
| quarry | `allowedTerrain ["plains","mountains"]`, `terrainBonus {mountains, stone, 0.5}`, `connectedEffects [multiply stone 1.5]`, remove the flat `add stone 1.5` |
| bank | `connectedEffects [multiply gold 1.5]` (its flat add stays) |
| Terrain letters | add `~` water. The first layout has water outside the start grid, in one body that touches the map edge. No building lists water. |
| road (new) | footprint 1x1, plains, `baseCost {wood: 3}`, `costGrowth 1.1`, `unlockLevel 2`, `instantBuild true`, no effects, no art stages beyond one placeholder part |

- `schemaVersion` goes up by one.
- `BuildingCatalog.default` ids gain `road`. This is an addition to a frozen list and is allowed here.
- The `neighbors` scope and `neighborBonuses` hook are untouched.
- Add the road to the Hall level 2 unlock list through `unlockLevel`.
- `GameData.validate()` gets the checks in R9.1. `GameDataError` gains the cases it needs.

The economy sim in `docs/wayfinder/prototypes/11-economy/` still shows the old flat adds. Update its numbers in the verify slice (task 7.2), not before.

## 3. Persistence

None. Terrain, layout and connection are not stored. Only `schemaVersion` changes, so `wipeIfSchemaChanged(expected:)` clears old saves (see the Introduction of `requirements.md`). `StateChange` is unchanged. A road is an ordinary `.placed` change with status `open`, so the log and its 7-day retention need no change.

## 4. App layer (`SlimCity/`, `SlimCityAppLogic/`)

### 4.1 App logic (testable headlessly)

- `PresentationModels.swift`, the resource stats (PR #35, lines 38 to 41): build the lines in this order, each hidden when it does not apply:
  1. `"<goal> gives <total> <name>."`
  2. `"<base> base + <buildingBonus> building bonus"`, plus ` (<terrainBonus> from terrain)` when `terrainBonus > 0`.
  3. `"x <workerMultiplier> worker bonus"`
  4. `"x <connectedMultiplier> connected bonus (<n> of <m> <Plural> connected)"` when `connectedMultiplier != 1` or `connection.producerCount > 0`. This is the clear place the owner asked for (R8.1).
  5. `"Not connected: <Building> (x<m> <Resource>)"` when `connection.firstUnconnected` exists (R8.2).
  6. `"x <otherMultiplier> other bonus"` when not 1.
  `CityViewModel.swift` line 260 already passes `EarningEngine.breakdown`, so it needs no new plumbing beyond the new `Breakdown` fields.
- A `BuildingCardModel` gets `isConnected: Bool?` (nil when the building has no connected effects) and `terrainLine: String?` (`"4 of 9 tiles on fields"`, nil without `terrainBonus`).
- The placement preview model gets `illegalTerrainCells: [GridPosition]` and `matchingTiles: Int?`, from `Placement.check` and `CityLayout`. A `.terrain` error maps to the same red state as overlap, with its own reason text slot.
- The view model keeps placement mode on after a successful placement of an `instantBuild` building (R4.5).
- A `connected` entry is added to the badge slot list. It shows only for buildings that have connected effects. The owner is revisiting badge clutter.

### 4.2 Views (Xcode only, not verifiable headlessly)

- `Views/HeaderView.swift` popovers: render the new lines from 4.1. The earlier fix (`b4e8f4c`, "header popovers show every line") means every line already shows, so no layout change is expected.
- The 3D scene (`CitySceneView`): draw terrain tiles under the grid, the whole 18x18, and an edge marker where the Hall grid ends. These need art the owner has not chosen. Build **slots**: a `TerrainLayer` that takes a tile-to-material mapping with flat placeholder colors, and an `EdgeMarker` slot. Say in the report that the look is a placeholder. Do not style it.
- The RealityKit look-at camera stays as it is.

## 5. Tests

- **Terrain map**: lookup at the corners (-9,-9), (8,8) and the center; nil outside; rows that do not match the top-level grid side fail `validate()`. **Water:** two separate pools fail; one pool touching the edge passes; one pool not touching the edge fails; a map with no water passes. **Clusters:** the first layout has no lone woods, mountains or fields tile.
- **Placement**: House on one woods tile throws `.terrain`; Lumber mill on mixed plains and woods passes; Lumber mill touching a mountain throws; Farm on plains passes; a move onto bad terrain throws; Hall and road on non-plains throw.
- **Terrain add**: Farm fully on fields gives +18; on 4 of 9 fields tiles gives +8; on plains gives 0 and is legal; a `scaffold` Farm adds 0.
- **Connection**: a Farm touching the Hall is connected; two buildings with a one-tile gap are not; a road in the gap connects them; a diagonal touch does not; a `scaffold` building in the chain breaks it; a finished building in the chain keeps it; no Hall (or a scaffold Hall) means nothing is connected; a building that finishes joins the chain with no tap; deleting the bridging road disconnects.
- **Connected effects**: two connected Farms give `x 1.5 x 1.5`; the owner's formula `(30 + 3 + 4) x 1.1^w x 1.5 x 1.5` as a test (use a worker count that makes the 1.1 factor exact); an unconnected Farm gives 1.0; Bank gold doubles-up the same way.
- **Timed log**: a Farm moved onto fields after a workout began does not change that workout's pay (replay with `FixedClock`); a road placed later does not connect an earlier part.
- **Roads**: placing pays the stockpile at once and the road is `open`; not enough wood throws `.notEnoughResources`; it works with `.timed` mode and does not count as an open scaffold; price follows 3 x 1.1^copies; delete refunds `costPaid` and lowers the next price.
- **Data**: the real `game-data.json` decodes and validates; old-style building JSON without the new fields still decodes; the start 10x10 holds the shapes in R1.5 (test it by placing one of each building there).
- **Breakdown and text**: `Breakdown.total` equals `dailyTotal`; the popover lines for 0, 1 and all connected; the "Not connected" line names the first unconnected producer.

## 6. Decisions to log, not ask

Record each in `docs/prototype/implementation-decisions.md` under `Terrain and roads`:

- Row order of the terrain rows against `GridPosition` (section 2.1).
- The exact first terrain layout.
- Wording of the popover lines if the defaults in R8 change.
- How `firstUnconnected` is ordered (default: placement order).

## 7. Risks

- **Merge conflict with the owner's construction work.** `ConstructionEngine.place` and `Placement.checkFunding` are also touched by `feat/workers-only-build`. Cut the road slice after that branch merges.
- **Compounding is strong.** Three connected Farms give x3.375 on food. The numbers are in data so the owner can lower them. A play test pass is owed before this ships (task 7.3).
- **A required `layout` parameter** touches many call sites in one slice. That is intended. Keep the slice free of other changes so the diff reads.
- **Terrain look and the 3D scene** need art the owner has not chosen, so the scene work is slots only and is not verified headlessly.
