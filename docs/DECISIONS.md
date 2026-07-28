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
- 2026-07-28 — **The IR carries no chrome for interactive leaves.** A `Button`/`Input`
  has no `style`, so their fill, radius and border are the *renderer's* taste
  (`platform.web.Scene`), not the protocol's. What both sides must agree on is
  only the metrics — those moved to `kernel.layout.Chrome` so the solver reserves
  exactly the space the renderer paints and hit boxes keep matching pixels.
- 2026-07-28 — One draw path, forever: an instanced unit quad with a per-instance
  `kind`. A rounded box and a glyph are the same quad through different branches of
  one fragment shader. A new primitive is a new `kind`, never a second draw call.
- 2026-07-28 — A frame whose `PBox` has neither fill nor border emits no instance.
  Containers are mostly invisible and drawing them would be thousands of no-op quads.
- 2026-07-28 — `Scene` (resolved frames → instance buffer) is pure and lives under
  `platform/web/` without importing DOM or GL, so the interesting half of the
  renderer is unit-tested on interp, node and hxcpp. The browser only ever has to
  prove the buffer reaches the GPU.
- 2026-07-28 — The font atlas is committed as the generator's BMFont JSON verbatim;
  normalisation to **em** lives in `BmfAtlas` and is pinned by golden metrics. A
  re-bake therefore fails a test instead of silently shifting every glyph.
- 2026-07-28 — `preserveDrawingBuffer` is forced by the smoke harness, never by the
  app: the browser check reads real pixels back without the renderer carrying a
  test-only flag into production.
- 2026-07-28 — **Known protocol gaps surfaced by M3, left open on purpose.** Text is
  single-line, left-aligned from the box origin (there is no alignment field in the
  IR); overflow is still visible, so there is no clipping or scrolling. Both are
  protocol decisions, and neither is a renderer workaround.
- 2026-07-28 — `Dir` gains `Grid(columns)` (`"dir": "grid"`, integer `columns >= 1`),
  found by authoring the instagram fixture: an `each` splays into one direction, so
  a media grid was inexpressible and chunking state into rows would have been an app
  special-case. Columns are **declared, never measured** — a line break is a property
  of the document, identical under any measurer on any target, and the cell width is
  arithmetic rather than a search.
- 2026-07-28 — A grid cell's width is imposed by the grid, which is what finally gives
  `aspectRatio` a definite side: a square tile is `{"aspectRatio": 1}` and nothing
  else. `size`/`contentSize` therefore take the available width; exactly one branch
  (the grid) reads it, so no other geometry moved. A grid whose width is not yet
  definite (directly inside a `row`) measures as a single line — the honest degenerate
  answer, recorded rather than papered over.
- 2026-07-28 — The web viewport picks its document with `?app=<name>` off a compiled-in
  ladder (instagram | ledger | todo). Swapping apps is a different string, not a
  different build — which is the whole claim, made visible.

- 2026-07-28 — **A document has two classes of backend.** A *runtime renderer*
  consumes `ResolvedFrame[]` (WebGL); a *code emitter* consumes the IR and
  produces source (`kernel.emit`). Both are backends of the same document — the
  IR gained nothing for M7, which is the test that the seam is in the right
  place. `kernel/emit/` builds strings only and stays renderer-blind like the
  rest of the core.
- 2026-07-28 — The emit seam is `kernel.emit.Element` — a framework-neutral
  element tree. `Lower` does everything targets share (direction, spacing,
  sizing, colour, chrome metrics); a target spells out only interpolation,
  iteration, two-way binding and event dispatch. Vue/React/Angular are that
  four-place diff, so output stack is a choice rather than an architecture.
- 2026-07-28 — **`Lower` must not expand.** `kernel.layout.Expand` unrolls
  `each` and resolves binds for the solver; emit deliberately does not reuse it,
  because a framework target needs the loop, not its result. Static HTML is the
  target that *chooses* to resolve, against `doc.state`, at emit time.
- 2026-07-28 — Emitted CSS is a stylesheet with one class per node id
  (`head.title` → `.n-head_title`), not inline styles: a repeated node is one
  rule, and the output is what a person would have written. Flex children carry
  `flex-shrink:0` because the solver never shrinks (overflow is visible) and CSS
  shrinks by default — without it the page contradicts the resolved layout.
- 2026-07-28 — A component has no frame instance ids, so a framework target's
  loop carries the row index (`{#each xs as item, i}` → `index: i`). The kernel
  reads that index off `rows[0]/…`; an emitted app has to be handed it, or every
  row's intent targets row zero.
- 2026-07-28 — Static HTML carries intents declaratively (`data-intent`,
  `data-p-*`) rather than inlining handlers. The op vocabulary is closed, so
  those attributes are all a listener needs — the page stays a description of an
  app, not a screenshot of one.
- 2026-07-28 — **Deferred with triggers** (so they stop being scope): React/Vue/
  Angular targets — on demand, one class each. A JS runtime for the op
  vocabulary — when an emitted app must be interactive (M8). `screens` +
  `navigate`, SSR/SSE — when a demo needs more than one screen. Cassowary —
  when the author-time canvas needs "keep this 16pt from that edge", and then as
  an *author-time* solver compiling to IR, never in the render path. WebGPU,
  native shells, Flash/games — no trigger yet.
