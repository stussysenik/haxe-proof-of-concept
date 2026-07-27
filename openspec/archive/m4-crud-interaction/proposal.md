# M4 — CRUD + interaction: documents become apps

## Why (and why before M3)

M2 proved geometry. What turns geometry into an *app* is the loop
`event → intent → new state → new geometry`. That loop is pure core: it needs
no browser, so it is cheaper to prove than the renderer and it unblocks
everything that matters — the demo ladder (todo / instagram / twitter as
fixtures), the morph (M5, which needs state to survive an IR swap), and the
author-time canvas (which needs hit-testing to invert pixels into edits).

M3 (the WebGL viewport) is deferred one slot. It is the only milestone that
needs a browser and an offline font atlas, and nothing else depends on it.
`ResolvedFrame` is already the renderer's whole input, so the deferral costs
no rework.

## The question this milestone answers

Where do reducers live? If apps ship Haxe reducer code, the kernel
special-cases every app and the product thesis dies. So: **the kernel ships a
closed vocabulary of state operations, and a document names them.** An app
stays one JSON document. An LLM streaming a document gets working CRUD for
free.

## What changes

1. **Action vocabulary opens up, and stays closed** — an action is still a
   name plus declared parameters, never an expression:
   `append`, `removeAt`, `replaceAt`, `loadAt`, `set`, `clear`.
2. **Derived state** — a `derived` block on the document with two reducers
   (`sum`, `count`) so a dashboard can show a live total without an expression
   language.
3. **Hit-testing** — `HitTest.at(frames, x, y)`: topmost frame containing a
   point, and its interactive variant. Point in, instance id out.
4. **Events → intents** — `Tap(frameId)` resolves to the frame's action;
   `TextInput(frameId, text)` writes through the input's `bind` path. The
   `each` indices in the instance id become the intent's path, so one template
   button deletes the right row.
5. **Store** — immutable state, full history from step one, `undo` as a
   consequence of that rather than a feature.
6. **`kernel.App`** — the whole loop in one place:
   `App.step(doc, state, event)` and `App.frames(doc, state, viewport, m)`.
7. **Ledger fixture** grows Update (tap a row to load it into the draft, save
   replaces it) and a derived total. Still zero kernel code for the app.

## Non-goals

Rendering (M3), morph (M5), scrolling, multi-select, drag. No expression
language — if an app needs arithmetic the answer is another named derivation,
specced in `docs/DECISIONS.md`.

## Acceptance

`./scripts/verify.sh m4` exits 0: every CRUD path plus undo as reducer tests,
hit-testing at three viewports, and one scripted end-to-end
(create → edit → save → delete) asserting both final state and final geometry —
on interp, node JS, and native cpp.
