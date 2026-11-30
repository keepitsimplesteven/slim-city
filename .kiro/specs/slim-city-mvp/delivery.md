# Delivery: stacked slices for the Slim City MVP

Read `tasks.md` first. This file says how the tasks ship. It adds no new work.

Goal: the owner reviews often, at leisure, and building never waits for review. Work is cut into small slices. Each slice is one branch. Each branch starts from the one before it. This is a pseudo stack: plain git branches and plain PRs, no stacking tool.

## Who does what

| Who | Does |
|---|---|
| Agents | Write code. Commit locally on the slice branch. Run tests. Give the owner the commands. Never push. Never open PRs. Never touch `main`. |
| Owner | Runs every `git push` and every `gh pr` command in this file. Reviews. Merges. |

## Slices

Each slice should be reviewable in about 15 minutes: a few hundred changed lines at most. Each ends with its headless tests passing, or with an explicit "needs Xcode/device, not verified" note in the PR.

Headless means `SlimCityCore/scripts/test.sh`, and for SlimCityPersistence the same flags (`--disable-sandbox` and the workspace-local `.swiftpm-home` paths).

| # | Branch | Tasks | What the owner can review | Needs device? |
|---|---|---|---|---|
| 1 | `mvp/01-resources-clock` | 0.2, 1.2, 2.11, 3.4 | Old once-per-day code gone. Four resources with exact amounts. `Clock` in its own file. | No. Packages only. |
| 2 | `mvp/02-data-file` | 0.1, 1.1, 1.3, 1.4, 1.5 | `game-data.json`, catalog types, loader, load checks. The numbers to tune. | No |
| 3 | `mvp/03-effects-grid` | 1.6, 1.7 | Effects math and the grid with footprints and rotation. | No |
| 4 | `mvp/04-city-state` | 1.8, 2.1, 2.2 | `CityState`, `apply`, placement checks, cost growth. | No |
| 5 | `mvp/05-construction` | 2.3, 2.4 | Scaffold state machine (upgrade keeps the building open), people and workers. | No |
| 6 | `mvp/06-log-earning` | 2.5, 2.6 | State log and replay. Earning engine and bar fill. | No |
| 7 | `mvp/07-days-food-rules` | 2.7, 2.8, 2.9, 2.10 | Work-left display, catch-up days, food, badges, hints, onboarding state. | No |
| 8 | `mvp/08-persistence` | 3.1, 3.2, 3.3 | New SwiftData models, controller calls, wipe on schema change. | No |
| 9 | `mvp/09-healthkit-read` | 4.1, 4.2 | New Health reads, background delivery, entitlement. | Yes. Not verified headless. |
| 10 | `mvp/10-app-switchover` | 4.3, 4.4, 5.2 | App moved to the new Core: sync adapter, coordinator, view model. App builds again. | Yes (Xcode build, simulator, fake feed) |
| 11 | `mvp/11-ui-frame` | 5.1, 5.3, 5.4, 5.5 | Router, header, footer, popovers, collected modal. | Yes (simulator) |
| 12 | `mvp/12-build-edit` | 5.6, 5.7, 5.8 | Build carousel, placement and edit controls, building sheet with the building-plus-upgrade body. | Yes (simulator, device for gestures) |
| 13 | `mvp/13-badges-first-run` | 4.5, 4.6, 4.7, 5.9, 5.10, 5.11, 5.12 | Badges, rings, dialog, drawer, hints, Settings, first run, notifications, debug tools, blocked state. | Yes (device for Health prompts) |
| 14 | `mvp/14-art-pipeline` | 6.2, 6.3, 6.4, 6.5 | Layout script, Hall and House art, Farm, mill and Quarry art, parts limit check. | Script runs headless. Look needs simulator. |
| 15 | `mvp/15-render-wrapup` | 6.1, 6.6, 7.1 to 7.5 | Stage renderer, frame rate measure, steering file update, hooks check, full pass, device pass, tuning. | Yes |