- 2026-07-28 — Emitted `data-id` carries the *instance* id (`items[0]/item.title`,
  the kernel's own namespacing); the CSS class carries the *node* id. Found by
  designing the fidelity gate: without it every emitted row shared one identity
  and no canvas could tell row 2 from row 0. `El.Repeat` gained the `each` node's
  id to make it expressible; a framework target builds the prefix at run time
  from its loop index.
- 2026-07-28 — The emitted root gets `min-height: 100vh`. The solver hands the
  root the whole viewport; CSS would size it to content, and every geometry
  number downstream inherits that difference.
- 2026-07-28 — **Layout fidelity is a gate** (`scripts/fidelity.mjs`), and it is
  split by what it can honestly claim. *Structure* — every solved frame present
  in the page, children starting inside parents, flow siblings ordered and
  non-overlapping, declared gaps honoured — is measured entirely in the browser,
  so it is font-independent and gated hard. *Per-node geometry* is diffed against
  the solver's dump and **reported, not gated**, because the atlas measures Inter
  and the page falls back to whatever font the machine has. These are the
  solver's own M2 property tests re-asked of the real engine, which is what makes
  an author-time canvas trustworthy rather than merely pretty.
- 2026-07-28 — Every remaining geometry delta traces to one cause: the emitted
  page does not ship the font the atlas measured. Spacer widths, right-aligned
  text and content-driven root height are all downstream of text width.
  **Trigger to close it:** ship Inter as woff2 alongside the emitted page with an
  `@font-face`, then the geometry half of the gate can tighten to ~1px and be
  gated like structure. Until then the numbers are reported honestly rather than
  tuned to pass.
- 2026-07-28 — **The document is writable** (`kernel.ir.Write`). `Parse` gained
  an inverse, because a document that cannot go back to disk is a session, not
  a document — and "keep editing by prompt, by hand, or by drag" requires all
  three editors to write the same JSON. The written form is *canonical*: field
  order is spelled out rather than left to `Reflect.fields` (whose order is not
  portable), so the same document serialises byte-identically on all three
  targets, and writing an already-written document is a fixed point. Values the
  parser would have defaulted are omitted — a round trip must not inflate the
  file with zeros the app never declared.
- 2026-07-28 — **Author-time edits are a closed vocabulary** (`kernel.author.Edits`:
  `Move`, `Resize`, `SetGap`, `SetPadding`, `Insert`, `Delete`), for the same
  reason the state ops are closed. `Move` covers reorder *and* reparent because
  a drag is one gesture; `index` is a slot in the parent's children as they
  stand, so a drag that ends where it started is a no-op rather than a churn.
  **Nothing in the vocabulary sets a position** — `x/y` are outputs of the
  solver and there is no absolute positioning to invert them into, so a drag can
  only ever mean a structural change. A refused edit is *reported* (`EErr`)
  rather than being silently inert like a state op: a tap in a running app must
  never fail loudly, but "you cannot drop that there" is something the canvas
  has to be able to show.
- 2026-07-28 — **A drag on an `each` instance edits the template.** Resolved
  frames carry instance ids (`items[0]/item.title`); an instance is not
  something the document contains, so the edit lands on the template and every
  row changes with it. Reordering the rows themselves is a *state* op, which M4
  already owns. Consequence for the drop target: an `each` is one child of its
  parent however many boxes it draws, so it collapses to the span its instances
  cover — otherwise a drop into a grid of tiles would hand back a slot that does
  not exist.
- 2026-07-28 — **The level you point at is the level you edit.** A drop lands in
  the innermost container under the point and the slot is chosen among *that*
  container's children: pointing at a row's gap or padding reorders the row,
  pointing inside one of its children edits that child. One rule, no modes and
  no tuned edge bands. A forgiving edge affordance is a *viewport* concern — the
  canvas snaps the point before asking — which keeps the affordance where it can
  be seen and the semantics where they can be tested.
- 2026-07-28 — A resize writes a *base* size, not a final one: a node that also
  declares `flexGrow` still grows. An author edit adds a constraint to the
  system rather than overruling it, which is what makes an edited document
  behave like a layout instead of a screenshot. Text has no `sizing` in the IR
  at all — its box is its content — so `Resize` on a text node is refused rather
  than quietly inventing a field. **Deferred with trigger:** handle-drag resize
  (pixel delta → base size) needs the *declared* size, not the resolved one, to
  be meaningful under `flexGrow`; build it when the canvas grows handles.
- 2026-07-28 — The fidelity gate covers `ledger-dragged`, which is not a fixture
  but the ledger *after* a real drag, emitted by `tools/Emit.hx`. The browser is
  asked whether the edited document lays out the way the solver says it does —
  the only honest way to know a canvas can be trusted with the second edit. Its
  deltas are in the same font-driven family as the hand-authored apps, with no
  structural disagreement.
- 2026-07-28 — **The spec is executable.** `docs/IR.md` is the published format,
  and a spec that drifts from the parser is worse than no spec: it makes the
  format look readable while quietly lying. So every JSON block in it is
  extracted and run through the real parser by `tests/ir/SpecTest.hx`, on all
  three targets — documents must parse, and the blocks tagged `ir:reject $.path`
  must be rejected at exactly that path, which pins the error paths the doc
  advertises as debuggable. An **untagged** JSON block fails the suite, so
  nothing in the spec can be merely plausible.
- 2026-07-28 — **Every app publishes its document.** `dist/<app>/` now carries
  `app.ir.json` beside `index.html`, `App.svelte` and `frames.json` — the
  canonical write of the same document the page was emitted from. The format is
  the asset; an app you cannot re-open is a screenshot of one. This also removes
  the special case where only `ledger-dragged` shipped its source.
- 2026-07-28 — **`dist/` is the site.** Every app is a standalone page with no
  runtime and no build step, so publishing is copying a directory.
  `scripts/site.mjs` adds only what a directory of pages lacks — a way in and
  the spec, rendered from the same `docs/IR.md` the suite checks — and then
  gates it: every link the front door publishes must resolve on disk or
  `verify.sh publish` exits 1. **Deferred with trigger:** no host, domain or
  deploy step lives in this repo; the artefact is static and portable, so wire
  one up when there is a URL to own, not before.
- 2026-07-28 — **Geometry is gated, not reported.** The fidelity gate used to
  check structure and merely print per-node deltas, because the numbers were
  unusable: the emitted page named `Inter` and shipped nothing, so the browser
  measured whatever the machine had and one label sat 860px from where the
  solver put it. A page now carries the face it was measured with, inlined as a
  `data:` URI (`kernel.emit.Face`, 5.8 KB subset to the atlas charset), states
  its own line height rather than letting the browser round a font's ascent to
  whole pixels, and sets `font-synthesis: none` so a 600-weight heading is not
  smeared bold and widened past what the solver measured. Worst delta across all
  five apps is now **0.08px**, and `scripts/fidelity.mjs` fails above 0.5px.
  A canvas promises that the box you drag is the box that ships; until this, the
  gate could not tell whether that promise held.
- 2026-07-28 — **A leaf keeps its own size; only containers stretch.** That was
  already the solver's cross-axis rule (`Layout.crossSize`), but CSS stretches
  every flex item alike, so emitted text filled its container: the same pixels
  drawn, a different box, and a canvas puts its handles on the box. `Lower`
  now writes the rule down as `align-self: start` on every non-container child.
- 2026-07-28 — **Empty text has no box.** A binding that resolves to `""` used
  to reserve a full line height, while CSS generates no line box for empty
  inline content — so a blank checkmark pushed everything below it a line out of
  true. `Layout.contentSize` now measures empty text as zero. This is a layout
  contract change: an unresolved binding occupies nothing until it resolves.
- 2026-07-28 — **Targets render derived state.** `Html`/`Svelte` resolved
  bindings against `doc.state`, which does not contain the fields the document
  computes — so the ledger's total emitted as an empty box while the solver had
  laid out its width. Both now render `App.initial(doc)`, the same state the
  solver resolves against. **Deferred with trigger:** the Svelte runtime still
  does not re-derive after a dispatch; wire that when the runtime ships.
- 2026-07-28 — **The canvas surface, and the mode it needs.** M8 landed the
  semantics of a drag and deliberately left the drawn half out. It is in now,
  entirely under `src/platform/web/` — `Author.hx` holds the transient gesture
  state and turns `Drag.drop`'s answer into what you see: the frame under the
  cursor, the ghost of what you hold, the container that would receive it, and a
  slot line for where in that container it would land. **Nothing it holds
  survives the drop.** The drop yields an `Edit`, the edit yields a document,
  and the document is the only thing that persists — a canvas keeping its own
  model of the layout beside the document is the failure this project exists to
  avoid. Two consequences worth naming: the grabbed frame is never drawn at the
  pointer, because a drag here cannot mean "put it at these coordinates"; and
  dropping into one row highlights *every* row, because the edit is to the
  template. **Run and author are separate modes** (`⌘E`), because a press cannot
  be both an intent and a grab without guessing, and a canvas that guesses
  misfires on every other click.
- 2026-07-28 — **One undo stack over data and layout.** `Store.history` now
  remembers the document alongside the state, and `Store.withDoc` swaps a
  document under the state the app is already in. Both follow from the same
  claim: at author time typing and dragging are the same kind of event, so ⌘Z
  must mean "undo the last thing I did" and not "undo the last thing of one
  particular kind". The state surviving a layout edit is the demonstrable half —
  a layout you rearranged is still the app you were using, not a reload of it.
- 2026-07-28 — **Generation: the spec is the prompt, the kernel is the referee.**
  `scripts/gen.mjs` turns one English sentence into a document. The system prompt
  is `docs/IR.md` **verbatim**, not a summary of it — a summary is a second
  source of truth about the format, and the second source is the one that rots.
  Because that page is already executable (`tests/ir/SpecTest.hx` runs every JSON
  block in it through the real parser on all three targets), what the agent is
  told and what the kernel enforces cannot drift apart: they are one file, and
  the suite fails when they diverge. The model is not trusted and does not need
  to be — `tools/Check.hx` is the referee, and it asks the three questions that
  actually matter in the three ways they can fail: does it **parse** (a
  `(path, reason)` pair, which is what a repair turn can act on — "invalid" is
  not actionable), does it **round trip** (a document that cannot go back to disk
  is a session, not a format), and does it **solve** (well-formed is not the same
  as being an app). Refusals are fed straight back as the next turn. This is why
  the generator is ~150 lines rather than a schema-constrained decoder: the IR is
  recursive — a frame contains frames — and constrained JSON decoders reject
  recursion, so a strict parser with a good error path beats a grammar that
  cannot express the format. **The network is never in the gate's path.** What is
  gated is the generated *document*, committed as a fixture and replayed like any
  hand-authored one; `fixtures/trello.ir.json` is in `Emit`'s app list
  undistinguished from the rest, because that is the claim — a generated document
  is a document.
- 2026-07-28 — **A border is paint, not layout.** The first generated app was
  also the first to use `borderWidth`, and the fidelity gate immediately caught
  the browser laying every card out 2px larger in each axis than the solver said.
  The solver has never measured a border; the spec files `borderWidth` under
  **Style** beside `fill`, not under **Sizing**. So the emitters were wrong, not
  the solver: `Lower` now writes `box-shadow: inset` rather than `border`, which
  paints identically, clips to the corner radius, and does not move geometry.
  `box-sizing: border-box` does not save this — it only binds when a width is
  declared, and a card sized by its content has none. Worth naming as the
  general rule: **`style` may never affect a box's size.** That is what keeps one
  document laying out the same under the solver, the browser and the SDF
  renderer. Five hand-authored fixtures never found this; a document written by
  something that had only read the spec found it on the first try, which is the
  argument for keeping a generator pointed at the gate.
- 2026-07-28 — **Properties are the same closed vocabulary as the drag.**
  "Adjust its properties" needs no new IR: `SetGap`, `SetPadding` and `Resize`
  are the whole of what an inspector can offer, because everything else about a
  box is an output of the solver rather than a field. `trello-tuned` is the
  generated board after three such edits, emitted and held to the same half-pixel
  as everything else. The inspector *panel* is a viewport concern and follows the
  same order M8 used: semantics gated on three targets first, surface after.
- 2026-07-28 — **Deferred: a macOS shell. Trigger — someone needs to run it
  without a browser window.** Priced honestly, because "build the Mac app" is two
  very different purchases. A **Metal viewport** is a second renderer — the SDF
  pipeline written again against a different API — and PLAN.md is right to keep
  it out of the PoC; it is the next repo, not a milestone here. A **WKWebView
  shell** around the canvas that already works is roughly a day, needs zero
  kernel change, and produces a signable `.app`. hxcpp already compiles the core
  natively and is green in every gate, so the native compile path is not the open
  question — the viewport is. Take the shell when the demo needs to be an icon in
  the dock; take Metal only when a real constraint (frame budget, no browser at
  all) demands it.
- 2026-07-28 — **The macOS shell, taken. The trigger fired: "someone needs to run
  it without a browser window."** Built as priced — a WKWebView around the canvas
  that already works, no kernel change, an ad-hoc-signed `.app` (`scripts/mac.sh`,
  `native/mac/MatrixCanvas.swift`). Two things were learned by doing it. First,
  `file://` is not an origin WebKit will let a page fetch siblings from: the MSDF
  atlas came back blocked and the canvas drew a blank window. The fix is a
  `WKURLSchemeHandler` serving the bundle under `kernel://` — same bytes, a real
  origin, still no server and no port. Second, and the reason this is a decision
  rather than a build script: **a shell is chrome, not a second loop.** The first
  version was a popup listing seven emitted pages, which is a browser with the
  address bar removed — every switch was a page load, and the running app was
  thrown away to show another one. That is viewing, not an application. What
  replaced it is a template rail beside **one** canvas: picking a template hands
  its document to the running kernel and the canvas *becomes* that app. The
  Metal viewport stays deferred; the expensive half of "native" was never the
  part the demo needed.
- 2026-07-28 — **One way in: `Viewport.open(json)`, exposed as `window.kernel.open`.**
  The shell needed to hand the canvas a document, and the honest way to do that is
  one entry point that is the real parser — it answers `"ok"` or the same
  `(path, reason)` a fixture fails with, so a broken template fails identically to
  a broken generation and says where. This is the seam every future shell uses
  (a rail, a generator prompt, a dropped file); adding a second loader would mean
  two definitions of "a document the kernel accepts", and the second one always
  rots. Recorded in `CLAUDE.md` as the entry/exit map: templates, `gen.mjs`, drags
  and hand edits are entries; pixels, HTML, Svelte, `frames.json` and the
  round-tripped document are exits; nothing else opens a loop.
- 2026-07-28 — **`fixtures/trello.ir.json` regenerated against a fuller sentence.**
  The first generated board was accepted by the gate and still not plausible:
  content-width columns, a collapsed empty list, clipped cards. Nothing was wrong
  with the kernel — the *prompt* had not said what a board looks like. The
  rewrite (equal `flexGrow` columns, `minHeight`, column and card fills, a real
  composer) came back accepted on the second attempt, one repair turn for a
  duplicate id, and it is 45 frames against the old 24. Worth naming because it
  is the failure mode of generation gates in general: **the gate proves a document
  is an app, never that it is a good one.** Taste is in the prompt; correctness is
  in the parser. Do not move either into the other.
- 2026-07-28 — **Deferred with triggers** (priced against the existing seam, so
  they stop being scope): (a) **tiling / komorebi-style window chrome** — magic
  split, residue-filling panes, a bento grid of open documents, a bottom bar
  holding every command. This is a *shell* feature: it needs no IR change,
  because a pane is a viewport and the kernel already solves any document at any
  viewport. Trigger — more than one document open at once is the thing being
  demonstrated. (b) **Prolog-style decisioning in the validator** — the current
  parser is a hand-written recursive validator with exact error paths, which is
  what makes repair turns work; a rule engine only earns its weight when
  constraints become *relational* (this field is legal only if that one is).
  Trigger — a validation rule that cannot be expressed as a path check. (c) **A
  numerics/Fortran-shaped math core** — the solver is flexbox-subset arithmetic
  on plain floats and is already exact to 0.03px against the browser. Trigger — a
  constraint solver (Cassowary, springs under load) whose numerics are the
  bottleneck. (d) **Lean4 proofs over the reducers** — the properties worth
  proving (determinism, containment, no-overlap, round trip) are today property
  tests on three targets. Trigger — a property that testing cannot cover
  exhaustively and that a wrong answer would silently corrupt. (e) **Importing
  cargo/GitHub template packs as generation assets** — templates are already just
  documents in `fixtures/`, so an import is a converter, not a milestone.
  Trigger — a source of templates whose format the IR can actually express.
- 2026-07-28 — **A theme is a second document; `app = document × theme`.** Written
  up in full as `docs/STUDIO.md`, recorded here because it touches the IR
  contract. Nodes may carry a `role` naming an entry in a theme's role map; roles
  resolve to literal style *before* the solver runs, so the solver never learns
  what a theme is and the fidelity gate is untouched. Four rules keep it honest: a
  literal `style` on a node beats its `role` (a document must stay readable on its
  own); an unknown role is a pathed parse error like everything else; a role may
  set text `size`/`weight` — which legitimately re-solves, since size has always
  come from content and sizing — but **paint still may not move a box**; and the
  default theme is a shipped file, never a fallback in code. The reason to do it
  this way rather than as a stylesheet language: it is the same trick as the
  morph. One state / two layouts worked because the thing in the middle was data;
  one document / two themes works for the same reason, and it makes generation
  better without making the parser smarter — the model names `surface.raised`
  instead of inventing a hex code, which is this project's whole method (closed
  vocabularies) applied to colour.
