# Sovereign UI Kernel — Haxe Proof of Concept

## What this repo is

A Haxe-only proof of concept of the **Matrix Canvas Kernel**: a data-driven visual
presentation layer that ingests a stream of pure layout/constraint tokens (JSON IR)
and draws real, interactive UI (buttons, text, inputs, lists) straight to the GPU
via SDF shaders — no DOM diffing, no widget framework, no per-platform UI code.

The thesis this PoC must prove, in order of risk:

1. **The protocol works** — a minimal geometric IR can express real app UI
   (CRUD screens, forms, lists), not just rectangles.
2. **Layout is pure math** — IR → resolved geometry is a pure, immutable,
   unit-testable function. `UI = f(state)` with no hidden state anywhere.
3. **One Haxe core, many targets** — the identical core compiles to JS (WebGL2
   renderer) and to C++ via hxcpp (headless at first), validating the
   cross-compilation wedge without writing a Metal renderer yet.
4. **Morphing falls out for free** — because layouts are just resolved geometry,
   interpolating between two layouts is interpolation of numbers (Demo B in miniature).

## Relationship to `~/Desktop/ir-experiment` (decision)

**Keep them separate. Do not move ir-experiment here.**

- `ir-experiment` is a working Nim system with its own verify pipeline, LLM gen
  loop, native shell, and devtools. Migrating it into a Haxe repo throws away a
  functioning asset to satisfy folder aesthetics — pure liability.
- The two repos share the **protocol**, not the code. The IR concept (screens,
  layout, state, actions) is the durable artifact; the runtime language is an
  implementation detail we are explicitly A/B-testing (Nim interpreter + DOM vs
  Haxe compiler + GPU canvas).
- Concretely: this repo may **copy fixtures and schema ideas** from
  `ir-experiment/schema/` + `ir-experiment/fixtures/` as a starting point, then
  diverge toward a geometry-first IR (constraint tokens, not DOM-ish nodes).
- If the Haxe kernel wins, the shared IR is the bridge: ir-experiment's gen loop
  (LLM → IR) could stream straight into this kernel later. That's Tier 3 of the
  pitch, and it needs zero coupling today.

## Architecture (three tiers, PoC scope)

```
[ App logic / test harness / (later: LLM stream) ]
        │  JSON constraint tokens (Tier 1: the Protocol)
        ▼
┌───────────────────────────────────────────────┐
│  Haxe core (Tier 2)                           │
│  ir/      typed immutable IR + parse/validate │
│  layout/  pure solver: IR → ResolvedFrame[]   │
│  state/   immutable store + reducers (CRUD)   │
│  scene/   ResolvedFrame[] → draw commands     │
└───────────────┬───────────────────────────────┘
                │ flat command buffer (rects, glyphs, clips)
                ▼
   Tier 3 viewports:
   • web:    WebGL2 + SDF/MSDF shaders (the PoC renderer)
   • native: hxcpp headless build (layout tests only, proves the compile path)
```

Hard rules (the paradigms, enforced from day one):

- **Data-oriented, immutable.** IR, app state, and resolved layout are plain
  immutable data. Every frame: `render(layout(ir(state)))`. No object retains
  state between frames except caches keyed by value.
- **Core is renderer-blind.** `ir/`, `layout/`, `state/`, `scene/` import nothing
  platform-specific — they must compile on the interp, JS, and hxcpp targets
  unchanged. Only `platform/web/` touches WebGL.
- **Events are intents.** The renderer reports hits (`Tap(nodeId)`,
  `TextInput(nodeId, char)`); reducers turn intents into new state. UI stays dumb.

## Progress (2026-07-28)

