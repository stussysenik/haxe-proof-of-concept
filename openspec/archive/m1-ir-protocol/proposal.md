# M1 — The Protocol: typed IR + validator

## Why

The riskiest claim in `PLAN.md` is #1: *a minimal geometric IR can express real
app UI, not just rectangles*. Until a typed IR exists with a strict parser, every
later milestone (solver, renderer, CRUD, morph) has nothing to stand on. M0
proved the three-target skeleton; M1 gives it a spine.

## What changes

1. **Typed IR** — `src/kernel/ir/Types.hx` (**already landed as seed**): Haxe
   enums/ADTs for `Frame` (row/column/stack, gap, padding, sizing constraints),
   `Rect`, `Text` (literal or `$bind` content), `Button`/`Input` (interactive
   leaves with ids + closed action vocabulary), `Each` (bound collection), and
   `Doc` (version + root + initial state).
2. **Parser/validator** — `src/kernel/ir/Parse.hx`: strict JSON → `Doc`.
   Returns `POk(doc) | PErr(path, reason)` with precise JSON-path errors
   (e.g. `$.root.children[2].gap`). No partial documents ever escape.
3. **Fixtures as apps** — `fixtures/ledger.ir.json`: the hand-authored records
   ledger (the M4 CRUD scenario, authored now so the protocol is shaped by a
   real app). `fixtures/invalid/*.ir.json`: ≥8 docs, one violation each, named
   by violation.
4. **Tests + gate** — round-trip parse of the ledger asserting tree shape;
   every invalid fixture rejected with the expected path. `verify.sh m1` runs
   the suite on all three targets.

## Non-goals

Layout math (M2), rendering (M3), state/reducers beyond carrying raw initial
state in `Doc` (M4), any expression language in the IR (the action vocabulary
stays closed: an action names an intent, nothing more).

## Acceptance

`./scripts/verify.sh m1` exits 0: interp, node JS, and native cpp all parse the
ledger identically and reject all invalid fixtures with the right error paths.