- 2026-07-28 — **Widget-toolkit targets are exports, not fidelity-gated targets.**
  HaxeUI is worth having behind the emit seam, but it does its own layout, so
  emitting to it hands geometry to a second solver and two solvers cannot agree to
  half a pixel by construction. It ships labelled as an **export**, gated on
  structure (every node present, every binding and action surviving the round
  trip) and never on geometry. Named as a decision because the failure mode is
  presentational: the moment an ungated target is shown like a gated one, the
  0.5px claim — which cost three real bugs to earn — is worth nothing. **Deferred
  with trigger:** forking HaxeUI to match our design principles is a fork we would
  own forever; trigger is native controls the SDF canvas cannot draw (IME, real
  scrollbars, system menus). Until then a theme document buys "familiar styles"
  at a fraction of the weight.
- 2026-07-28 — **The application's chrome is a document, and navigation is the
  morph.** The macOS rail is AppKit today, which is exactly why the first build
  read as "for viewing": a viewer with a canvas inside it. The direction is the
  inverse — rail, library and inspector become `*.ir.json`, solved by the same
  solver and drawn in the same pass, so the tool is written in its own IR and the
  library of templates is itself a template. Navigation between library, demo and
  editor is then frame pairing plus interpolation (M5), not a route change: the
  store is the same instance and no node unmounts. This is what makes the surface
  read like a game UI rather than a stack of windows, and it is testable in the
  way that matters — the studio gate asserts that node ids survive a transition,
  not that pixels changed. The shell keeps three things only: window, menu bar,
  file access.
