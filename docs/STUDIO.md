# The Studio — one application

The kernel is done arguing. What is left is the product: **one surface where you
find a template, watch a demo, and edit the real thing, without ever changing
application.** This spec decides how that gets built, and it decides by finding
the three places where the answer is already a document.

The frozen 1.0.0 sentence does not move: *describe an app → get a real web app
you can keep editing: by prompt, by hand, or by drag.* Nothing here adds to it.
This is how it stops looking like a test harness.

---

## The three decisions

Everything below follows from these, and each one is the same move: **do not add
a subsystem, add a document.**

| Question | Decision |
|---|---|
| Where does visual style live? | A **theme is a second document.** `app = document × theme`. |
| How do you get from library to demo to editor? | **Navigation is the morph.** There are no screens, only interpolations. |
| Who draws the application's own chrome? | **The kernel does.** The rail is a document. The tool is written in its own IR. |

---

## 1. Theme — the design system as data

### The problem with what we have

`style` today is `fill`, `borderColor`, `cornerRadius`, `borderWidth` — literal
values, written per node. Two consequences we have already felt:

- The generated Trello board picked its own hex codes. It got lucky. Nothing in
  the loop can make a document *tasteful*, because taste is not a property of a
  single node — it is the relationship between all of them.
- A document is welded to its palette. `ledger` is dark and `trello` is light
  because two prompts said so, not because anything decided.

### The decision

A **theme** is a document of its own: a flat map of **role → style**. Nodes may
name a role instead of (or beside) literal style. Resolution happens once, before
layout:

```
resolve(document, theme) → document        // roles replaced by literal style
solve(resolved, viewport) → frames         // unchanged, still pure math
```

```json
{
  "type": "frame", "id": "card", "role": "surface.raised",
  "children": [{"type": "text", "id": "card.title", "role": "text.title"}]
}
```

```json
{
  "version": 0,
  "roles": {
    "surface.page":   {"fill": "#F1F2F4"},
    "surface.sunken": {"fill": "#EBECF0", "cornerRadius": 12},
    "surface.raised": {"fill": "#FFFFFF", "cornerRadius": 8, "borderWidth": 1, "borderColor": "#DFE1E6"},
    "text.title":     {"size": 24, "weight": 700, "color": "#172B4D"},
    "text.body":      {"size": 14, "weight": 400, "color": "#172B4D"},
    "text.muted":     {"size": 11, "weight": 400, "color": "#6B778C"},
    "accent":         {"fill": "#0C66E4", "cornerRadius": 6}
  }
}
```

Why this shape and not a stylesheet language:

- **It is the same trick as the morph.** One state, two layouts became one
  interpolation. One document, two themes is one map lookup. Both work because
  the thing in the middle is data.
- **It makes generation better without making the parser smarter.** The model
  names `surface.raised`; it does not invent `#FFFFFE`. A closed role list is a
  vocabulary, and this project's whole method is closed vocabularies.
- **It is the demo.** Same board, three themes, interpolating between them — that
  is a thirty-second video, and it is the morph we already own.

### The rules that keep it honest

1. **A literal `style` on a node always wins over its `role`.** Themes are
   defaults, not overrides — otherwise a document stops being self-contained and
   you can no longer read one and know what it is.
2. **Roles resolve before the solver runs.** The solver never learns what a theme
   is; the fidelity gate is untouched, because it still compares solved geometry.
3. **A role may set text `size` and `weight`.** That *does* change measured
   geometry — legitimately, because size has always come from content and sizing.
   Changing theme re-solves. It still never comes from `fill` or `borderWidth`:
   **paint may not move a box** stays absolute.
4. **An unknown role is a parse error with a path**, like everything else. A theme
   that does not cover a document is a broken pair, and it says where.
5. **The default theme is a file, not a fallback in code.** `themes/default.json`
   ships as a fixture and is gated like an app.

### Gate

`verify.sh theme`: role resolution is pure and total (same document × same theme
→ identical output on interp, JS, cpp); every fixture resolves against every
shipped theme; a document with no roles is byte-identical after resolution; the
emit and fidelity gates run on the *resolved* document, so the browser still
agrees with the solver to half a pixel.

