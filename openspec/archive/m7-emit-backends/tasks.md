# Tasks — M7 emit backends

- [x] `kernel/emit/Element.hx` — the seam: `El`, `Attr`, `Decl`
- [x] `kernel/emit/Lower.hx` — `Doc → El`; containers, sizing, style, chrome
- [x] `tests/emit/EmitTest.hx` — one suite: seam, lowering, css, html, svelte
- [x] `kernel/emit/Css.hx` — declarations → stylesheet, id → safe class name
- [x] `kernel/emit/target/Html.hx` — static HTML; binds and `each` resolved

- [x] `kernel/emit/target/Svelte.hx` — component; binds and `each` preserved

- [x] `tools/Emit.hx` + `build/emit.hxml` — write `dist/<app>/` for each fixture
- [x] `scripts/verify.sh m7` — suite plus an emit run over every fixture
- [x] `docs/DECISIONS.md` — the seam, the no-expand rule, deferral triggers
- [x] `PLAN.md` — M7 row, 1.0.0 sentence, deferred list
