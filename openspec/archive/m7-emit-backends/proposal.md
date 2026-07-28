# M7 — Emit backends: the document becomes arbitrary source

## Why

Every milestone so far proved the kernel can *run* an app. None proved it can
*hand one over*. The demo ladder lives inside a WebGL canvas, which is the one
form of output nobody can ship, edit, or benchmark.

The product claim is that the IR is the truth and code is output. That claim is
untested while there is exactly one renderer. It also caps the product: the
paying market for generated UI wants HTML, React, Svelte, Vue — not a canvas.

## What changes

A document gains a second class of backend. Today's backend is a **runtime
renderer** (`ResolvedFrame[]` → GPU quads). This adds **code emitters**: the
same document lowered to source you can open, ship, and hand-edit.

- `kernel.emit.Element` — a framework-neutral element tree. The seam.
- `kernel.emit.Lower` — `Doc → El`, shared by every target. All the layout and
  style work happens here, once.
- `kernel.emit.target.Html` — static HTML + CSS. Binds and `each` resolved
  against `doc.state` at emit time.
- `kernel.emit.target.Svelte` — a `.svelte` component. Binds and `each`
  preserved as `{#each}` / `{value}` / `bind:value`.

Two targets, not one, because a single target cannot prove a seam — it only
proves an emitter. HTML and Svelte differ in exactly the four places a
framework backend ever differs (interpolation, iteration, two-way binding,
event dispatch), so shipping both is what makes "add Vue" a small, obvious diff
rather than a promise.

## What does not change

- The IR. No new node, no new op, no new field. If this milestone needs one,
  the seam is wrong.
- The kernel's renderer-blindness. `kernel/emit/` builds strings; it imports
  nothing platform-specific and compiles on interp, JS and hxcpp like the rest
  of the core.
- The WebGL viewport, which stays the interactive/author-time surface.

## Out of scope (deferred, with triggers)

- React/TSX, Vue, Angular targets — unblocked by this seam, built on demand.
- Multi-screen routing, SSR, SSE — needs `screens` + `navigate` in the IR.
- WebGPU, Cassowary, native shells.

## Success

`scripts/verify.sh m7` exits 0, and `fixtures/*.ir.json` become openable web
pages under `dist/` with no kernel special-casing of any app.