---

## 2. Targets — familiar styles, and HaxeUI

Output targets are the cheapest thing this architecture sells: one class behind
the existing `emit` seam. That does not make them all equal, and the spec says so.

**Two tiers, and never confuse them.**

- **Fidelity-gated targets** — HTML and Svelte today. The kernel does the layout;
  the target draws absolute results; `scripts/fidelity.mjs` proves the browser
  agrees to 0.5px. These are the product claim.
- **Export targets** — HaxeUI, and any widget toolkit. **HaxeUI does its own
  layout.** Emitting to it means handing geometry to a second solver, and two
  solvers cannot agree to half a pixel by construction. It is still worth having
  — it is how a document becomes a native desktop app with real controls — but it
  ships **labelled as an export**, gated on *structure* (every node appears, every
  binding and action survives the round trip) and never on geometry.

Saying that out loud is the point. The moment an ungated target is presented like
a gated one, the fidelity claim — the thing that took three real bugs to earn — is
worth nothing.

**Forking HaxeUI to make it prettier is deferred.** It is a real toolkit with its
own theming system; making it match our design principles is a fork we would then
own forever. Trigger: someone needs native controls (menus, text fields with IME,
scrollbars) that the SDF canvas does not draw. Until then, the theme document
above buys the same "familiar styles" at a fraction of the weight — a Trello
theme, an editorial theme, a terminal theme are three JSON files, not three
toolkits.

---

## 3. The one surface — designed like a game UI

### The principle

A desktop application is a stack of windows over a document. A game UI is **one
composited surface that changes state** — nothing is over anything; everything is
part of the same frame, and transitions are motion, not replacement. We are
building the second one, and we can, because our entire renderer is one draw call
over resolved geometry.

### The six rules

1. **One surface, no modality.** Every pane is a region of the same canvas.
   Nothing floats over anything. Nothing dims a background.
2. **Navigation is interpolation.** Library → demo → editor is a morph of the
   same frames — pair by id, spring the numbers, fade the unpaired. The state
   survives, because it is the same store. There is no route, no unmount, no
   loading.
3. **Residue is filled.** Any space a pane does not claim belongs to its
   neighbour (`flexGrow`). Dead chrome is a bug — the layout must always sum to
   the viewport.
4. **The application can show everything it can do.** This is only possible
   because the vocabulary is closed: seven ops, six edits. A command surface you
   can show in full is worth more than a menu system you cannot. *Edited
   2026-07-29, when it was built:* the rail holds **navigation and the counts**;
   the **inspector column** in the editor pose lists all thirteen verbs. Thirteen
   labels in a row overflow a 1000px rail, and making them fit means grid cells
   narrower than their own min-content — which CSS refuses to shrink and the
   solver does, a fidelity divergence by construction. A column never overflows
   horizontally, and the inspector is where an author reads verbs anyway. The
   intent is unchanged; only which region carries it. See `docs/DECISIONS.md`.
5. **The chrome is a document.** The rail, the library, the inspector — all of
   them are `*.ir.json`, solved by the same solver, drawn in the same pass. The
   application is written in its own IR.
6. **Focus is the only mode.** One pane is focused; the others compress rather
   than disappear. Zoom is continuous, so you never lose your place.

Rule 5 is the load-bearing one, and it is not decoration. If the rail is AppKit,
then the application is a viewer with a canvas inside it, which is what the first
macOS build was and why it read as "for viewing." If the rail is a document, then
every improvement to the kernel improves the tool, the tool is the largest fixture
we own, and "you can build this in it" stops being a claim and becomes a
screenshot. **The library of templates is itself a template.**

### What the shell keeps

`native/mac` keeps exactly three things: the window, the menu bar, and file
access. It reads documents and calls `kernel.open`. Everything else it currently
draws moves into a document. This shrinks the Swift, which is the correct
direction for a repo whose core is renderer-blind.

### Gate

`verify.sh studio`: the chrome documents parse, solve and emit like any app; a
scripted navigation (library → open a template → edit → back) asserts **frame
pairing**, not pixels — the same node ids survive the transition, which is what
makes it a morph rather than a swap; the store is the same instance throughout.

