# M3 tasks (landed)

- [x] `src/platform/web/Scene.hx` + `tests/platform/SceneTest.hx` — resolved
      frames to an instance buffer, unit-tested on interp before any GL existed.
- [x] Offline MSDF atlas (`msdf-bmfont-xml`, Inter Regular, ASCII, 512×256);
      PNG + metrics JSON committed under `web/atlas/` with provenance.
- [x] `AtlasMeasurer implements Measurer` over `BmfAtlas`; golden metrics asserted
      against the bake, and the solver proven unchanged across the swap.
- [x] `src/platform/web/Gl.hx` — instanced quads, rounded-rect SDF + MSDF text in
      one program.
- [x] `src/platform/web/Viewport.hx` — canvas, DPR, pointer/key events into
      `HitTest` → `Store`.
- [x] `build/web.hxml` (app entry, not the test main); `web/index.html`.
- [x] Playwright smoke: loads, non-blank drawing buffer read back, button chrome
      and glyph ink both present, zero console errors. Proven real by making it
      go red with glyph emission disabled.
- [x] `scripts/verify.sh m3` (763 asserts on three targets + smoke) exits 0.
- [x] Decisions recorded in `docs/DECISIONS.md`.
