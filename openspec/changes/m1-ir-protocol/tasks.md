# M1 tasks

## 1.a — Wire shape & harness
- [x] `src/kernel/ir/Types.hx` — typed IR ADTs (landed as seed).
- [ ] `build/common.hxml` with shared `-cp`/`-lib`/`--resource` lines; the three
      target hxmls include it. `verify.sh m0` stays green after the refactor.

## 1.b — Fixtures first (they shape the parser)
- [ ] `fixtures/ledger.ir.json` — the records ledger per `design.md` invariants:
      header (title + `$bind` total), form (`input` title/amount + add `button`),
      `each` over `records` with per-row delete button.
- [ ] `fixtures/invalid/` — the 8 named violations from `design.md`.
- [ ] All fixtures registered as resources in `build/common.hxml`.

## 1.c — Parser (failing-test-first)
- [ ] `tests/ir/ParseTest.hx` — write asserts against the not-yet-written
      parser: ledger parses to `POk` with expected tree shape (root column,
      3 children, kinds/ids spot-checked deep); each invalid fixture → `PErr`
      with expected path substring. Run interp: red.
- [ ] `src/kernel/ir/Parse.hx` — strict parser per `design.md`. Run interp: green.
- [ ] Duplicate-id walk with error at second occurrence's path.

## 1.d — Gate & land
- [ ] `scripts/verify.sh`: add `m1` (full suite on all three targets); keep cpp
      build output quiet (redirect to `bin/cpp-build.log`, print on failure).
- [ ] `./scripts/verify.sh m1` exits 0.
- [ ] Add IR-contract decision lines to `docs/DECISIONS.md` (color format,
      closed action vocabulary, resource-embedded fixtures).
- [ ] Commit `m1: the protocol — typed IR + strict validator`; move this change
      dir to `openspec/archive/`.
