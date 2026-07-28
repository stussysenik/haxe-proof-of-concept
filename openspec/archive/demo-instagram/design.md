# Design — `dir: "grid"`

## The choice: declared columns, not measured wrap

CSS-style `flex-wrap` breaks lines by *measuring* children against the
available main size. That would make a line break depend on text metrics, so
the same document could grid differently under two measurers — and the whole
thesis is that geometry is a pure function of the document.

`columns` is declared, so:

- a line break is a property of the document, identical on every target;
- cell width is arithmetic (`(inner - gap*(cols-1)) / cols`), not a search;
- `aspectRatio` resolves against a definite width, which is the reason the
  media grid is expressible at all.

## Intrinsic height needs the available width

A grid inside a column is stretched to the column's width, but the parent
computes children's main sizes (heights) *before* arranging them. A grid's
height depends on its width, so `size`/`contentSize` take one extra argument:
the available width, threaded down column chains only.

- `size(n, m, avail)` — `avail` is used by exactly one branch, the `Grid` case
  of `contentSize`. Every other node ignores it, so no existing geometry moves.
- A grid whose width is not yet definite (directly inside a `row`) measures as
  a single line. That is the honest degenerate answer, recorded as a known gap
  rather than papered over.

## Cell rules

- Children are placed row-major: index `i` sits at column `i % cols`, line
  `i / cols`.
- A cell is `cellW` wide. Its height is its own: explicit `height`, else
  `cellW / aspectRatio`, else its content height. A line is as tall as its
  tallest child; the next line starts after `gap`.
- `padding` and `gap` behave exactly as they do for row/column.

## What stays untouched

`ResolvedFrame` is unchanged, so the renderer, hit-tester and morph need no
new code — a grid produces the same flat array of boxes as anything else. That
is the actual claim being tested by this rung: a new layout capability costs
the solver and no one else.