- 2026-07-28 — **Creation-suite ambition (Rive / Blender / Rhino / FreeCAD /
  Unreal-first pages / an MCP surface): priced, split three ways, none of it a
  milestone.** The ask is that this becomes the one creation surface — 3D assets,
  engine-grade rendering, and a kernel-first MCP everything talks to. Written down
  because it is individually reasonable, which is exactly what makes it the
  project's failure mode. The honest pricing has three tiers, and they are not
  the same kind of thing:
  (a) **The MCP surface is nearly free and is the real one.** `tools/Check.hx` is
  already the referee — the real parser, the real round trip, the real solver,
  answering `(path, reason)` — and `tools/Emit.hx` is already the exit. An MCP
  server is a wrapper over those two binaries: zero kernel change, no new
  vocabulary, no second loader. Trigger — an agent other than `scripts/gen.mjs`
  needs to author or edit documents. Until then `gen.mjs` proves the same loop
  with less surface.
  (b) **3D/embedded content is one leaf, and it is an export.** The solver's job
  ends at a box; a model, a canvas, a video or a Rive scene is content the solver
  must reserve space for and must never lay out. That is one node type (an opaque
  `Embed` reserving a sized box) plus one line per target — the same shape as
  HaxeUI: **structure-gated, never fidelity-gated**, because the thing inside the
  box has its own renderer and two renderers cannot agree to half a pixel. Blender,
  Rhino, FreeCAD and Unreal then sit *outside* the loop as asset producers feeding
  that box, which costs the kernel nothing. Trigger — a document that genuinely
  needs a box whose content the kernel does not draw.
  (c) **An engine as the viewport is a second product, not a feature.** Handing
  the frame to Unreal (or to Blender's renderer) means geometry, state and input
  live somewhere the document does not — which is precisely the arrow the
  entry/exit map forbids. It does not get built here. It gets built the way
  `~/Desktop/ir-experiment` was: a separate system reaching the *same protocol*
  from the other side, sharing documents and no code. Trigger — the protocol is
  stable enough that a second runtime is a validation rather than a fork of
  attention. Nothing above moves the frozen 1.0.0 sentence.
  Reference offered for (c), kept here so the source outlives the session:
  <https://www.youtube.com/watch?v=5VOTfkBfgCI> ("Unreal Engine websites").
- 2026-07-28 — **Provenance: we generate our own observations; the asset is the
  prompt, not somebody's corpus.** Recorded because it is a constraint on how
  generation may ever be improved, not a passing remark. What this project has
  learned is *how to talk to a model well enough that the gate accepts what comes
  back* — the sentence, the system prompt (`docs/IR.md` verbatim), and the
  `(path, reason)` repair turns. That is our own observation, produced here, and
  it stays that way: **no third-party dataset, no scraped corpus, no training on
  anyone else's data.** The data we accumulate is the data this loop emits —
  documents, refusals, repair transcripts, solved geometry — all of it generated
  by running our own kernel against our own fixtures. This is a legal and an
  engineering position at once, and they happen to agree: a corpus is a liability
  you must defend, whereas a referee (the real parser, on three targets) is an
  asset that improves every prompt for free. It also restates the earlier line
  from the other side — **the gate proves a document is an app, never that it is a
  good one; taste is in the prompt, correctness is in the parser** — so the place
  to invest is the prompt and the vocabulary it names, which is precisely why
  themes are roles and not hex codes.
- 2026-07-28 — **"Everything AST from day one, engines switchable" — already the
  architecture, and here is where the seams are.** Recorded because the ask names
  the thing this repo actually built, and naming it wrong later would cost the
  claim. There is no AST *layer* to add: the document already is one (typed Haxe
  enums, closed node set, closed op and edit vocabularies), which is exactly why
  it survives being regenerated, hand-edited and drag-edited in any order. What
  "switchable" already means, concretely, is three named seams and no more —
  `kernel.emit.target.*` (a target is one class over lowered elements),
  `kernel.layout.Measurer` (text metrics, the only thing the solver asks the
  outside world), and the viewport (`platform.web`, `native/mac`), which consumes
  `ResolvedFrame[]` and gives nothing back but intents. Anything that plugs in
  plugs into one of those three or it is not a plug-in.
  The distinction the ask still needs: a **renderer** is switchable because it is
  an exit (pure function of the document); an **engine that owns state** — physics,
  a game loop, a simulation — is not, because it would hold state the document
  does not, which is the one arrow the entry/exit map forbids. The honest form of
  "physics" here is therefore the same as the honest form of 3D: an opaque box
  the kernel reserves and does not draw (deferred above, with its trigger), or a
  second runtime reaching the same protocol from outside, the way `ir-experiment`
  does. Minimalist and powerful is the correct instinct and it is already spent:
  the leverage came from closing the vocabularies, and every future engine is
  cheap *because* nothing was left open. Further references offered:
  <https://www.youtube.com/watch?v=HfwfR2f32wM>.
- 2026-07-28 — **Themes landed: `role` joins the IR, resolved inside the one
  parser.** `docs/STUDIO.md` steps 1–3. A theme is a document
  (`{version, roles: {name → style}}`, `kernel.theme.Theme`), and resolution is a
  parameter on `Parse.parse(json, ?theme)` rather than a second entry point —
  there is still exactly one thing that decides whether a document is a document.
  Roles splice into the raw node *before* the walk, so a themed document is
  validated by the same code and the same `(path, reason)` errors as a literal
  one; a bad colour in a theme fails at `$.…style.fill`, where every bad colour
  fails. Paint keys land only in `style`; `size`/`weight`/`color` land on the text
  leaf. A `role` with no theme is an error rather than an ignored field, because a
  document separated from its theme is a broken pair and silence is how one ships.
  Gated by `verify.sh theme`: `fixtures/board.ir.json` is the generated Trello
  board rewritten in roles, and against `themes/default.json` it comes back
  **byte-identical to the hand-authored board** — `app = document × theme` stated
  as a string comparison. `theme-repaint` differs from the default in paint alone
  and solves to identical geometry, so "paint may not move a box" is numbers
  rather than a sentence. Three themed boards ship in `dist/` from one document
  and are held to the same 0.5px fidelity as everything else (worst 0.04px). The
  theme morph needed no code at all: both sides are the same document, so every
  id pairs and nothing fades — step 3 was a test, which is what "the same trick as
  the morph" was supposed to mean. **Known consequence:** a round trip writes the
  *resolved* document, so roles do not survive `Write` today. Trigger to fix —
  the author-time canvas needs to edit a themed document and keep its theme.

- 2026-07-28 — **The design substrate is a theme corpus, not an inspiration
  folder — and the role vocabulary must close before it can grow.** The ask: build
  a library of good frontend/design reference (Mobbin-style) so generation is not
  "cooking empty" and so there is something to charge from. Priced against the
  seam rather than added as a milestone. Screenshots cannot enter the loop — the
  entry/exit map has exactly one way in for a document, and a PNG is not a
  document. The only artefact of taste this kernel can consume is a **theme**
  (`{version, roles: {name → style}}`), so the library is `themes/*.json` plus the
  logic that picks one. That is also the sellable unit: a theme is data, it is a
  pure function of nothing, and it repaints every document without moving a box
  (already gated by `theme-repaint`). Two consequences:
  **(1) Close the role list.** `themes/{default,editorial,terminal}.json` already
  share the same 10 roles (`surface.{page,sunken,raised}`,
  `text.{title,heading,body,small,caption,muted}`, `accent`) — by convention, not
  by the parser. Until a theme is *required* to define exactly that set, a corpus
  is not interchangeable: document A × theme B may hit a missing role at parse
  time, and "any theme works on any document" is the whole product claim. Closing
  it is a check in `kernel.theme.Theme` (~20 lines) and a table in `docs/IR.md`;
  the generator then names roles from a fixed list, which is the same closed
  vocabulary trick as `Op`/`Edit`. Trigger to do it: the second contributed theme,
  or the first generated one.
  **(2) Source legally, mechanically.** Do not scrape Mobbin/Dribbble — the value
  is in screenshots we cannot execute and the terms forbid it. Published, licensed
  token sets convert to a 10-role theme by hand in minutes and carry real taste:
  Radix Colors, Tailwind, GitHub Primer, IBM Carbon, Material, Atlassian, Shopify
  Polaris, USWDS. Reference imagery stays *outside* the repo as a mood input to
  authoring; only the resulting theme document lands. **Deferred, not built:** no
  theme beyond the three shipped until (1) lands, because an open vocabulary makes
  every added theme a future migration.

- 2026-07-28 — **Every fixture is the same app, and the missing piece is a
  predicate on derivations — not a new milestone.** The ask: stop demoing todo
  lists, where a record has one state, and demo business/financial documents where
  a record moves through 2–3 states and the numbers react. The diagnosis is
  literal — `todo`, `instagram`, `trello`, `ledger` all have state of the shape
  `{list, draft}`, and `ledger` is a todo with a decimal field. `trello`'s three
  columns are three separate lists, so moving a card is remove+append rather than
  a transition on a record. Priced against the seam, three findings:
  **(1) The transition verb already exists.** `setAt` writes a field on a record
  at an index, so `status: open → paid` needs no new `Op`. The status vocabulary
  ("open/paid/overdue") is per-document data, never kernel vocabulary — the kernel
  must not learn what an invoice is.
  **(2) The gap is that `Count`/`Sum` have no predicate.** Every business document
  is one list partitioned by status and summed per partition: outstanding vs paid,
  spent vs remaining, in vs out. `sum of records field amount` yields one number,
  so that document is currently inexpressible — which is why every fixture came
  out a list. The fix is an optional `where` on the two existing derivations
  (`{"op":"sum","of":"invoices","field":"amount","where":{"field":"status","is":"open"}}`)
  — one field in `DerivedEntry`, one filter in `Derive.items`, plus `Parse`/`Write`
  and the `docs/IR.md` table. It does **not** grow the op list, so `Derive`'s own
  rule (a third op is a protocol decision, not a convenience) is untouched.
  **(3) Scalar arithmetic between derived keys stays deferred.** `tax = subtotal ×
  rate`, `balance = income − expenses` need an op reading two keys, and that is the
  door to an expression language — the one thing `derived` exists to avoid. It is
  mostly unnecessary: two `where`-partitions of one list give a split without
  arithmetic. Trigger to revisit: a document that needs a *rate* (tax, interest,
  percentage) rather than a partition — at which point it is a named binary op over
  two keys, still not an expression language.
  Fixture to follow (1)+(2): one document where clicking a row moves it between
  three statuses and two totals move in opposite directions. That is the demo that
  needs no caption.

- 2026-07-28 — **A generative combinator layer is the right answer to
  determinism — above the IR, at author time, never in the document.** The ask:
  write the generative machinery *pre-AI* — macros, composites, a way of solving —
  so the model only picks surface-level choices and composes down the tree, rather
  than emitting a whole recursive document and being graded afterwards. Agreed on
  the substance. Today `scripts/gen.mjs` asks for ~200 lines of recursive JSON and
  validates post hoc, repairing up to five times against `tools/Check.hx`; validity
  is a property of every token. A combinator layer collapses the error surface to
  *"a choice not in the enum"*, which is the same trick as `Op` and `Edit` applied
  to generation. It also explains why every fixture came out a list: nothing above
  the node level exists to choose *from*.
  **The shape.** A small algebra of composites — `list(of, row)`, `board(columns)`,
  `form(fields)`, `stats(derivations)` — each a pure function down to IR. The
  existing analogue is `emit/Lower.hx`: one closed set deterministically lowered to
  another. This is that same move one level *up*. The model then emits a choice
  tree of depth 2–3 (which composite, which fields, which role, which partition),
  not a document.
  **The hard rule that keeps it from becoming a second format:** a composite is an
  **author-time expansion, never a document node.** It expands before anything is
  written; the file on disk is always plain IR; `Write` never sees it. A macro that
  survived into the document would be a second way in and would break the round
  trip — the one property the whole system rests on. So it lives beside `gen.mjs`,
  outside the gate, and what ships is still the generated document, replayed
  deterministically like any hand-authored app.
  **Honest cost and status.** This is a real layer (~150–300 lines), not the "one
  class, ~80 lines" that most new directions price at, and it is **not** required by
  the frozen sentence — `gen.mjs` already turns a sentence into an app the gate
  accepts. It buys determinism and taste, not capability, and it is worth the most
  *after* the theme corpus and the `where` predicate land, because those supply the
  choices it would compose. **Keep the escape hatch:** raw IR + validator stays, or
  the generator can only ever make apps someone anticipated. Composites are the
  default path, not the only one.

- 2026-07-28 — **"Unreal Engine on the web" — already answered; see the switchable-
  engine entry above.** The distinction stands unchanged: a **renderer** is
  switchable because it is an exit (a pure function of the document); an **engine
  that owns state** — a game loop, physics, a simulation — is not, because it would
  hold state the document does not, the one arrow the entry/exit map forbids. The
  honest forms remain the two already recorded: an opaque box the kernel reserves
  and does not draw, or a second runtime reaching the same protocol from outside,
  as `ir-experiment` does. On the commercial point: what is defensible here is not
  matching an engine's rendering — it is that the **document is data**, so an app
  can be generated, themed, forked and round-tripped. The sellable units are the
  protocol and the theme corpus, not the rasteriser. Recorded so the next session
  does not re-open it as a milestone.

- 2026-07-28 — **Literature review is now a step, and its first pass corrected
  us twice.** `CLAUDE.md` gained § *Check the literature before inventing a
  protocol*: anything touching the IR contract, the generator, or a seam gets
  sourced before it gets decided, and the findings land in `docs/RESEARCH.md` with
  the disagreements kept — a review that only confirms was not done. First pass
  (`docs/RESEARCH.md` §1, verified) lands three corrections, none of which we
  would have found by reasoning:
  **(1) `scripts/gen.mjs`'s stated rationale is half false.** Its header claims
  constrained decoders cannot express recursion. CFG-based decoders (SynCode,
  XGrammar's pushdown automaton, llama.cpp's mutually-recursive `json.gbnf`) do it
  by construction; only the *regex/FSM* lineage cannot, and JSON **Schema** mode is
  depth-capped and `$ref`-fragile. The comment should be corrected to say that, not
  deleted — the decision it defends is still right, for a better reason.
  **(2) The better reason: masked decoding has a measured quality cost.** Park et
  al. (NeurIPS 2024) prove per-token masking distorts the distribution — grammatical
  but low-likelihood output; Tam et al. (EMNLP 2024) measure reasoning decline under
  format restriction. That, not recursion, is why validate-and-repair earns its
  place. **It also constrains the combinator layer:** composites must arrive as an
  in-context grammar plus a deterministic expander, never as a masked decoder, or we
  import this cost to solve a problem `tools/Check.hx` already solves.
  **(3) `ATTEMPTS = 5` is folklore.** Olausson et al. (ICLR 2024) find self-repair
  gains modest once cost is counted, and credit the *verifier* rather than the loop;
  Huang et al. find intrinsic self-correction degrades accuracy. Our pathed
  `(path, reason)` is exactly the external verifier they credit, so the loop is
  sound — but no source shows five productive rounds. Change pending: **1–2 repairs,
  then resample from scratch**, since independent samples beat further repair on the
  same transcript.
  **The sharpest objection to combinators, recorded against ourselves:** an invented
  `list()/board()/form()` vocabulary is zero-resource, while the model's prior over
  JSON UI trees is enormous, and LLMs are measurably worse on low-resource DSLs
  (Joel et al., TOSEM 2025). Shrinking the output space and moving off-distribution
  pull in opposite directions. So the combinator layer must be **measured against
  the existing free-form path**, not assumed to beat it — that benchmark is now part
  of its cost.
  **Still unsourced** (`docs/RESEARCH.md` §2–3, agents killed by a spend limit):
  combinator algebras and library learning (SPJ's *Composing contracts*, SKETCH,
  DreamCoder), macro expansion vs. re-editability, design-token levels and their
  licences, incremental computation for `derived`. The token-licence question in
  particular gates the theme corpus and is unanswered.

- 2026-07-28 — **`where` — a predicate on a derivation, and the fixture that
  needed it.** Built, not deferred: the entry above priced it as one field in
  `DerivedEntry`, one filter in `Derive.items`, plus `Parse`/`Write` and the
  `docs/IR.md` table, and that is exactly what it cost. `"where": {"field":
  "status", "is": "open"}` restricts the collection a `sum` or `count` reads;
  absent means the whole collection, so every existing document is unchanged.
  Three things were held to on purpose. **The op list did not grow** — `Derive`'s
  own rule (a third op is a protocol decision, not a convenience) is untouched,
  and the state vocabulary did not grow either, because a status transition is
  `setAt` writing one field on one record, which has existed since M4.
  **String equality is the whole predicate** — no comparison operators, no
  conjunction, no arithmetic between derived keys; each of those is a step into
  the expression language `derived` exists to avoid, and the deferral above still
  holds with its trigger (a document needing a *rate* rather than a partition).
  **A record missing the field belongs to no partition** rather than to all of
  them, so partitions never overlap and the sum of the parts is meaningful.
  `fixtures/invoices.ir.json` is the document that was inexpressible before:
  four invoices across three statuses, three totals, and a tap that moves money
  from one to another. It is in the emit list, the fidelity gate and the site
  beside the rest.

- 2026-07-28 — **The fidelity gate now says when it nearly failed.** Adding
  `invoices` put a 30px numeral on screen and the browser/solver delta jumped
  from ~0.03px, where the whole corpus has always sat, to 0.44px against a 0.5px
  gate. It is not a new bug and not the predicate's fault: the atlas and the
  woff2 that ship together disagree on exactly one glyph, `5`, by 0.015 em — a
  known and documented artefact mismatch (`web/atlas/README.md`), invisible until
  a document set a five in large type. The error scales with type size, so the
  same document at 34px would have failed. What was wrong was not the number but
  that **a 0.44px pass and a 0.03px pass printed identically**. `scripts/fidelity.mjs`
  now flags any app whose worst delta exceeds 60% of the tolerance and prints it
  as a percentage of the gate. The asset itself is untouched: re-baking the atlas
  or re-subsetting the face is font-pipeline work, explicitly out of scope, and
  the trigger to do it is a document that legitimately needs type large enough to
  cross the line. **The general rule this bought:** a gate that only ever prints
  pass or fail hides its own margin, and a margin that is invisible is a
  regression scheduled for a future session that will blame the wrong change.

- 2026-07-28 — **The generator's repair loop now follows the evidence: two
  repairs, then resample.** `docs/RESEARCH.md` §1 left two corrections pending
  and both are applied. **(1)** The header of `scripts/gen.mjs` claimed a
  constrained grammar "cannot express recursion." That is false in general — a
  frame containing frames is a textbook CFG and CFG-based decoders execute it —
  so the comment now states the true, narrower reasons: JSON-*Schema* mode is
  depth-capped and `$ref`-fragile, and masked decoding carries a measured
  quality cost (Park et al., NeurIPS 2024; Tam et al., EMNLP 2024). The decision
  it defended was right; the reason given for it was not, and a false rationale
  in a load-bearing comment is worse than none, because the next session builds
  on it. **(2)** `ATTEMPTS = 5` was unpriced folklore. It is now `SAMPLES = 2 ×
  (1 + REPAIRS = 2)`: two repairs against one transcript, then the transcript is
  discarded and the model is asked again from scratch, because an independent
  sample is not carrying the refused document in its context (Olausson et al.,
  ICLR 2024). Roughly the same call budget, spent where the evidence points.
  **Verified without the network.** `URL_CHAT` now honours `$CEREBRAS_URL`, so
  the loop was driven against a stub serving scripted refusals: the transcript
  grows 2 → 4 → 6 messages across the repairs and resets to 2 on the resample,
  and exhaustion exits non-zero naming the last pathed refusal. The referee in
  that run was the real `tools/Check.hx`. Control flow is the part of a generator
  that has bugs in it and the part a paid endpoint makes untestable; one env var
  buys it back.

- 2026-07-29 — **Navigation is a field of the state, so there is no router.**
  Studio steps 4–5 landed and the mechanism is smaller than the spec's own
  vocabulary suggested. The application's chrome is three documents — one per
  **pose** (`fixtures/studio-{library,demo,editor}.ir.json`) — that share their
  state and their derivations and most of their node ids. Which pose is live is
  not a variable any class owns: it is `state.pose`, written by the same `set` op
  every app uses, so **the pose document is derived from the state rather than
  chosen beside it**. Three consequences fall out and none of them is code: a rail
  button is an ordinary `Button` firing an ordinary intent; the document that
  follows is a map lookup; the transition is `Morph.at` over two solves of the one
  store, which the kernel has owned since M5. **Zero new ops, zero new node
  types, zero IR changes** — `kernel.studio.Session` is 130 lines of which the
  load-bearing part is one function, `settle`, and `Vocabulary.OPS` is untouched.
  The one non-obvious rule is in `settle`: the transition is measured from the
  document *on screen* to the one the state now asks for, not from the one the
  incoming store happens to carry. That distinction is the whole of undo — history
  restores state and document together, so an undo across a transition would
  otherwise arrive already aligned and read as a cut instead of playing backwards.

- 2026-07-29 — **`Store.retarget`: a document swap that remembers nothing.**
  `withDoc` is the author-time swap and it records history, because a drag is an
  edit. A pose change is not: the change was already recorded when the state
  field was written, and remembering the document as well makes one ⌘Z walk
  backwards through a transition nobody made. `retarget` is the same swap without
  the history entry, and the invariant that justifies it is stated where it is
  enforced (`Session.settle`): `doc == poses[state.pose]`, always, on every entry
  point.

- 2026-07-29 — **The hole: two documents, one frame, and still no nesting in the
  IR.** The studio's demo and editor poses leave an ordinary `Frame` whose id the
  shell knows (`studio.stage.hole`). The document being worked on is solved at the
  size of that hole and *translated into it* — `kernel.studio.Compose`, 60 lines,
  renderer-blind. This is deliberately **not** a node type. An app is not a child
  of the chrome, the chrome cannot address it, and neither document knows the
  other exists; placing a document is addition over resolved geometry, which works
  for exactly the reason the morph works. Ids are namespaced with the same `/` the
  kernel already uses for `each` instances, and that prefix is the whole of the
  routing rule: a tap whose id starts with `app/` belongs to the document in the
  hole, everything else to the chrome. Composition happens *after* the morph, so a
  transition compresses the hole and the document inside re-solves into it — which
  is the moment the surface stops being a picture of a tool.

- 2026-07-29 — **Rule 4 of `docs/STUDIO.md` moved the vocabulary off the rail.**
  The spec said the bottom rail holds everything the application can do. Written
  out, that is 7 ops + 6 edits = 13 labels in a row, and at a 1000px viewport they
  overflow the rail — which the fidelity gate correctly refuses (a child that
  starts outside its parent). Making them fit means a grid whose cells are
  narrower than their own min-content, and CSS grid will not shrink below
  min-content while the solver will: a divergence by construction. So the rail
  keeps navigation and the counts (`7 ops · 6 templates`, bound to derivations),
  and the **inspector column** in the editor pose lists all thirteen verbs in
  full — a column never overflows horizontally, and the inspector is where an
  author actually reads them. The rule's intent is intact: the command surface is
  still shown in full, still because the vocabulary is closed. `docs/STUDIO.md`
  rule 4 is edited to say so rather than left to be discovered.

- 2026-07-29 — **A document may only use characters the face can measure.**
  Authoring the studio's own chrome introduced an em dash into a bound string and
  the fidelity gate failed at 9.69px against a 0.5px tolerance — the solver
  measured a glyph the ASCII atlas does not carry while the browser fell back to
  a different face for that one character. The fixture was rewritten in ASCII.
  This is the fifth real bug the fidelity gate has caught and the second found by
  a *new document* rather than by new code, which is the argument for keeping the
  tool inside the same gate as the apps. **Deferred, with a trigger:** the parser
  does not yet refuse a document whose text the measurer cannot resolve. It
  should, and the error has an obvious path and reason — but a non-ASCII document
  is a font-pipeline question (`PLAN.md` out-of-scope), and the honest fix is a
  wider atlas plus a `Measurer` that reports a missing glyph rather than a
  silently-wrong advance. Trigger: the first document that legitimately needs a
  character outside ASCII — a currency symbol, a name, any non-English string.

- 2026-07-29 — **The macOS shell shrank from 235 lines to 143, and lost every
  widget.** The `NSTableView` rail, its cell factory, its selection delegate, the
  status `NSTextField` and the `NSVisualEffectView` sidebar are gone; the window's
  content view is the canvas. What is left is the window, the menu, and file
  access — `docs/STUDIO.md`, "What the shell keeps" — plus one thing it gained
  that only the platform can do: **Open Document…**, an `NSOpenPanel` whose result
  goes straight to `kernel.open` and whose only report is the parser's own
  `(path, reason)`. This is the direction of travel for a repo whose core is
  renderer-blind: every improvement to the kernel now improves the tool, because
  the tool is the largest fixture we own.
