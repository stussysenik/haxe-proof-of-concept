# M5 tasks

- [x] `ResolvedFrame.opacity`; solver emits `1`; existing tests updated.
- [x] `tests/morph/MorphTest.hx` — endpoints exact, pairing (both/A-only/B-only),
      monotone box interpolation, colour interpolation, ease endpoints+monotone. Red.
- [x] `src/kernel/morph/Ease.hx`, `src/kernel/morph/Morph.hx`. Green.
- [x] `fixtures/ledger-editorial.ir.json` + a test that one `Store` drives both
      documents and the morph between them preserves every record.
- [x] `scripts/verify.sh m5` green on all three targets; decisions recorded;
      commit `m5: the morph — one state, two layouts`; archive.