| Milestone | State | Gate |
|---|---|---|
| M0 scaffold | landed | `verify.sh m0` |
| M1 protocol | landed | `verify.sh m1` |
| M2 solver | landed | `verify.sh m2` |
| M4 CRUD + interaction | landed (before M3, see note) | `verify.sh m4` |
| M5 morph | landed | `verify.sh m5` |
| demo ladder: todo app | landed as a fixture, zero kernel changes | `verify.sh m5` |
| demo ladder: instagram | landed — cost the protocol one container (`dir: grid`) | `verify.sh m3` |
| M3 renderer | landed — WebGL2 SDF viewport, real MSDF text | `verify.sh m3` |
| M6 native proof | folded into every gate already (hxcpp runs the full suite) | `verify.sh m3` |
| M7 emit backends | landed — HTML + Svelte from one seam, IR unchanged | `verify.sh m7` |
| fidelity gate | landed — structure **and geometry** gated to 0.5px | `verify.sh m7` |
| M8 author-time canvas | landed — drag → IR edit → re-solve → re-emit, **with the surface** | `verify.sh m8` |
| publish | landed — seven apps + the executable IR spec as a static site | `verify.sh publish` |
| generation | landed — one sentence → a document the kernel accepts | `verify.sh publish` |
| studio 1–3: themes | landed — `app = document × theme`, one board, three themes | `verify.sh theme` |
| macOS app | landed — one window, one canvas, a template rail; `scripts/mac.sh` | `verify.sh publish` |
| `where` on derivations | landed — one collection, three statuses, two totals moving apart | `verify.sh publish` |
| studio 4–5: the tool is a document | landed — chrome as IR, navigation as morph, the Swift down to 143 lines | `verify.sh studio` |

`./scripts/verify.sh publish` — 1825 asserts, green on interp, node JS and hxcpp, plus
one browser smoke that reads the drawing buffer back, a scripted drag, a scripted
navigation of the studio itself, an emit run that writes every fixture out as real
source under `dist/`, and a fidelity pass in which the browser is checked against
the solver to within half a pixel — including `ledger-dragged`, the ledger after a
real drag, and the tool's own three chrome documents — and the assembly of `dist/`
into a publishable site of **fourteen apps** whose every link must resolve.

**Every milestone is landed.** What is left is the product, not the thesis — and
as of 2026-07-29 the product is a tool written in its own IR. One item of the
sequence remains open: **studio step 6, the HaxeUI export target** (`docs/STUDIO.md`),
one class behind the M7 seam, gated on structure and never on geometry.

## 1.0.0 — frozen

> **Describe an app → get a real web app you can keep editing: by prompt, by
> hand, or by drag.**

That is the whole scope, and it is frozen. The moat is not the GPU, not Haxe,
and not the number of backends: it is that the *document* survives being
regenerated, hand-edited and drag-edited in any order. Everything shipping today
generates code that is dead on arrival for the second edit.

Every step below is landed, and as of 2026-07-28 so is the last third of the
sentence: **by prompt** now works here too. `scripts/gen.mjs` takes one English
sentence, hands the model `docs/IR.md` verbatim as its system prompt, and lets
`tools/Check.hx` — the real parser, the real round trip, the real solver — decide
whether what comes back is an app, feeding its `(path, reason)` refusals back as
repair turns. `fixtures/trello.ir.json` is a kanban board written that way,
accepted on the first attempt, and it now sits in the emit list undistinguished
from the hand-authored fixtures. It paid for itself immediately: it was the first
document to use `borderWidth`, and the fidelity gate caught the browser laying
every card out 2px larger than the solver did. Five hand-written fixtures had
never found that. `~/Desktop/ir-experiment` still reaches the same protocol from
the other side; the two remain uncoupled, and wiring them is a stream of
documents rather than a milestone.

- **The studio** *(steps 1–3 landed, 4–6 specced)*. `docs/STUDIO.md` — the product session
  rather than the machine session: a theme as a second document
  (`app = document × theme`), widget toolkits labelled as exports rather than
  fidelity-gated targets, and the application's own chrome moved into the IR so
  navigation is the morph instead of a route change. Six steps, each with a gate;
  steps 1–3 are the style work and are worth doing first, because "same board,
  three themes, interpolating" is the demo that needs no explanation. **Steps 1–3
  landed on 2026-07-28**: `role` is part of the IR, resolved inside the one parser
  against a theme document; `fixtures/board.ir.json` is the generated board
  rewritten in roles and is byte-identical to the hand-authored one under
  `themes/default.json`; three themed boards ship in `dist/` from that single
  document, gated to the same half-pixel as every other app. The theme morph
  needed no code — both sides are the same document, so every id pairs.
  **Steps 4–5 landed on 2026-07-29** and they are the session where the tool
  stopped being a test harness. The chrome is three documents — a pose each for
  library, demo and editor — sharing one state and most of their node ids, emitted
  and fidelity-gated in `dist/` beside the eleven apps. Navigation cost **no new
  op, no new node type and no IR change**: the pose is a field of the state
  (`state.pose`, written by `set`), so the pose document is derived rather than
  chosen and the transition is the M5 interpolator over two solves of one store.
  `kernel.studio.Compose` then places the document you opened *into* the chrome's
  hole — two documents, one array of frames, one draw, still no nesting in the IR —
  so compressing the hole re-solves the app inside it. The macOS shell lost every
  widget it had (235 → 143 lines: a window, a menu, file access) because the rail
  it used to draw is now a document. What is left of the studio is step 6, the
  HaxeUI export.
