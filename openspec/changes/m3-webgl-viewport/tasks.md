# M3 tasks (not started)

- [ ] `src/platform/web/Scene.hx` + `tests/platform/SceneTest.hx` — resolved
      frames to an instance buffer, unit-tested on interp before any GL exists.
- [ ] Offline MSDF atlas (`msdf-atlas-gen`, one face); commit PNG + metrics JSON.
- [ ] `AtlasMeasurer implements Measurer`; assert its metrics against the atlas
      JSON. The solver must compile and pass unchanged.
- [ ] `src/platform/web/Gl.hx` — instanced quads, rounded-rect SDF + MSDF text.
- [ ] `src/platform/web/Viewport.hx` — canvas, DPR, pointer/key events into
      `HitTest` → `Store`.
- [ ] `build/web.hxml` (app entry, not the test main); `bin/web/index.html`.
- [ ] Playwright smoke: loads, non-blank pixel hash, zero console errors.
- [ ] `scripts/verify.sh m3` (suite on three targets + smoke) exits 0.
- [ ] Decisions recorded; commit `m3: the viewport — resolved frames on the GPU`;
      archive this change.