*As built (2026-07-29), in two places, on purpose.* The semantics are in the unit
suite (`tests/studio/StudioTest.hx`) and therefore gated on **interp, JS and
cpp**: every pose parses against the theme, the three poses declare one state
byte-for-byte, the scripted navigation pairs the shell's ids and carries
`opened.title` across two transitions, and one undo walks back through a
transition. The surface is in the browser (`scripts/studio.mjs`), because only a
browser can answer whether a click on a card reaches `loadAt`: fourteen shell
nodes paired throughout, the opened document sitting at the hole's origin and
re-solving when the editor compresses it, and a tap at `app/new.add` appending a
row to the document in the hole instead of navigating the chrome. Both read
frame identity. Neither reads a pixel.

---

## Build order

Each step is landed only when its gate exits 0, and each is useful alone.

1. **Theme resolution** — *landed 2026-07-28*. `kernel/theme/Theme.hx` +
   `themes/default.json` + `verify.sh theme`. Resolution is a parameter on
   `Parse.parse(json, ?theme)`, not a second entry point, so roles are validated
   by the code that validates everything else.
2. **Three themes, one board** — *landed*. `fixtures/board.ir.json` (the generated
   board rewritten in roles) × {default, editorial, terminal}, published to
   `dist/` as three apps from one document — and `board × default` is
   byte-identical to the hand-authored `trello`, which is the claim as a string
   comparison.
3. **Theme morph** — *landed, and it cost no code*. Both sides are the same
   document, so every id pairs and nothing fades; the M5 interpolator did the
   whole job. Step 3 was a test.
4. **The chrome as documents** — *landed 2026-07-29*. `fixtures/studio-{library,demo,editor}.ir.json`
   × `themes/studio.json`: the head, the rail and the inspector are IR, solved by
   the same solver and **emitted, published and fidelity-gated as three apps in
   `dist/`** alongside the eleven others. The library's template list is an `each`
   over state, so the library of templates is itself a template. The Swift shrank
   from 235 lines to 143 and lost every widget — window, menu, file access, and one
   thing it gained because only the platform can do it: `Open Document…` straight
   into `kernel.open`.
5. **Navigation as morph** — *landed 2026-07-29*, `verify.sh studio`. And it needed
   **no new op, no new node type and no IR change**: the pose is `state.pose`,
   written by the same `set` any app uses, so the pose document is *derived* from
   the state and the transition is the M5 interpolator over two solves of one
   store. `kernel.studio.Session` is the whole of it. The step also bought the
   thing that makes the surface real rather than a picture of one:
   `kernel.studio.Compose` places the opened document into the chrome's hole —
   two documents, one array of frames, one draw, and **still no nesting in the
   IR**. A transition compresses the hole and the document inside re-solves into
   it, which is asserted in the browser (`scripts/studio.mjs`) rather than
   admired.
6. **HaxeUI export target**, labelled as an export. One class, structure-gated.
   **Still open** — the only step of this page that is. It is an afternoon and it
   is deliberately last, because it is the least load-bearing thing here: it adds
   an output, and outputs have been a solved seam since M7.

Steps 1–3 were the style session. Steps 4–5 were the application session, and the
tool now runs as `?app=studio` in the browser and as the macOS app's whole
content view. Step 6 remains.

## Deferred, with triggers

- **Forking HaxeUI for aesthetics** — trigger: native controls the canvas cannot
  draw (IME, real scrollbars, system menus).
- **Tiling / komorebi panes, bento grid of open documents** — a pane is a
  viewport and the kernel already solves any document at any viewport, so this is
  shell work with no IR change. Trigger: more than one document open at once is
  the thing being demonstrated. Rule 6 (focus, compress, never hide) is how it
  should be built when the trigger fires.
- **Animation authoring (Rive-shaped)** — the morph is a runtime capability, not
  an authoring surface. Trigger: someone needs to *author* a transition rather
  than get one for free.
- **Component/symbol reuse across documents** — genuinely tempting, genuinely a
  new subsystem (identity, override, instance). Trigger: two documents in the
  library that differ only by data.