Notes:

- Task 7.1 (steering file) is docs only. Task 6.6 and 7.4 are device only.
- Slices 1 to 8 change packages only, so they are fully headless. Slice 9 and later change the app target, so they need Xcode or a device. Slice 14 is mostly a script.
- The old Core types go in slice 1 so Core compiles after `ResourceType` changes. The app target uses those types. **From slice 1 until slice 10 the app target does not build.** The device deploy is skipped for those slices because there is no app build to deploy. Slice 10 is the first one that must build and deploy. See Open question 1.
- A slice that grows past a few hundred changed lines is split into `NNa` and `NNb`, for example `mvp/11a-router` and `mvp/11b-header`. The stack order stays. Update this table in the same commit. Slices 10 to 13 are the most likely to need it.
- A task that is already done by an earlier slice is not repeated. Say so in the PR.

## Branch layout

```
main  (or docs/spec-mvp until the spec PR merges)
  └─ mvp/01-resources-clock
       └─ mvp/02-data-file
            └─ mvp/03-effects-grid
                 └─ ... each branch is created from the one before it
```

- `mvp/01-...` branches from `docs/spec-mvp`, or from `main` once the spec PR has merged.
- Each next branch is created from the previous slice branch.
- PR N has base = branch N-1. PR 1 has base `main` (or `docs/spec-mvp` while the spec PR is open).
- Building never waits for review. When slice N is committed and its tests pass, create slice N+1 from it at once.
- Never commit to `main`.

## Review changes

The owner may edit or ask for a change on any slice.

Rule: fix it as a new commit on that slice's branch. Then merge that branch forward into each later branch, one at a time, in order. Merge, never rebase, never force push. Re-run the headless tests on every later branch after its merge.

Who resolves conflicts:

- The agent doing the merge resolves them. Keep both sides' intent. Do not drop the owner's edit.
- Resolve in the later branch, in the merge commit. Never rewrite the earlier branch.
- If a conflict changes behavior and the right answer is unclear, stop and ask the owner. Do not guess.
- If the owner made the edit himself in his own clone, he pushes it to that branch first. The agent then runs `git fetch` and `git merge` of the remote branch into the local one before merging forward.
- If tests fail after a merge forward, fix it as a new commit on the later branch. If the cause is in the earlier slice, fix it there and merge forward again.

## When a PR merges

1. If the merged PR's base was `main`: the next PR's base must become `main`. GitHub may retarget it for the owner when the branch is deleted. Otherwise run the `gh pr edit` line below.
2. Merge `main` into every remaining slice branch, in order. Merge, never rebase.
3. Re-run the headless tests on each branch.
4. Push the updated branches (owner).

Recommendation: merge stack PRs with "Create a merge commit". A squash merge also works, because the later branches contain the same changes, but it can make a conflict that a merge commit would not.

## Command blocks

Replace the numbers and names. Lines marked **OWNER** are run by the owner only.

### Create the next slice branch (agent)

```bash
# from the repo root. PREV is the last slice branch, NEXT is the new one.
PREV=mvp/01-resources-clock
NEXT=mvp/02-data-file
git switch "$PREV"
git status --short            # must be clean
git switch -c "$NEXT"
```

For slice 1:

```bash
git switch docs/spec-mvp      # or main once the spec PR has merged
git switch -c mvp/01-resources-clock
```

### Merge a fix forward (agent)

After the fix commit is on the slice branch (here `mvp/03-effects-grid`), merge it into each later branch in order. Each branch merges the one before it.

```bash
FIXED=mvp/03-effects-grid
LATER="mvp/04-city-state mvp/05-construction mvp/06-log-earning"   # list every later branch, in order
PREV="$FIXED"
for b in $LATER; do
  git switch "$b" || break
  git merge --no-edit "$PREV" || { echo "CONFLICT on $b: resolve, commit, then continue from here"; break; }
  SlimCityCore/scripts/test.sh || { echo "TESTS FAILED on $b"; break; }
  PREV="$b"
done
```

