# Stockpile slice b: core construction

Branch `proto/7b-core-construction`, cut from `proto/7a-construction-data`. Nothing pushed.

## Tasks
- 2.1 Allocator: done. `Game/Allocator.swift`. Tests: even, weighted 2:1:0, cap redistribution, all capped, zero weights, largest remainder with ties by order, remainder never past a cap, repeatable, 500 seeded random cases (sum exact, caps hold).
- 2.2 Free placement and cap: done. `ConstructionMode`, `mode:` on `place`, `startUpgrade`, `Placement.check`, `checkUpgrade`. Timed: no wallet check or debit, `costPaid` zero, `.tooManyScaffolds` past `maxOpenScaffolds` (upgrades and Hall count, ready ones do not).
- 2.3 Instant mode: done (example D, upgrade, short wallet, no cap, no workers).
- 2.4 Refunds: done. Cancel refunds `gathered`; finishing sets `costPaid = cost`; delete refunds as in the decisions log.
- 2.5 State changes: done. `.pulled` and `.earned` (amount is a `ResourceBundle`), clamped to cost, wallet untouched, old log fixture decodes, same list twice gives equal states.

Decisions: see "Slice b decisions" in `docs/prototype/implementation-decisions.md`.

## Commits
- `fc6df2c` feat(core): add weighted allocator with caps
- `d0ee1da` feat(core): free timed placement, scaffold cap, instant mode and gathered refunds
- `eb3adba` docs(prototype): record stockpile slice b decisions
- plus this report

## Tests (run)
- Core: 223 pass.
- Persistence: 22 pass (two lines added so the `kind` switch compiles).
- AppLogic: 137 pass, 3 FAIL. They expect the old pay-at-placement and full-refund behavior (`AppLogicTests` confirm-preview charge, delete refund, `UISlotsTests` scaffold Hall start wallet). Slice e (view model) fixes them.

## Not verified
- App target (Xcode, simulator, device): not built. It is broken by the Core API change until slice e (AppLogic) and f (views).
- `scripts/deploy-device.sh` not run (app does not build).

## Push and PR
```
git push -u origin proto/7b-core-construction
gh pr create --base proto/7a-construction-data --head proto/7b-core-construction --title "feat(core): free placement, scaffold cap, instant mode (stockpile slice b)"
```
