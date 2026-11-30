# Slim City — Project Constraints (always apply)

These rules apply to all work on this repo. They exist because agents have
previously tripped over them. Follow them unless a task explicitly overrides.

## Architecture boundaries (do not cross)
- `SlimCityCore/` is a PURE Swift package: NO imports of UIKit, SwiftUI,
  RealityKit, SceneKit, HealthKit, WatchConnectivity, UserNotifications or
  SwiftData. Foundation only. Domain logic and the data file only.
- `SlimCityPersistence/` depends on SlimCityCore and owns all SwiftData code.
  The dependency is one-way: core never imports persistence.
- Do NOT change the public APIs of SlimCityCore or SlimCityPersistence without
  an explicit task to do so — the app targets and tests build against them.
- Rendering (RealityKit), HealthKit, UserNotifications and WatchConnectivity
  live in the app targets under `SlimCity/`, never in the packages.
- Every tunable number lives in `SlimCityCore/Sources/SlimCityCore/Resources/game-data.json`
  (buildings, costs, effects, upgrades, caps, rates, hints, badges, the first-run
  script, art stages, hooks). Change data, not code, when you can.

## Frozen public API (build against these; don't redefine)
SlimCityCore:
- Resources: `ResourceType` (`food`, `wood`, `stone`, `gold`), `ResourceBundle`
  (four `Decimal` amounts; `display(_:)` truncates).
- Data: `GameData` (`load()`, `decode(_:)`, `validate()`), `GameDataError`,
  `BuildingCatalog.default` (ids: `hall`, `house`, `farm`, `mill`, `quarry`,
  `carpenter`, `board`, `market`, `bank`, `records`), `BuildingDefinition`
  (keeps `modelName`; no `production`, no `score`), `UpgradeNode`, `Effect`,
  `Footprint`, `BuildingArt`.
- State: `CityState`, `PlacedBuilding`, `Scaffold`, `StateChange`, `TimedChange`,
  `CityState.apply(_:)` (the only way structure changes), `StateLog`,
  `StateLogStore`, `InMemoryStateLogStore`.
- Rules and engines: `EffectsEngine`, `Grid`, `GridBounds`, `GridPosition`,
  `Placement`, `Pricing`, `PlacementError` (extended: locked, resources, bounds,
  overlap, one Hall, needs buildings, upgrade in progress, workers), `People`,
  `ConstructionEngine`, `EarningEngine` (`SyncInput`, `SourceReading`,
  `SyncResult`), `PaidProgress`, `Days`, `RealLifeWork`, `FoodService`,
  `BadgeEvaluator`, `HintEngine`, `HintState`, `OnboardingState`, `Onboarding`.
- Time: `Clock`, `SystemClock`, `FixedClock`, `DayKey`.
- Removed, do not bring back: `HealthMetrics`, `Economy`, `EconomyRates`,
  `GameState`, `DailyLedgerEntry`, `LedgerService`, `ClaimResult`,
  `AntiCheatPolicy` (its job is the `typedInFilter` hook in the data file).

SlimCityPersistence:
- `PersistenceController(inMemory:)`, which conforms to `StateLogStore`:
  `saveCity`/`loadCity` (`CitySnapshot`), `appendLog`/`logEntries`/`pruneLog`,
  `savePaid`/`loadPaid`, `saveFeature`/`loadFeature`/`deleteFeature`,
  `markHintSeen`/`seenHints`/`clearSeenHints`, `showTips`/`setShowTips`,
  `hintState`, `wipeIfSchemaChanged(expected:)`, `deleteAll`. CloudKit sync is OFF.
- Removed: `saveGameState`, `loadGameState`, `upsertLedgerEntry`,
  `loadLedgerEntries`, `GameSnapshot`, `StoredLedgerEntry`.

## Build & test environment
- Swift 6.4 / Xcode 27.1, iOS 17+ / watchOS 10+. Swift 6 concurrency is on:
  default-argument values evaluate in a NONISOLATED context, so don't put a
  `@MainActor` initializer call as a default argument.
- Package tests: run via `SlimCityCore/scripts/test.sh`,
  `SlimCityPersistence/scripts/test.sh` and `SlimCityAppLogic/scripts/test.sh`.
  Each redirects SwiftPM caches to a workspace-local `.swiftpm-home` and passes
  `--disable-sandbox`; the default SwiftPM sandbox path is not writable here.
- `SlimCityAppLogic` compiles the pure app-layer files by symlink so they can be
  tested headlessly. It is not part of the shipping app.
- App targets (RealityKit/HealthKit/watch) require Xcode + a simulator; they can't
  be verified with `swift build` alone. If a step can't be verified headlessly,
  SAY SO — do not claim a successful build you didn't run.
- Building art: `scripts/gen_layouts.py` writes `art/layouts/*.json`;
  `scripts/build_building.py <id> --install --update-data` builds the USDZ with
  `stage1`..`stage4` nodes (Kenney pieces, CC0, in the git-ignored `Assets/`;
  set `KENNEY_PACK` if it lives elsewhere).
- Ignore build artifacts: `.build-sim/`, `.swiftpm-home/`, `sim-screenshot*.png`.

## Current project state — do NOT "fix" these
- The watch app is intentionally DECOUPLED from the iOS app (embed phase +
  target dependency removed) so the iOS app builds without an Apple Developer
  team. DO NOT re-add the watch embed/dependency. Watch code itself is fine and
  builds standalone. The watch relay keeps its own copy of the old ledger types
  (`LegacyLedgerTypes.swift`) and is not wired to the new sync.
- `CitySceneView` is UIKit-only by design; macOS falls back to a placeholder.
  Don't treat the macOS gray screen as a bug.
- The app renders with RealityKit (not SceneKit). The isometric camera is
  aimed with a look-at (`Entity.look(at:from:relativeTo:)`) at the focus point
  from a fixed offset; panning moves the focus. Keep the look-at approach;
  don't hand-set the camera orientation.
- Switched-off hooks (food penalty, neighbor bonuses, typed-in filter, ring
  overflow, alternative fill rules, minimal payout form) are `false` in the data
  file on purpose. They have no screens.
- Slots and behavior only in the UI. The owner decides the look and feel by
  hand, so don't add styling, theming or art direction unasked.

## Conventions
- Small, reviewable commits per logical change.
- Don't commit directly to `main`; use a feature branch.
- Match existing code style; prefer the patterns already in the file you edit.

## Device deploy (after every feature or bug fix)
- After finishing a feature or bug fix, and after its commits are written, run
  `scripts/deploy-device.sh` to build, install, and launch on the paired iPhone.
  The script holds the sandbox workaround flags; do not re-derive them.
- Run it only after the headless package tests pass. Skip it for docs-only or
  TODO-only changes.
- Report the real result. If the build, install, or launch fails (phone locked,
  not paired, signing), say so and show the failing step. Never claim a deploy
  that did not finish.
- Never edit signing settings, the bundle ID, or the watch embed to make it pass.
