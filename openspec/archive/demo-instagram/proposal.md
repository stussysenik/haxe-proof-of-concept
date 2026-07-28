# demo-instagram — the media grid

## Why

The demo ladder is how protocol breadth gets proven: each new app is one JSON
document, and the rule is **zero kernel changes, or the milestone found a real
gap**. The todo app cost exactly one op (`setAt`). Instagram is the next rung
because it stresses something the ledger and the todo app never did:

- a **media grid** — N items flowing into fixed columns, not one long line,
- **aspect-ratio** cells whose height falls out of the column width,
- a taller feed than the viewport (overflow stays visible; scrolling is still
  out of scope and stays out).

## What changes

Authoring it first surfaced one genuine inexpressibility: an `each` splays its
instances into the parent's single direction. A grid is not a row and not a
column, and faking one by chunking the state into an array-of-arrays would be
an app special-case — precisely what the ladder exists to forbid.

So the protocol grows by one container direction, and nothing else:

- `Dir` gains `Grid(columns)`; `"dir": "grid"` requires an integer
  `"columns" >= 1`.
- The solver places grid children row-major into equal columns
  (`cell = (inner - gap*(cols-1)) / cols`), one line per `columns` children,
  each line as tall as its tallest child.
- A cell's width is imposed by the grid, so `aspectRatio` finally has a
  definite side to resolve against: a square photo tile is `{"aspectRatio": 1}`
  and nothing else.

Everything else in the app is existing protocol: `each`, `append`, `setAt`,
`removeAt`, a `count` derivation.

The web viewport gains a one-line app switch (`?app=ledger|todo|instagram`) so
the ladder is visible in the browser instead of only in the test suite.

## Non-goals

- Images. There is no decode path and there will not be one in the PoC — a
  tile is a rounded box, the same way the font pipeline is one prebaked atlas.
- Scrolling / clipping. Overflow stays visible; that is a recorded protocol
  decision, not a renderer workaround.
- Wrapping as a general flex feature. `columns` is declared, not measured, so
  layout stays a single pass and geometry stays exactly predictable.

## Done when

`./scripts/verify.sh m3` exits 0 — the suite (interp, node, hxcpp) covers grid
geometry, the invalid-grid parse errors, and the instagram app end to end.
