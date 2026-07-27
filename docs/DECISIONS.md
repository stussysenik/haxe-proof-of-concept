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
- 2026-07-28 — Parse is total and strict: `parse(String) -> POk(doc) | PErr(path,
  reason)`, JSON-path errors rooted at `$`. Field present but invalid → error at
  `path.field`; required field absent → error at the node path. Duplicate ids are
  rejected at the *second* occurrence.
- 2026-07-28 — Colors are `"#RRGGBB"` strings on the wire, `Int` 0xRRGGBB in the
  typed IR. No alpha in v0.
- 2026-07-28 — Fixtures are embedded as `--resource` entries in
  `build/common.hxml` (one list, three targets) because `sys.io.File` does not
  exist on JS.
- 2026-07-28 — Inside an `each` template, binds address the current item through
  the `item.` prefix (`{"$bind": "item.title"}`); outside, they address the
  document state root. Resolution lands with the solver (M2).
- 2026-07-28 — Layout output is a flat `Array<ResolvedFrame>` (`{id,x,y,w,h,z,paint}`)
  in painter's order; parents emit before children. Nothing downstream sees the IR.
- 2026-07-28 — Cross-axis default: **containers stretch, leaves keep their content
  size**; explicit `sizing` always wins. Without stretch, `flexGrow` in a row nested
  in a column has no free space and right-edge layouts collapse; excluding leaves
  keeps text/button boxes tight for hit-testing and the author-time canvas.
- 2026-07-28 — Overflow is visible: the solver never silently shrinks children that
  do not fit. Authors opt into fitting with `flexGrow`/`maxWidth`.
- 2026-07-28 — `each` instances are id-namespaced `rows[0]/row.title`, stable across
  re-solves so hit-testing (M4) and morph pairing (M5) can key on them.
- 2026-07-28 — Text measurement lives behind `Measurer`; the solver is unchanged when
  real atlas metrics replace `FixedMeasurer` in M3.
