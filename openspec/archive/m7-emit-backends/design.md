# Design — emit backends

## The seam

```
Doc ──▶ Lower ──▶ El tree ──▶ target/Html   ──▶ index.html + css
                     │
                     └──────▶ target/Svelte ──▶ App.svelte
```

`Lower` does everything that is the same for every target: container direction,
gap, padding, sizing, colour, corner radius, border, the intrinsic metrics of
`Button`/`Input` read from `kernel.layout.Chrome`. That is ~90% of the work and
it happens once.

A target does only the four things frameworks actually disagree about:

| | Html (static) | Svelte |
|---|---|---|
| interpolation | resolve `Interp(path)` against `doc.state` | `{path}` |
| iteration | resolve `Repeat` against `doc.state`, emit N copies | `{#each xs as item}` |
| two-way bind | `value="…"` (inert) | `bind:value={…}` |
| event | `data-intent` attribute | `on:click={…}` |

Adding Vue or Angular is a new class filling in that column. That is the
showcase: we wrote the compiler, so the output stack is a choice.

## Why `Lower` must not expand

`kernel.layout.Expand` already turns a document into a bind-free, each-free
tree — and it is exactly wrong here. A framework target needs the *loop*, not
its unrolled result; `{#each todos as todo}` is the whole reason someone wants
Svelte output. So `El` keeps `Repeat` and `Interp` as nodes, and the static HTML
target is the one that chooses to resolve them.

This is also the honest split of the product claim: static HTML is the output
that works everywhere today; a framework component is the output that stays
alive under future edits.

## CSS strategy

One class per node, named from the node id (`head.title` → `.n-head_title`),
emitted into a stylesheet rather than inline `style` attributes. Inline styles
would be fewer lines here and worse output there: a stylesheet is what a human
would ship, what a designer can edit, and what a benchmark scores.

The IR's containers map to CSS almost 1:1, which is a useful check on the
protocol rather than a coincidence:

- `Row`/`Column` → `display:flex` + `flex-direction`
- `Grid(n)` → `display:grid; grid-template-columns:repeat(n,1fr)`
- `Stack` → `display:grid` with every child at `grid-area:1/1`
- `gap`, `padding`, sizing fields, `fill`, `cornerRadius`, `border*` → their
  obvious CSS counterparts

`Stack` is the only case where a parent contributes a declaration to its
children, so `Lower` passes the parent direction down one level.

## Colour is the target's taste, not the protocol's

`docs/DECISIONS.md` already records that `Button`/`Input` carry no style — the
IR owns their *metrics* (`Chrome`), a renderer owns their *look*. `Lower` is a
renderer, so it holds one small block of chrome colours, marked as taste. The
WebGL `Scene` holds its own. Neither leaks into the IR.

## Verification

Golden-string unit tests on interp, node and hxcpp — no browser. A string is
the cheapest possible assertion and the emitters are pure functions, so the
existing three-target suite covers them with no new machinery.

One structural test guards the seam itself: lowering a document that contains
an `each` must produce a tree still containing `Repeat`. If a future change
makes `Lower` expand, every framework target silently degrades to unrolled
markup, and only that test would notice.
