# Terrain and roads, slice d: roads and automatic opening

Branch `terrain/d-roads`, cut from `terrain/c-layout-effects`. Tasks 4.0 to 4.2 of `.kiro/specs/terrain-and-roads/tasks.md`.

## What changed

- **Finished buildings open on their own (R11).** A new building whose bars fill goes straight to `open`. There is no `ready` state and no tap. The Hall placed at the start is `open`. The debug `.instant` mode places an `open` building too. Upgrades are unchanged.
- **Roads (R4).** A building with `instantBuild` (the road) pays the stockpile at placement and is `open` at once, in `.timed` mode too. It has no scaffold, so it does not count toward the scaffold cap and the cap does not block it. Price, refund and move use the existing rules.
- Data: `hallStatus` is `open`, and the `firstReady` hint text was rewritten.

## Tests

| Package | Result |
|---|---|
| SlimCityCore | 314 pass (304 before, 10 new in `RoadTests`) |
| SlimCityPersistence | 30 pass |
| SlimCityAppLogic | 169 pass |

New tests: a road is paid and open at once; it ignores the scaffold cap; it is refused without wood and before Hall level 2; the 10th road costs about 7.07 and the 20th about 18.35; delete refunds `costPaid` and lowers the next price; a road moves free; a finished building works with 0 workers; an upgrade still waits for the tap.

Changed tests: every test that expected `ready` for a new building or called `open` on one now expects `open`. The conservation test counts `costPaid` of finished buildings as held. A new game starts with 2 people (see decision 21).

## Not verified

- The app target (Xcode) build and any simulator or device run.
- The "!" tap-to-open action, its badge and the finished-build notification wording are still in the app layer and views. Slices e and f remove them.
