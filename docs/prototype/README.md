# Slim City prototype: five stacked branches

A prototype build of the MVP spec (`.kiro/specs/slim-city-mvp/`). Nothing here was pushed. Five branches, each cut from the one before. The owner pushes and opens the PRs.

Worktree: `/Users/stevenalbers/projects/kiro-workspace/slim-city-proto` (a git worktree of the main checkout, so `git push` there pushes the same repo).

## Order

Base: `origin/main` at `10ab525`. The local branch `prototype` points at the same commit and holds no extra work (the spec and wayfinder docs were already on main, PR #13).

| # | Branch | Report | What it holds |
|---|---|---|---|
| 1 | `proto/1-core-model` | [stack-1.md](stack-1.md) | Four resources on `Decimal`, `game-data.json`, catalog, loader, effects, grid, `CityState`. Old once-per-day code removed |
| 2 | `proto/2-engines-persistence` | [stack-2.md](stack-2.md) | Placement, construction, people, state log, earning, days, food, badges, hints, onboarding. New SwiftData persistence |
| 3 | `proto/3-sync-app-core` | [stack-3.md](stack-3.md) | HealthKit reads, live sync, notifications, router, view model. App builds again |
| 4 | `proto/4-ui-slots` | [stack-4.md](stack-4.md) | Header, popovers, modal, carousel, sheet, badges, hints, Settings, first run |
| 5 | `proto/5-art-wrapup` | [stack-5.md](stack-5.md) | Staged USDZ models, stage renderer, parts limit, stress scene, steering file, hooks check |

Every choice the spec left open is in [implementation-decisions.md](implementation-decisions.md). The end of that file lists the calls to review first.

Stacks 1 and 2 leave the app target not building (it uses removed API). Stack 3 is the first one where the app builds. This is the plan in `.kiro/specs/slim-city-mvp/delivery.md`.

## Push and open the PRs (you run these)

Check the branches first:

```
cd /Users/stevenalbers/projects/kiro-workspace/slim-city-proto
git log --oneline --graph --decorate origin/main..proto/5-art-wrapup | head -80
```

### With gh-stack (one stack of five PRs)

[github/gh-stack](https://github.com/github/gh-stack) adopts existing branches, pushes them, and sets each PR's base to the branch below it.

```
gh extension install github/gh-stack          # once
cd /Users/stevenalbers/projects/kiro-workspace/slim-city-proto
gh stack init --base main proto/1-core-model proto/2-engines-persistence proto/3-sync-app-core proto/4-ui-slots proto/5-art-wrapup
gh stack view                                  # check the order
gh stack submit                                # pushes the branches and opens the five PRs
```

If `gh stack init` objects to the local `main` being behind (it is 78 commits behind `origin/main`), run `git fetch origin && git branch -f main origin/main` from the main checkout first.

### Without gh-stack (plain git and gh)

```
cd /Users/stevenalbers/projects/kiro-workspace/slim-city-proto
git push -u origin proto/1-core-model proto/2-engines-persistence proto/3-sync-app-core proto/4-ui-slots proto/5-art-wrapup

gh pr create --base main                        --head proto/1-core-model          --title "feat(core): resources, data file, catalog and city state"
gh pr create --base proto/1-core-model          --head proto/2-engines-persistence --title "feat(core): engines and new persistence"
gh pr create --base proto/2-engines-persistence --head proto/3-sync-app-core       --title "feat(app): live sync, router and view model"
gh pr create --base proto/3-sync-app-core       --head proto/4-ui-slots            --title "feat(app): UI slots and first run"
gh pr create --base proto/4-ui-slots            --head proto/5-art-wrapup          --title "feat(art): staged models, stage renderer and wrap-up"
```

When a PR merges, GitHub may retarget the next one to `main`. If it does not: `gh pr edit <number> --base main`. See `delivery.md` for merging forward after a review change.

## Running the checks

```
SlimCityCore/scripts/test.sh
SlimCityPersistence/scripts/test.sh
SlimCityAppLogic/scripts/test.sh
```

iOS Simulator build (same flags as `scripts/deploy-device.sh`):

```
xcodebuild -project SlimCity/SlimCity.xcodeproj -scheme SlimCity -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath .build-sim/sim \
  -clonedSourcePackagesDirPath .build-sim/spm -IDEPackageSupportDisableManifestSandbox=1 \
  -skipMacroValidation CODE_SIGNING_ALLOWED=NO OTHER_SWIFT_FLAGS='$(inherited) -disable-sandbox' build
```

Device: `SLIMCITY_DEVICE_ID=<udid> scripts/deploy-device.sh` (or pass the UDID as the argument). The phone must be unlocked to launch.

## Rebuilding the art

The Kenney models are CC0 and not in git (`Assets/` is ignored). They live in the main checkout at `/Users/stevenalbers/projects/kiro-workspace/slim-city/Assets`.

```
export KENNEY_PACK=/Users/stevenalbers/projects/kiro-workspace/slim-city/Assets
python3 scripts/gen_layouts.py                                   # rewrites art/layouts/*.json (optional)
python3 scripts/build_building.py hall --install --update-data   # builds Models/hall.usdz and writes the stage data
```

## Not done in the whole prototype

See "NOT DONE" in [stack-5.md](stack-5.md): the frame-rate number (6.6), the on-device walkthrough (7.4), and play-test tuning (7.5). Each has exact steps.
