# M2 design — expansion, measurement, and the layout rules

## Output shape

```haxe
enum Paint {
  PBox(style:Style);
  PText(text:String, size:Float, weight:Int, color:Int);
  PButton(label:String, action:Action);
  PInput(value:String, placeholder:String, bind:String);
}

typedef ResolvedFrame = {
  final id:String;   // instance id, unique within a solve
  final x:Float; final y:Float; final w:Float; final h:Float;
  final z:Int;       // emission index = painter's order
  final paint:Paint;
}
```

A flat array. Parents are emitted before children, so `z` is paint order and
also a containment order. Nothing in the array points at anything else — the
renderer, hit-tester, and morpher all consume it as plain data.

## Expansion (`Expand.expand(doc) -> Node`)

- `Bind(path)` resolves against `doc.state` by dot-walk (`draft.title`).
  Inside an `each` instance the prefix `item` addresses the current element and
  `index` its position. **Unresolved paths render as the empty string** — a
  partially-streamed document must still lay out.
- Numbers/bools stringify with `Std.string`; objects/arrays resolve to `""`.
- `Each(id, bind, template)` expands to one copy of `template` per element of
  the bound array, spliced into the parent's child list in place. A non-array or
  missing binding expands to zero children.
- Instance ids: `'<eachId>[<i>]/<templateNodeId>'`, applied to every node in the
  copied subtree, so ids stay unique and stable across re-solves (the morph in
  M5 and hit-testing in M4 both key on them).
- An `each` at the document root expands into a synthetic
  `Frame("#root", Column, 0, 0, {}, {}, instances)`.

## Sizing

`size(node)` = the node's own resolved size before flex distribution:

1. Content size:
   - `text` → `measurer.measure(text, size, weight)`, single line.
   - `button` → label measured at size 14 / weight 500, plus `2*12` horizontal
     padding; height `32`.
   - `input` → `160 x 32`.
   - `rect` → `0 x 0`.
   - `frame` → padding + (sum of children main sizes + `gap*(n-1)`) on the main
     axis, padding + max of children cross sizes on the cross axis.
2. `sizing.width` / `sizing.height` override the content size.
3. `aspectRatio` fills in a missing dimension from the present one
   (`w = h * ratio`); if both are present, both win and the ratio is ignored.
4. `minWidth`/`maxWidth`/`minHeight`/`maxHeight` clamp last. Min beats max when
   they conflict.

## Arrangement (`arrange(node, box) -> emits frames`)

The root box is `(0, 0, viewport.w, viewport.h)`.

For `frame(dir, gap, padding, children)` with box `(x,y,w,h)`:

- Emit the frame's own box with `PBox(style)`.
- `inner = (x+left, y+top, w-left-right, h-top-bottom)`, floored at 0.
- **row / column**: let *main* be x/w for `row` and y/h for `column`.
  - Base main size per child = `size(child)` on the main axis.
  - `free = inner.main - (sum(base) + gap*(n-1))`.
  - If `free > 0` and `Σ flexGrow > 0`, each child gets
    `base + free * flexGrow/Σ`. Otherwise bases are used as-is (overflow is
    allowed and visible — the solver never silently shrinks).
  - Cross size per child: a **container stretches** to `inner.cross`, a
    **leaf keeps its content size** — unless `sizing` makes the cross axis
    definite, which always wins. Clamped to `inner.cross`. Cross position is
    `inner.cross_origin` (align-start).

    This rule is load-bearing, not cosmetic: without stretch, a row nested in a
    column is only as wide as its content, so `flexGrow` inside it has no free
    space to distribute and every "push this to the right edge" layout silently
    collapses. Leaves are excluded so text and buttons keep tight boxes for
    hit-testing (M4) and for the author-time canvas.
  - Children are placed head-to-tail along main with `gap` between.
- **stack**: every child gets `inner` as its box, in document order, so later
  children paint on top.

Leaves emit exactly one frame each with their `Paint`. `rect` emits `PBox`.

## Purity invariants (tested)

- `solve` is total: any expanded tree, any viewport ≥ 0 → an array, no throws.
- Deterministic: same `(doc, viewport)` → identical array, every run, every
  target.
- Containment: every child frame is inside its parent's box, unless it
  overflows on the main axis (asserted only where the fixture does not overflow).
- No overlap among the direct children of a `row`/`column`.
