# M5 — The Morph: two layouts for one state

## Why

`PLAN.md` risk #4: *morphing falls out for free*. If it does not, then
`ResolvedFrame` is not actually the whole contract and the architecture is
weaker than claimed. The test is blunt: swap the document, keep the store, and
interpolate — with no new concepts and no renderer involved.

## What changes

1. `ResolvedFrame` gains `opacity`. Enter and exit need a channel; there is no
   honest way to fade without one. The solver always emits `1`.
2. `src/kernel/morph/Morph.hx` — `at(a, b, t)`: frames present in both
   interpolate box, corner radius and colour; frames only in `a` fade out;
   frames only in `b` fade in. Pairing is by instance id, which M2 already made
   stable across re-solves.
3. `src/kernel/morph/Ease.hx` — a critically-damped spring settle, normalised so
   the endpoints are exact.
4. `fixtures/ledger-editorial.ir.json` — the same ledger app, laid out as an
   editorial column instead of a dense row table. Same ids, same state, same
   store.

## Non-goals

Per-frame animation driving (that is the viewport's clock), physics beyond one
settle curve, and reordering animations.

## Acceptance

`./scripts/verify.sh m5` exits 0: endpoints exact, interpolation monotone,
pairing rules correct, and the same `Store` renders through both documents with
its records intact — on all three targets.