Add the Persistence test command to the loop for slices 8 and later. If the loop stops, fix the cause, commit, and start the loop again from that branch.

### Merge main into the remaining branches (agent)

After a PR merges and `main` is updated:

```bash
git fetch origin
PREV=origin/main
for b in mvp/04-city-state mvp/05-construction mvp/06-log-earning; do   # the branches still open, in order
  git switch "$b" || break
  git merge --no-edit "$PREV" || { echo "CONFLICT on $b"; break; }
  SlimCityCore/scripts/test.sh || { echo "TESTS FAILED on $b"; break; }
  PREV="$b"
done
```

### Push the whole stack (OWNER)

Plain push. No force.

```bash
for b in $(git for-each-ref --format='%(refname:short)' 'refs/heads/mvp/*' | sort); do
  git push -u origin "$b"
done
```

### Create the PRs (OWNER)

Each PR has the previous slice as its base. PR 1 has `main` (or `docs/spec-mvp`) as its base.

```bash
gh pr create --base main            --head mvp/01-resources-clock --title "refactor(core): four resources and clear old daily code" --body-file /tmp/pr-01.md
gh pr create --base mvp/01-resources-clock --head mvp/02-data-file    --title "feat(core): add game data file and loader"            --body-file /tmp/pr-02.md
gh pr create --base mvp/02-data-file       --head mvp/03-effects-grid --title "feat(core): add effects math and grid footprints"     --body-file /tmp/pr-03.md
# continue the same way: --base is the previous branch, --head is this branch
```

Or as a loop, with one body file per slice named after the branch:

```bash
BASE=main
for b in $(git for-each-ref --format='%(refname:short)' 'refs/heads/mvp/*' | sort); do
  gh pr create --base "$BASE" --head "$b" --title "$b" --body-file ".git/pr-bodies/$(basename "$b").md"
  BASE="$b"
done
```

Retarget a PR after its base merged (OWNER):

```bash
gh pr edit <number> --base main
```

## Commit rules for agents

- Conventional Commits: `type(scope): short summary`. Imperative, lower case, no trailing period, 72 characters or fewer. Use `!` and a `BREAKING CHANGE:` footer for breaking changes.
- Small commits. One logical change each.
- Feature branch only. Never `main`. Never push.
- Keep a commit to its task. If a stray change appears (for example a `project.pbxproj` edit you did not make), do not bundle it. Do not discard it without asking.
- Headless tests pass before the slice is called finished.
- After a slice that changes app code is finished and its headless tests pass, run `scripts/deploy-device.sh`. Slices that are docs only or packages only skip it. Report the real result. If the build, install or launch fails (phone locked, not paired, signing), say so and show the failing step. Never claim a deploy that did not finish. Never edit signing settings, the bundle ID or the watch embed to make it pass.
- Say what was not verified. Never claim a build or run that did not happen.

## PR description template

Save one per slice, for example `.git/pr-bodies/02-data-file.md`.

```markdown
## What changed
- <short list, plain words>

## Requirements covered
- R<n>, R<n> (tasks <x.y>, <x.y>)

## How it was verified
- `SlimCityCore/scripts/test.sh`: <pass count or "not run">
- SlimCityPersistence tests (`--disable-sandbox`): <pass count or "not run">
- Device deploy: <ran and result, or "skipped: packages only">

## What was NOT verified
- <for example: needs Xcode/device, not verified: HealthKit reads>
- <anything else not run>

## Stack
- Base: <previous branch or main>. Next: <next branch>.
```

## Open questions

1. **App build gap.** Removing the old Core types in slice 1 means the app target does not build until slice 10. The default is to accept the gap, because Core, then Persistence, are what the owner reviews first. The other way is to patch the app in every slice, which makes every slice bigger. Say if the owner wants that.
2. **Slice sizes are estimates.** Line counts are not measured. The split rule above handles slices that run over.
