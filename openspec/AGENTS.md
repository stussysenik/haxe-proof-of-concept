# OpenSpec conventions for this repo

- `openspec/changes/<id>/` holds one change proposal: `proposal.md` (why/what),
  `design.md` (architecture & invariants — precise enough to implement from),
  `tasks.md` (implementation checklist, ticked as work lands).
- Change ids follow the milestone ladder in `PLAN.md`: `m1-ir-protocol`,
  `m2-layout-solver`, `m3-webgl-renderer`, `m4-crud-intents`, `m5-morph`,
  `m6-native-proof`.
- `scripts/verify.sh mN` is the only definition of done for a change. It runs
  milestone N's checks plus all earlier ones; exit 0 = green.
- Decisions that change the IR contract get a dated line in `docs/DECISIONS.md`
  (that recording is a task in every change's `tasks.md`).
- Archive a completed change by moving its directory to `openspec/archive/`.
- Engineering rules live in the repo root `CLAUDE.md` and apply to all change
  work: renderer-blind core, immutable data, failing-test-first, no
  app-specific behavior in the kernel, surgical diffs.
