# Matrix Canvas Kernel — agent rules for this repo

One project. `PLAN.md` is the roadmap (M0–M6); `openspec/` is how each milestone
lands; `scripts/verify.sh mN` (exit 0) is the **only** definition of done.

## Product north star

This kernel is the foundation of one consolidated surface where apps are
**designed, prototyped, modified, and eventually distributed/monetized** — the
canvas where you drag a button and the IR updates, morph a layout live, and spin
up a whole app (a breakdex, a perplexica, a mymind) from a stream of constraint
tokens. Sibling system: `~/Desktop/ir-experiment` (Nim, through M9) proves the
same protocol with a DOM renderer + LLM gen loop; the two share the **protocol,
not code**. Nothing in this kernel may special-case any particular app.

## The milestone loop (repeat until M6)

1. Pick the next milestone from `PLAN.md`. Scaffold
   `openspec/changes/mN-<slug>/{proposal.md,design.md,tasks.md}` if absent
   (m1 is already scaffolded — start there).
2. Implement failing-test-first, in small verified steps. Tick tasks as you go.
3. `scripts/verify.sh mN` must exit 0 — it runs milestone N plus all earlier gates.
4. Record any IR-contract decision as a line in `docs/DECISIONS.md`.
5. Commit as one milestone land (`mN: <what it proved>`), then move the change
   dir to `openspec/archive/`.

## Hard rules

- **Core is renderer-blind.** Everything under `src/kernel/` compiles unchanged
  on interp, JS (node), and hxcpp. No platform imports there, ever. Only
  `src/platform/web/` (M3+) may touch WebGL/DOM.
- **Immutable, data-oriented.** IR, state, and resolved layout are plain data.
  Every frame is `render(layout(ir(state)))`; no object retains state between
  frames except value-keyed caches. Reducers are pure; events are intents.
- **Verify cheap first.** interp target (`haxe build/interp.hxml`) is the inner
  loop — sub-second. JS + cpp run in the gate. No browser before M3, and then
  only as a smoke test. No hand-driven visual QA.
- **The IR is the product contract.** The kernel interprets documents; it never
  special-cases the demo app. Fixtures are apps, not test scaffolding.
- **Surgical diffs.** No drive-by refactors; match existing style exactly.

## Toolchain & commands

- Haxe 4.3.7, `utest`, `hxcpp` (all installed via haxelib).
- Inner loop: `haxe build/interp.hxml` (compiles core+tests, runs on interp).
- Full gate: `./scripts/verify.sh mN` (interp → node JS → native cpp binary).
- Cross-target fixture access: embed JSON fixtures as `--resource` entries in
  `build/common.hxml` and read with `haxe.Resource.getString` — `sys.io.File`
  does not exist on the JS target.
- `bin/` is generated output; never edit or commit it.