- **M7 — emit backends** *(landed)*. One document, arbitrary output. HTML and
  Svelte prove the seam; Vue/React/Angular are one small class each, built on
  demand, not speculatively.
- **fidelity gate** *(landed)*. `scripts/fidelity.mjs` — the browser checked
  against the kernel, structure **and** per-node geometry, gated at 0.5px and
  worst-case 0.08px across all five apps. Gating the numbers rather than
  printing them cost three real bugs: emitted pages named a font they did not
  ship (one label sat 860px out), text stretched to fill its container where the
  solver sized it to content, and empty bindings reserved a line the page never
  drew. This is what makes the builder trustworthy rather than merely pretty.
- **M8 — the author-time canvas** *(landed)*. Drag a frame → IR edit → re-solve
  → re-emit. It needed nothing new from the IR, as predicted: `kernel.ir.Write`
  gives `Parse` an inverse, `kernel.author.Edits` is a closed edit vocabulary,
  and `kernel.author.Drag` is the only place in the kernel that reads geometry
  in order to *write* the document. Nothing in that vocabulary sets a position —
  a drag can only mean a structural change, which is what keeps an edited
  document a layout rather than a screenshot. The canvas *surface* (the drawn
  handles and drop highlights) is a viewport concern and is not the milestone;
  the semantics it would drive are, and they are gated on three targets plus the
  browser. **The surface landed afterwards** (`platform.web.Author`, `⌘E`): the
  drawn handles, the drop highlight, the slot line, and the document and its
  emitted source updating beside the canvas under the gesture. It is gated by
  `scripts/canvas.mjs`, which presses, drags, releases and undoes over the
  solver's real geometry and then asks whether the node was reparented — not
  whether the picture changed.
- **publish** *(landed)*. `dist/` is the site: five standalone apps, each
  shipping its own `app.ir.json` beside its outputs, plus `docs/IR.md` rendered
  at `spec.html`. The format is the asset, and a format nobody can read is not
  a format — so the spec is **executable**: every JSON block in it is run
  through the real parser on all three targets, and an untagged block fails the
  suite. What is left is a host, which is a decision about a URL rather than
  about the kernel.

Everything else — WebGPU, SSR/SSE, `screens`, Cassowary, native shells, more
frameworks — is a deferral line in `docs/DECISIONS.md` with the trigger that
unblocks it. They stay real; they stop being scope.

## Milestones (each gated by `scripts/verify.sh mN` — exit 0 or it isn't done)

### M0 — Scaffold (½ day)
- `haxelib newrepo`-style local setup: `build/interp.hxml`, `build/js.hxml`,
  `build/cpp.hxml`; `utest` as the test lib.
- `scripts/verify.sh m0`: compiles all three targets with an empty core + one
  smoke test. CI-shaped from the first commit.

### M1 — The Protocol: typed IR + validator
- Minimal geometric IR v0: `Frame` (column/row/stack containers, gap, padding,
  aspect-ratio, min/max, flex-grow), `Rect` (fill, corner radius, border),
  `Text` (content, size, weight), `Button`/`Input` (interactive leaves with ids),
  plus `state` bindings (`{"$bind": "todos"}` style collections) and `actions`.
- Parser: JSON → typed enums/ADTs (Haxe enums are the whole point here —
  impossible states unrepresentable). Validator with precise error paths.
- Fixtures: one hand-authored CRUD app IR (see M4 scenario) + invalid docs.
- **Verify:** unit tests — round-trip parse, every invalid fixture rejected with
  the right error path. Runs on interp target (fastest loop).

### M2 — The Solver: pure layout math
- `solve(ir, viewport) -> Array<ResolvedFrame>` — flexbox-subset + aspect-ratio +
  grid-matrix constraints resolved to absolute `{id, x, y, w, h, z, style}`.
- Text measurement stubbed behind a `Measurer` interface (fixed advance-width
  table in tests; real atlas metrics in M3) so the solver stays pure and testable.
- **Verify:** golden-geometry unit tests (exact expected x/y/w/h for fixtures at
  multiple viewport sizes), plus property checks: no overlap within a container,
  children contained in parents, determinism (same input → same output).
  This milestone is the heart of the thesis and it never needs a browser.

