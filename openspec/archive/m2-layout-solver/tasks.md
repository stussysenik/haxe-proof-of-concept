# M2 tasks

## 2.a — Output types & measurement seam
- [x] `src/kernel/layout/Types.hx` — `Paint`, `ResolvedFrame`, `Viewport`.
- [x] `src/kernel/layout/Measurer.hx` — interface + `FixedMeasurer`
      (advance `0.6*size` per char, line height `1.2*size`).

## 2.b — Expansion (failing-test-first)
- [x] `tests/layout/ExpandTest.hx` — binds resolve, `each` expands to N
      instances with namespaced ids, unresolved bind → `""`, non-array bind → 0
      children, root-`each` wraps in a synthetic frame. Red.
- [x] `src/kernel/layout/Expand.hx`. Green.

## 2.c — Solver (failing-test-first)
- [x] `tests/layout/LayoutTest.hx` — exact goldens per rule (row flow + gap,
      column flow, padding, flexGrow split, min/max clamp, aspect-ratio, stack,
      text measurement), each on a hand-built tree. Red.
- [x] `src/kernel/layout/Layout.hx`. Green.

## 2.d — Property checks on the real app
- [x] Ledger at 3 viewports: determinism (two solves identical), unique ids,
      children contained in parents, no sibling overlap in rows, the two bound
      records both present as text frames.

## 2.e — Gate & land
- [x] `scripts/verify.sh m2` exits 0 (all three targets).
- [x] Decision lines in `docs/DECISIONS.md` (align-start default, lenient bind
      resolution, instance-id scheme, overflow is visible).
- [x] Commit `m2: the solver — IR to geometry is pure math`; archive the change.
