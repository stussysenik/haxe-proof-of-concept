# M4 tasks

## 4.a — Protocol extension
- [x] `kernel.ir.Types`: `Action` gains declared params; `Doc` gains `derived`.
- [x] `kernel.ir.Parse`: validate intent names against the closed op set and
      each op's required params; parse the `derived` block. Invalid fixtures
      for `unknown-intent` and `missing-action-param`.

## 4.b — State (failing-test-first)
- [x] `tests/state/OpsTest.hx` — every op, plus no-ops for bad targets. Red.
- [x] `src/kernel/state/Ops.hx` — the six ops, immutable (deep copy on write).
- [x] `src/kernel/state/Derive.hx` — `sum`, `count`.
- [x] `src/kernel/state/Store.hx` — history + undo.

## 4.c — Input (failing-test-first)
- [x] `tests/input/HitTestTest.hx` — topmost wins, interactive filter, misses
      return null, edges are half-open. Red.
- [x] `src/kernel/input/HitTest.hx`, `src/kernel/input/Intents.hx`
      (instance id → intent path).

## 4.d — The loop
- [x] `src/kernel/App.hx` — `step` + `frames`.
- [x] Ledger fixture: derived total, `loadAt` on the row, `replaceAt` on save.
- [x] `tests/AppTest.hx` — scripted create → edit → save → delete → undo,
      asserting state *and* geometry at three viewports; purity assertions.

## 4.e — Gate & land
- [x] `scripts/verify.sh m4` exits 0 on all three targets.
- [x] Decision lines: closed op vocabulary, derived block, intent path from
      instance id, history-from-step-one.
- [x] Commit `m4: documents become apps — closed op vocabulary, CRUD, undo`;
      archive the change. Record the M3/M4 reorder in `PLAN.md`.