> **Order note (2026-07-28):** M4 landed before M3. M4 is core-only and unblocks
> the demo ladder, the morph, and the author-time canvas; M3 is the only
> browser-dependent milestone and nothing depends on it. `scripts/verify.sh`
> gates run `m0 m1 m2 m4 …` in that order.

### M3 — The Renderer: WebGL2 SDF viewport
- One draw architecture: instanced quads, per-instance SDF params. Shaders:
  rounded-rect SDF (fill/border/shadow), MSDF text from a **prebaked atlas**
  (generate offline with `msdf-atlas-gen` for one good editorial font; do not
  build a font pipeline in the PoC).
- Scene pass: `ResolvedFrame[] → command buffer → one/few instanced draw calls`.
- **Verify:** cheap first — command-buffer unit tests (frame N produces exactly
  these instances). One Playwright smoke: page loads, canvas gets a non-blank
  pixel hash, zero console errors. No hand-driven visual QA.

### M4 — CRUD + interaction: the app scenario
The demo app: **a records ledger** (title, amount, tag — deliberately "dense data
dashboard"-shaped to match the pitch). Full CRUD:
- **Create** — form with `Input` + `Button`, submit intent appends a record.
- **Read** — bound collection renders as list rows; derived total in a header stat.
- **Update** — tap a row → inline edit state; save intent replaces immutably.
- **Delete** — swipe/button intent removes; list re-solves and re-renders.
- Mechanism: hit-test resolved frames → intent → reducer → new state → new IR
  instance → solve → render. Store is a single immutable value; reducers are
  pure functions; every past state trivially keepable (undo for free — keep it).
- **Verify:** reducer unit tests (every CRUD path, undo), hit-test unit tests
  (point → correct node id at multiple viewports), one e2e: scripted
  create→edit→delete via synthetic events, assert final state + command buffer.

### M5 — The Morph (Demo B in miniature)
- Two IRs for the same state (dense ledger ↔ editorial layout). Morph = pair
  resolved frames by id, spring-interpolate x/y/w/h/radius/color per frame tick.
  Unpaired frames fade/scale in/out. State survives (same store, new IR).
- **Verify:** unit tests on the interpolator (endpoints exact, monotone spring
  settle, id-pairing rules), e2e: trigger morph, assert no dropped frames' worth
  of console errors and correct final geometry.

### M6 — The native compile proof (stretch, ~1 day)
- `build/cpp.hxml` compiles `ir/ + layout/ + state/` via hxcpp into a headless
  binary that runs the M1/M2/M4-reducer test suites natively.
- No Metal renderer in the PoC — the claim being validated is "identical core
  cross-compiles to native C++", and a green native test run proves exactly that
  for a fraction of the cost. Metal/Vulkan viewports are the *next* repo.
- **Verify:** `scripts/verify.sh m6` runs the full suite on interp, node (JS),
  and the cpp binary — three targets, one core, all green.

## Post-M5 demo ladder (fixtures, not kernel code)

Once M4 proves CRUD and M5 proves the morph, protocol breadth is proven by
**authoring new fixture apps** — zero kernel changes allowed, or the milestone
fails. In order of stress: **todo app** (pure CRUD, the ledger reshaped) →
**instagram clone** (media grid, aspect-ratio constraints, feed scroll) →
**twitter clone** (composer + timeline + counts). Each is one `*.ir.json`
document plus its reducer intents. Any capability gap they expose becomes a
specced IR change in `docs/DECISIONS.md`, never an app special-case. The
author-time canvas (drag a button, IR updates underneath) is the product goal
after that — it needs the M2 geometry + M4 hit-testing to invert pixels back
into constraint edits.

## What is explicitly out of scope (resist these)

- Font pipeline / arbitrary fonts (one prebaked MSDF atlas is enough).
- Accessibility tree, IME, scrolling physics beyond basic wheel/drag offset.
- The 500-viewport infinite canvas (Demo A) — it's a scale demo of the same
  command-buffer architecture; build it only after M5 proves the architecture.
- LLM generation loop — ir-experiment already has one; wire it up post-PoC.
- Any Swift/Kotlin wrapper work.

## Working agreements

- Verify cheap first: interp-target unit tests are the inner loop; browser only
  at M3+ smoke level. `scripts/verify.sh mN` is the only definition of done.
- Diffs stay surgical; each milestone lands as small verified steps.
- Decisions that change the IR contract get a line in `docs/DECISIONS.md`.
