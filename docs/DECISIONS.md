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
- 2026-07-28 — **Reducers do not live in apps.** The kernel ships a closed op
  vocabulary (`kernel.ir.Vocabulary`: append / removeAt / replaceAt / loadAt /
  set / clear) and a document names an op plus its declared parameters. An app
  stays one JSON document, so a generated document gets working CRUD for free.
  A new capability is a new named op, never an expression language.
- 2026-07-28 — Derived values are declared on the document
  (`"derived": [{key, op, of, field}]`, ops `sum`/`count`) and recomputed after
  every step. It is an **array** because derivations run in declaration order and
  `Reflect.fields` order is not portable across Haxe targets.
- 2026-07-28 — An intent's `each` indices are read back off the frame instance id
  (`rows[0]/row.delete` → `[0]`), keeping `ResolvedFrame` the input layer's only
  input — no side table, no pointer into the IR.
- 2026-07-28 — Typing writes straight through an input's `bind` path. An input
  bound to `item.…` inside an `each` is inert in v0; per-row editing is
  `loadAt` → draft → `replaceAt`, which needs no new protocol.
- 2026-07-28 — `Store` keeps every state from step one, so undo is a consequence
  of immutability rather than a feature. Inert dispatches record no history.
- 2026-07-28 — M3 (WebGL viewport) and M4 (CRUD) swapped order. M4 is core-only
  and unblocks the demo ladder, the morph, and the author-time canvas; M3 is the
  only browser-dependent milestone and nothing depends on it. `ResolvedFrame` was
  already the renderer's entire input, so the deferral costs no rework.
- 2026-07-28 — `ResolvedFrame` gains `opacity` (always `1` from the solver). Morph
  enter/exit needs a channel; faking it with geometry would be dishonest.
- 2026-07-28 — Morph pairs frames by instance id: present in both → interpolate
  box, corner radius and colour; source-only → fade out beneath; target-only →
  fade in. Text and actions snap to the target. Endpoints are the inputs exactly.
- 2026-07-28 — One settle curve (`Ease.spring`, critically damped, normalised so
  the endpoints are exact). Animation *driving* stays the viewport's job.
- 2026-07-28 — Op vocabulary gains `setAt` (`target`, `field`, `value`), writing one
  field of the item at the intent's index. Found by authoring the todo app: toggling
  a per-item flag was not expressible. Recorded here as a protocol growth, which is
  the only legal response to a capability gap — never an app special-case.
