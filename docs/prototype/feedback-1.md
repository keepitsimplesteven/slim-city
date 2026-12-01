# Feedback 1 report

Branch: `proto/6-feedback-1` (from `proto/5-art-wrapup`). Nothing pushed. Choices are logged in `implementation-decisions.md` under "Feedback 1".

## Per item

| # | Item | Status | Commits |
|---|------|--------|---------|
| 1 | Default workers 2 | Done (data) | 5a0a850, b60c574 |
| 2 | Resource names in popovers | Done | 919bca9, 49bfc18, a7d75f5 |
| 3 | Resource icons | Done, with a substitute pack | 919bca9, 132c5c1, a7d75f5 |
| 4 | Upgrade names and unlocks | Done | 919bca9, 49bfc18, a7d75f5 |
| 5 | Daily summary + ring info in popover | Done | 49bfc18, a7d75f5 |
| 6 | "Daily limit reached" bug | Done, test first | 5023921 |
| 7 | Background delivery + stale note | Done, wake unverified | 0f7995a, 86581a6, 49bfc18, a7d75f5 |

1. The Hall's `constructionWorkers` effect is 2 in `game-data.json` (was 1). Both people (base 1 + Hall 1) can now build at once. The non-default `scaffold` Hall start still auto-assigns 1.
2. `resources.<id>.displayName` in data. The popover reads "Wood: 12 collected today, 66% remaining" plus the ring line. The collected modal uses the names too.
3. The Kenney UI Pack was not in the repo and kenney.nl returned 403. The old UI Pack (CC0 mirror) has no resource icons. Used Kenney **Board Game Icons 1.1** (CC0): food = wheat, wood = wood, stone = iron ore (no rock icon), gold = dollar. Icon names are `resources.<id>.icon`. License copy: `docs/prototype/kenney-board-game-icons-LICENSE.txt`. Owner call: stone is an ore icon, not a rock.
4. `UpgradeNode.displayName` in data ("Village Hall Lv 2"). The upgrade menu shows effects, "Unlocks: ..." (from `unlockLevel`), "Build area: N x N (now M x M)" (from `grid`) and "Needs: ...".
5. New "Daily summary" footer button and sheet: ring, resource, percent of daily max, collected today. The resource popover has the same ring line. Steps is shown as a fourth source, since gold uses it.
6. See below.
7. Fixes in the background path and a stale note (data: `hud.staleSyncMinutes` 180, `hud.staleNote`). See below.

## Item 6: root cause

`EarningEngine.apply` set `capReached` whenever a reading's `total / goal` was at or above the cap, for any reading in the input. The input holds up to 7 catch-up days. So one earlier day at 150% or more marked that resource as at the daily max on today's sync, and again on every sync after. The header used today's paid progress and was right. The collected modal used `SyncResult.capReached` and was wrong. Amounts were right because pay is computed per day.

Failing test first: `EarningEngineTests.capOnlyToday` (a capped yesterday plus a 50% today marked the resource as capped). Fix: only readings for the newest day in the input set `capReached`.

Not checked against the owner's real Health data. It matches the symptom (every resource, most returns) only if some ring hit 150% on a day inside the 7-day window. Check on the phone.

## Item 7: what was found

Background delivery was set up (entitlement, hourly delivery, observer queries) but had gaps:
- Observers were registered only from a view's `.task`, so a background launch with no window registered none. Now built in `App.init`.
- The observer told Health the wake was handled before the sync ran. Now it waits for the sync.
- One failing type stopped the rest, and a failed start (not authorized yet) never retried. Both fixed.
- `appIsActive` started true, which blocked notifications on a wake. Now false until foreground.

iOS decides when to wake the app (hourly at best, often less). The stale note covers the rest.

## Tests

| Package | Before | After |
|---------|--------|-------|
| SlimCityCore | 190 | 191 pass |
| SlimCityPersistence | 22 | 22 pass |
| SlimCityAppLogic | 135 | 140 pass |

Existing tests changed for the new cap: `PeopleTests`, `EffectsEngineTests`, `AppLogicTests.workers`, and the popover text tests in `UISlotsTests`.

## Verified and not verified

- iOS Simulator Debug build (generic, no signing): BUILD SUCCEEDED.
- Device deploy, one try: failed at the build step with `No Accounts` and `No profiles for 'com.stevenalberspersonalteam.SlimCity'`. Xcode is signed out. Not retried, signing untouched. Install and launch did not run.
- Not verified: how the icons, daily summary sheet, upgrade menu and stale note look (no device or simulator run); background wake on a real phone; the item 6 fix against real Health data; icon tint and size.

## Left alone

`docs/prototype/construction-model-overview.md` (other worker) and `docs/prototype/deploy-latest.md` are untracked and not committed. The construction-model change is not implemented.
