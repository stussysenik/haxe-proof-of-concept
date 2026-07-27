# M3 — The Renderer: WebGL2 SDF viewport  (READY — not started)

## State of the world when this was written (2026-07-28)

M1, M2, M4, M5 are landed and archived. `./scripts/verify.sh m5` is green with
449 asserts on interp, node JS and hxcpp. The core is renderer-blind and
complete enough that this milestone adds a *consumer*, not a redesign.

Everything the renderer needs already exists and is frozen:

```haxe
typedef ResolvedFrame = { id, x, y, w, h, z, paint, opacity }
enum Paint { PBox(style) | PText(text,size,weight,color) | PButton(label,action) | PInput(value,placeholder,bind) }
```

`kernel.App.frames(doc, state, viewport, measurer)` gives you that array.
`kernel.App.step` / `kernel.state.Store` close the loop. `kernel.input.HitTest`
turns a canvas coordinate into a frame id. `kernel.morph.Morph.at(a, b, t)`
blends two of those arrays. None of it needs to change.

## What is left to build

1. `src/platform/web/` — **the only** directory allowed to touch DOM/WebGL.
   - `Gl.hx`: context, instanced-quad program, one vertex buffer.
   - `Scene.hx`: `Array<ResolvedFrame> → instance buffer`. Pure and unit
     testable on interp — this is the part to test cheaply.
   - `Viewport.hx`: canvas sizing, DPR, event wiring
     (`pointerdown → HitTest.interactive → Store.dispatch(Tap)`,
     `keydown → TextInput`).
2. Shaders: rounded-rect SDF (fill, border, shadow) and MSDF text.
3. `AtlasMeasurer implements Measurer` — real advance widths from the atlas
   JSON. The solver does not change; this is the whole reason `Measurer` exists.
4. Font atlas: generate **offline** with `msdf-atlas-gen` for one editorial
   face, commit the PNG + JSON. Do not build a font pipeline.
5. `scripts/verify.sh m3`: the suite on all three targets, plus one Playwright
   smoke — page loads, canvas pixel hash is non-blank, zero console errors.

## Rules that still bind

- Nothing under `src/kernel/` may gain a platform import. If the renderer wants
  something from the core, the core exposes it as data.
- Command-buffer unit tests first (frame N produces exactly these instances);
  the browser check stays a smoke test. No hand-driven visual QA.
- A capability gap becomes a specced IR change in `docs/DECISIONS.md`, never a
  special case for a fixture.

## Known gaps this milestone will surface

- Text is single-line and drawn from the box's top-left; there is no alignment
  field in the IR yet. Adding one is a protocol decision.
- Overflow is visible by design — there is no clipping or scrolling. A list
  longer than the viewport will simply run off it.
