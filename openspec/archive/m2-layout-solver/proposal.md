# M2 — The Solver: pure layout math

## Why

`PLAN.md` risk #2: *layout is pure math*. If IR → geometry is a total, pure,
deterministic function, then every downstream claim gets cheap: rendering is a
dumb consumer of numbers, hit-testing is a point-in-rect scan, and morphing is
interpolation between two outputs of the same function. This milestone is the
one that never needs a browser to be proven.

## What changes

1. **Expansion** — `src/kernel/layout/Expand.hx`: `Doc → Node`. Resolves every
   `Bind` against document state and replaces every `Each` with its instantiated
   siblings (instance ids namespaced `rows[0]/row.title`). Output is a tree with
   no binds and no `each` — a pure geometry problem.
2. **Measurement seam** — `src/kernel/layout/Measurer.hx`: the only thing the
   solver cannot compute itself. Fixed-advance implementation for tests; a real
   atlas metric implementation arrives with M3, and the solver does not change.
3. **Solver** — `src/kernel/layout/Layout.hx`:
   `solve(doc, viewport, measurer) → Array<ResolvedFrame>`, a flat, z-ordered,
   absolutely-positioned list. Flexbox subset: main-axis flow with `gap`,
   `flexGrow` distribution, min/max clamps, aspect-ratio, padding, `stack`.
4. **Tests** — exact goldens on hand-built trees (every rule, one case each),
   plus property checks on the ledger fixture at three viewport sizes:
   determinism, children contained in parents, no overlap among row siblings.

## Non-goals

Rendering (M3), reducers and hit-testing (M4), scrolling, text wrapping
(single-line only in v0), baseline alignment, cross-axis alignment beyond
start (a child fills its cross axis by asking for it via `sizing`).

## Acceptance

`./scripts/verify.sh m2` exits 0: interp, node JS, and native cpp all produce
byte-identical geometry for the ledger at every tested viewport.
