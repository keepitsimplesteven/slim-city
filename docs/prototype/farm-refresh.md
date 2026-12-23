# Farm walls and refresh icon

Branch `proto/9-farm-refresh`, cut from `proto/8-debug-feed`. Local only.

## 1. Farm fence not aligned

**Root cause.** In `scripts/gen_layouts.py` the fence was placed as if each piece's origin were the middle of the rail. A Kenney fence is a one-tile slab on the +x edge of the piece (x 0.425 to 0.5), the same as the walls. Two errors followed:

- Along the edge, tile centers were `-1 + k + 0.5` (-0.5, 0.5, 1.5). They should be -1, 0, 1. Every section was 0.5 off, so sections did not meet at corners.
- Across the edge, the slab offset was ignored. North and east rails landed at about 1.9 (outside the 3x3 footprint). West and south rails landed at about 1.0 (on the barn walls).

`art.buildingScale` (0.9) is not the cause. The scale pivots at the ground at the model center.

**Fix.** Fence origin = rail position minus the slab offset, turned per side like the walls. Rails sit 1.45 from center, one per tile. Files:

- `scripts/gen_layouts.py` (constants `FENCE_EDGE`, `FENCE_OFFSET`)
- `art/layouts/farm.json` (regenerated; other layouts unchanged)
- `SlimCity/SlimCity/Models/farm.usdz` (rebuilt with `build_building.py farm --usdz --install`)

**Check.** `scripts/check_layouts.py` (needs the Kenney pack: `KENNEY_PACK=<folder>`). It fails when a base, pole, wall, roof or fence part is outside its footprint, or a fence rail is off the edge ring or off its tile. Before the fix it printed failures for all 12 farm fence parts. After: `layouts ok`.

**Other buildings.** House, hall, mill and quarry structure parts pass. Decor hangs past the footprint (reported, not changed): hall banners, mill watermill, quarry rocks (up to 0.27).

## 2. Refresh icon

**What iOS allows.**

- HealthKit has no call that makes Health pull from the Apple Watch. The watch pushes to the phone on its own schedule.
- `HKObserverQuery` and background delivery are already used. They tell us when new data arrives. They do not ask for it.
- `HKStatisticsCollectionQuery` and sample queries read what the phone's Health database holds now. They do not ask the watch.
- `recalibrateEstimates` is for estimate models, not this.
- A WatchConnectivity message could wake our watch app, but our app cannot make the watch's Health send data to the phone. The watch app also stays decoupled from the iOS app (no embed or dependency re-added).

**What the tap does now.**

- Waits for a sync already running, then runs a full read of the catch-up window. The spinner shows meanwhile. Then the age popover opens.
- The stale note (existing text from `game-data.json`) now follows the newest Health sample, not the last read. Before, the note could never show while the app was open.

**What the tap does not do.**

- It cannot force the watch to push data. If the newest sample is old, the tap shows the stale note and nothing more. The player still has to open the Health app or let the watch sync.

**Files.** `AppContainer.swift` (`forceSyncNow`), `CityViewModel.swift` (`refreshNow`, `isRefreshing`, `newestSampleAt`, `syncNote`), `LiveSyncCoordinator.swift` (`SyncReport.newestSampleAt`), `PresentationModels.swift` (`SyncAge.isDataStale`), `HeaderView.swift`.

## Tests

Run with each package's `scripts/test.sh`.

| Suite | Result |
|---|---|
| SlimCityCore | 254 passed |
| SlimCityPersistence | 30 passed |
| SlimCityAppLogic | 168 passed (4 new: data stale rule, stale note from sample, refreshNow, newest sample in sync) |
| `scripts/check_layouts.py` | `layouts ok` |

One existing test (`stale data shows the note`) now passes a recent sample, because a read with no samples counts as stale.

Also run: iOS Simulator Debug build (`BUILD SUCCEEDED`), and `scripts/deploy-device.sh` (build, install and launch on the phone all reported success).

## Not verified

- No before/after screenshot of the farm. I did not place a farm in the simulator. Check by eye on the phone.
- The spinner, popover and stale note on the real phone, and HealthKit behaviour with real watch data.
- Rail look at the corners (gap or overlap of 0.05) is from geometry only.

## Push

```
git push -u origin proto/9-farm-refresh
gh pr create --base proto/8-debug-feed --title "fix(art): farm fence alignment and refresh-icon Health read"
```
