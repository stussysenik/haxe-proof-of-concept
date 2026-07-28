# Matrix Canvas Kernel — agent rules for this repo

One project. `PLAN.md` is the roadmap and holds the frozen 1.0.0 sentence;
`scripts/verify.sh mN` (exit 0) is the **only** definition of done.

**Build mode (from 2026-07-28).** Every milestone M0–M7 is landed and the
protocol's nuances are settled, so the `openspec/changes/{proposal,design,tasks}`
triad is retired — it was scaffolding for deciding *what* to build, and that is
decided. Build directly. Two things survive because they are load-bearing rather
than ceremonial: the **verify gate** (a milestone is not done until
`scripts/verify.sh` exits 0) and a **line in `docs/DECISIONS.md`** for anything
that touches the IR contract or a load-bearing architectural choice. Everything
already in `openspec/archive/` stays as the record of how the protocol got here.

## Product north star

This kernel is the foundation of one consolidated surface where apps are
**designed, prototyped, modified, and eventually distributed/monetized** — the
canvas where you drag a button and the IR updates, morph a layout live, and spin
up a whole app (a breakdex, a perplexica, a mymind) from a stream of constraint
tokens. Sibling system: `~/Desktop/ir-experiment` (Nim, through M9) proves the
same protocol with a DOM renderer + LLM gen loop; the two share the **protocol,
not code**. Nothing in this kernel may special-case any particular app.

## The build loop

1. Pick the next thing from `PLAN.md`'s remaining sequence.
2. Implement failing-test-first, in small verified steps.
3. `scripts/verify.sh mN` must exit 0 — it runs milestone N plus all earlier gates.
4. Record any IR-contract or architectural decision as a line in `docs/DECISIONS.md`.
5. Commit as one land (`mN: <what it proved>`).

## Scope discipline

1.0.0 is frozen at one sentence in `PLAN.md`. The project's failure mode is
scope drift, not missing capability — every new direction that arrives is
individually reasonable, which is what makes it dangerous.

When a new direction comes up mid-session: **do not add a milestone.** Price it
against the existing seam (most new output targets are one class, ~80 lines),
say so plainly, and write it as a deferral line in `docs/DECISIONS.md` with the
trigger that unblocks it. Push back on scope growth even when the idea is good —
especially then.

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
