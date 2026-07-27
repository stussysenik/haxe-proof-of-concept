# Decisions — IR contract & kernel architecture

One dated line per decision that changes the IR contract or a load-bearing
architectural choice. Newest last.

- 2026-07-18 — Keep `ir-experiment` (Nim) separate; the two systems share the
  **protocol**, not code. This repo A/B-tests Haxe compiler + GPU canvas
  against Nim interpreter + DOM. (`PLAN.md`)
- 2026-07-28 — M0 gate: one core, three targets (interp / node JS / hxcpp
  binary), `utest`, `scripts/verify.sh mN` as the only definition of done.
- 2026-07-28 — IR v0 typed as Haxe enums (`kernel.ir.Types`): closed node set
  (frame/rect/text/button/input/each), closed action vocabulary (an action only
  names an intent), text content is `Lit` or `Bind` — no expression language.
