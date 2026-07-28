# Tasks

- [x] `Dir.Grid(columns)` in `kernel.ir.Types`; parse `"dir": "grid"` +
      `"columns"` (integer >= 1) with precise error paths.
- [x] Invalid fixtures: grid without `columns`, `columns: 0`.
- [x] Solver: row-major grid arrangement + width-aware intrinsic height.
- [x] Golden grid geometry tests (cells, second line, tile aspect ratio,
      determinism at two viewports).
- [x] `fixtures/instagram.ir.json` — header, composer, 3-up media grid, likes,
      delete, `count` derivation. No kernel code may mention it.
- [x] `InstagramAppTest` — post → like → delete → undo, plus hit-testing a tile
      button on the second line.
- [x] Web viewport: `?app=ledger|todo|instagram`, instagram by default.
- [x] `docs/DECISIONS.md` line for the grid; `PLAN.md` ladder row.
- [x] `./scripts/verify.sh m3` green.
