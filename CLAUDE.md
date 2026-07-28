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

## Every ask lands in a file

**Nothing the user asks for may live only in the chat.** A session ends and its
transcript is gone; a file is what the next session reads. So for every ask there
are exactly two acceptable answers, and both of them end in a file:

1. **"Already accounted for"** — say *where*, by name (`PLAN.md`,
   `docs/STUDIO.md`, `docs/IR.md`, `docs/DECISIONS.md`, `CLAUDE.md`). If you
   cannot name the line, it is not accounted for.
2. **Write it down** — before or with the work, into the file that owns that kind
   of thing: scope and sequence → `PLAN.md`; the format → `docs/IR.md`; the
   product session → `docs/STUDIO.md`; a contract choice or a deferral with its
   trigger → `docs/DECISIONS.md`; how the agent is to work → this file.

This is the same discipline as the verify gate, pointed at intent instead of
code: an ask that was heard but never written is indistinguishable from one that
was never made. Implementing it and *not* recording it is the mistake — the code
lands, the reason evaporates, and the next session undoes it in good faith.

**How this file grows.** Additively, and by topic. A new rule is a new section;
existing sections stay unless they became *false*, in which case they are edited,
not deleted around. Never rewrite this file to make room — gather what is here,
see what is actually there, and add. Essentialist, not lossy: the ceiling is
roughly **two A4 pages**, and when a topic pushes past it, that pressure is the
signal to sharpen wording or move a long-form argument into `docs/`, never to
drop a rule.

## Check the literature before inventing a protocol

Every load-bearing choice here — closed vocabularies, a document that round-trips,
UI as a pure function of state, generation as choice rather than free text — is a
solved problem somewhere in the literature. **Before deciding anything that
touches the IR contract, the generator, or an architectural seam, read what has
already been proven and cite it.** Not to borrow authority: to find the failure
mode someone else already paid for, and to steal the vocabulary so the design can
be argued about in words that already mean something.

The trigger is specific, not "when it feels academic": a new vocabulary, a new
layer, a claim about determinism or expressiveness, or a deferral that hinges on
"this is the door to X." Ordinary implementation does not need it.

The output lands in `docs/RESEARCH.md` — one entry per question: the claim, the
primary sources with title/author/year, what they actually establish, **and where
they disagree with what we are doing.** A review that only confirms is a review
that was not done. `docs/DECISIONS.md` then cites the entry rather than restating
it. Prefer papers, specs, and the source of a real system over blog summaries;
if a claim cannot be sourced, say so in the entry instead of quietly dropping it.

## Scope discipline

1.0.0 is frozen at one sentence in `PLAN.md`. The project's failure mode is
scope drift, not missing capability — every new direction that arrives is
individually reasonable, which is what makes it dangerous.

When a new direction comes up mid-session: **do not add a milestone.** Price it
against the existing seam (most new output targets are one class, ~80 lines),
say so plainly, and write it as a deferral line in `docs/DECISIONS.md` with the
trigger that unblocks it. Push back on scope growth even when the idea is good —
especially then.

## The entry/exit map

There is **one loop**, and every surface is an entry into it or an exit out of
it. Nothing may open a second one. Before adding a feature, place it on this map;
if it does not fit on an arrow, it is a new product, not a feature.

```
                  ┌──────────────── the loop (never leaves memory) ─────────────────┐
   ENTRY          │                                                                 │       EXIT
   ─────          │   document ──► Parse ──► solve ──► frames ──► draw               │       ────
 templates ──────►│      ▲                                          │                │──► pixels (GPU canvas)
 (fixtures/*.json)│      │                                          ▼                │──► HTML / Svelte (emit)
 gen.mjs ────────►│      │                                       events              │──► frames.json (geometry)
 (one sentence)   │      │                                          │                │──► app.ir.json (round trip)
 drag / property ►│      └──────── Edits / Ops ◄─────────────────────┘                │
 hand edit ──────►│                                                                  │
                  └──────────────────────────────────────────────────────────────────┘
```

- **One way in for a document:** `platform.web.Viewport.open(json)` — exposed to
  any shell as `window.kernel.open`. It is the real parser; it answers `"ok"` or
  the same `(path, reason)` a fixture would fail with. The macOS app, the
  template rail, and the generator all enter here. Do not add a second loader.
- **One way in for a change:** an event becomes an `Op` (state) or an `Edit`
  (document). Both are closed vocabularies. A feature that needs a new verb adds
  one to a vocabulary and to `docs/IR.md`; it never bypasses them.
- **Every exit is a pure function of the document.** Pixels, HTML, Svelte,
  geometry and the round-tripped JSON are outputs — never sources. If a surface
  holds state the document does not, it has broken the map.
- **Shells are chrome, not loops.** `native/mac` owns a window, a menu, and file
  access — nothing else, since 2026-07-29, because the rail it used to draw is now
  a document. It reads documents and calls `kernel.open`. It must never parse,
  solve, lay out, or store.
- **The tool is on the map, as a document.** The application's own chrome is
  `fixtures/studio-*.ir.json`, one document per pose; navigation is `state.pose`
  plus the M5 morph, not a route. A second document may be *placed* in a pose's
  hole (`kernel.studio.Compose`) — that is one more solve and one more offset, not
  a second loop, and the IR gained no nesting for it. A tap routes by the `app/`
  prefix on the composed frame id.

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
