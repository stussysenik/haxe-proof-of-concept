# The IR — v0

A document is a JSON value. The kernel interprets it; it never special-cases any
app built from it. Everything an app *is* — its layout, its data, its behaviour —
is in the document, and the document survives being regenerated, hand-edited and
drag-edited in any order. That property is the point of the format.

This page is executable. Every JSON block below is extracted and run through the
real parser on all three targets by `tests/ir/SpecTest.hx`, so an example that
stops being true fails the build. Untagged JSON blocks are rejected by that test
on purpose: nothing here is allowed to be merely plausible.

## The smallest app

```json ir:doc
{
	"version": 0,
	"root": {
		"type": "frame",
		"id": "root",
		"dir": "column",
		"padding": 24,
		"gap": 12,
		"children": [
			{"type": "text", "id": "title", "content": "Hello", "size": 28, "weight": 700}
		]
	}
}
```

## Document

| field | required | meaning |
|---|---|---|
| `version` | yes | must be `0`. A document declares the protocol it was written against. |
| `root` | yes | the root node. |
| `state` | no | initial app state: plain JSON, owned by the store. Defaults to `{}`. |
| `derived` | no | declared derivations, applied in order after every step. Defaults to `[]`. |

`state` is data, not a schema — the kernel does not type it. Bindings that do not
resolve render empty rather than failing, so a half-streamed document still lays
out.

## Nodes

Every node has a `type` and an `id`. Ids are non-empty and unique **across the
whole document**; they are how the solver, the hit-test, the emitters and the
edit vocabulary all agree on which thing is which.

There are six types, and there is no seventh without a protocol decision.

### `frame` — the only container

```json ir:node
{
	"type": "frame",
	"id": "toolbar",
	"dir": "row",
	"gap": 8,
	"padding": {"top": 8, "right": 12, "bottom": 8, "left": 12},
	"sizing": {"flexGrow": 1},
	"style": {"fill": "#F4F4F5", "cornerRadius": 8},
	"children": []
}
```

| field | default | meaning |
|---|---|---|
| `dir` | — | `row`, `column`, `stack`, or `grid`. Required. |
| `columns` | — | required when `dir` is `grid`: a whole number ≥ 1. |
| `gap` | `0` | space between children. |
| `padding` | `0` | a number for all four edges, or `{top,right,bottom,left}`. |
| `sizing` | `{}` | see [Sizing](#sizing). |
| `style` | `{}` | see [Style](#style). |
| `children` | — | required array, possibly empty. |

`stack` layers its children at the same origin. `grid` flows row-major into
`columns` equal columns — the column count is **declared, never measured**, so
the same document grids identically under any measurer on any target.

### `rect`

A box. `{"type": "rect", "id": …, "sizing": …, "style": …}` — no children, no
content. Use it for rules, swatches, and media placeholders.

```json ir:node
{"type": "rect", "id": "divider", "sizing": {"height": 1}, "style": {"fill": "#E4E4E7"}}
```

### `text`

```json ir:node
{"type": "text", "id": "total", "content": {"$bind": "total"}, "size": 16, "weight": 600, "color": "#111111"}
```

| field | default | meaning |
|---|---|---|
| `content` | — | a literal string, or `{"$bind": "<path>"}`. Required. |
| `size` | `14` | point size. |
| `weight` | `400` | `100`–`900` in steps of `100`. |
| `color` | `"#111111"` | `#RRGGBB`. |

A text node has no `sizing`: its box is its content. That is why `Resize` on a
text node is refused rather than quietly inventing a field.

### `button`

```json ir:node
{
	"type": "button",
	"id": "add",
	"label": "Add",
	"action": {"intent": "append", "target": "records", "from": "draft"},
	"sizing": {"width": 96}
}
```

`action` names one op from the [vocabulary](#the-op-vocabulary) and supplies
exactly that op's parameters — no more, no fewer. Every parameter is a string.

### `input`

```json ir:node
{"type": "input", "id": "draft.title", "bind": "draft.title", "placeholder": "Title", "sizing": {"flexGrow": 1}}
```

Typing writes straight through `bind` into state; no action is involved. An
input inside an `each` binds to `item.…`, which has no meaning outside its
instance, so it is inert in v0 — per-row editing goes `loadAt` → draft →
`replaceAt`.

### `each` — bound collection

```json ir:node
{
	"type": "each",
	"id": "rows",
	"bind": "records",
	"template": {
		"type": "frame",
		"id": "row",
		"dir": "row",
		"gap": 8,
		"children": [
			{"type": "text", "id": "row.title", "content": {"$bind": "item.title"}},
			{"type": "text", "id": "row.amount", "content": {"$bind": "item.amount"}}
		]
	}
}
```

`each` instantiates `template` once per element of the bound array. An instance
is *not* something the document contains: it exists only in the resolved output.
So an author edit aimed at an instance lands on the template and every row
changes with it, while reordering the rows themselves is a state op.

## Values

### Sizing

`width`, `height`, `minWidth`, `maxWidth`, `minHeight`, `maxHeight`, `flexGrow`,
`aspectRatio`. All are optional; an absent field is unconstrained, which is not
the same as zero. All must be ≥ 0, and `aspectRatio` must be > 0.

There is **no `x` or `y`**. Position is an output of the solver, and the format
has nowhere to write one — which is what keeps an edited document a layout
rather than a screenshot.

### Style

`fill`, `borderColor` (`#RRGGBB`), `cornerRadius`, `borderWidth` (≥ 0). Absent
means unstyled.

**Style never affects size.** A border is paint: the solver does not measure one,
and neither may any target — the HTML backend draws it as an inset shadow rather
than a CSS `border` precisely so that a bordered box is exactly as big as an
unbordered one. Size comes from [Sizing](#sizing) and from content, and from
nowhere else. This is what lets one document lay out identically under the
solver, the browser and the GPU renderer.

### Roles and themes — `app = document × theme`

A **theme** is a second document: a flat map of **role → style**. A node may name
a `role` instead of writing style out literally.

```json ir:theme
{
  "version": 0,
  "roles": {
    "surface.raised": { "fill": "#FFFFFF", "cornerRadius": 8, "borderWidth": 1, "borderColor": "#DFE1E6" },
    "text.title": { "size": 24, "weight": 700 },
    "text.muted": { "color": "#6B778C" }
  }
}
```

```json ir:role
{ "type": "frame", "id": "card", "role": "surface.raised", "dir": "column", "children": [
  { "type": "text", "id": "card.title", "role": "text.title", "content": "Setup project repo" }
] }
```

A role sets `fill`, `cornerRadius`, `borderWidth`, `borderColor` (which land in
the node's `style`) or `size`, `weight`, `color` (which a text leaf carries
itself). Nothing else — the list is closed, and an unknown property is rejected
where it is written.

Five rules, and they are the whole feature:

1. **A literal value on a node beats the role.** Themes are defaults, never
   overrides, so a document can still be read on its own.
2. **Roles resolve before the solver runs.** The solver never learns what a theme
   is, and geometry is gated exactly as it was.
3. **A role may set `size` and `weight`**, which legitimately re-solves — size has
   always come from content and sizing. It may never set anything else that
   moves a box: **paint may not move a box** is unchanged.
4. **An unknown role is a parse error with a path**, and so is a `role` on a
   document parsed without a theme. A document and its theme are a pair; a
   separated pair fails loudly rather than silently losing its style.
5. **The default theme is a file** — `themes/default.json` — never a fallback in
   code.

```json ir:reject $.root.role
{ "version": 0, "root": { "type": "rect", "id": "r", "role": "surface.raised" } }
```

### Paths

State is addressed by dot-path: `draft.title`, `records`. Inside an `each`,
`item` addresses the current element and `index` its position. A path that does
not resolve yields nothing rather than an error.

## Behaviour

### The loop

```
state' = step(doc, state, event)      # event is Tap(id) or TextInput(id, text)
frames = solve(doc, state)            # pure: same inputs, same geometry
```

Nothing is retained between calls. Undo is keeping the previous value.

### The op vocabulary

An action's `intent` must be one of these, and it must supply that op's
parameters exactly. A malformed app fails at load, not at tap time.

| intent | parameters | effect |
|---|---|---|
| `append` | `target`, `from` | push a copy of the value at `from` onto the array at `target`, then blank `from` |
| `removeAt` | `target` | remove the item the tap came from |
| `replaceAt` | `target`, `from` | replace the item the tap came from with a copy of `from`, then blank `from` |
| `loadAt` | `target`, `into` | copy the item the tap came from into `into` |
| `set` | `target`, `value` | set `target` to the literal `value` |
| `setAt` | `target`, `field`, `value` | set one `field` of the item the tap came from |
| `clear` | `target` | blank the scalar fields of the object at `target` |

"The item the tap came from" is the `each` index carried by the resolved frame's
id, outermost first. Those ops are inert outside an `each`, as they are on an
out-of-range index: a tap in a running app must never fail loudly.

There is no expression language. A new capability is a new named op — a protocol
decision, written down — never a script embedded in a document.

### Derivations

Values a document declares instead of storing, recomputed after every step.

```json ir:doc
{
	"version": 0,
	"root": {"type": "text", "id": "total", "content": {"$bind": "total"}},
	"state": {"records": [{"amount": "12.50"}, {"amount": "3.25"}]},
	"derived": [
		{"key": "total", "op": "sum", "of": "records", "field": "amount"},
		{"key": "count", "op": "count", "of": "records"}
	]
}
```

`derived` is an array, not an object, because these run in declaration order and
object key order is not portable. `sum` totals in integer cents so every target
prints the same string.

| field | required | meaning |
|---|---|---|
| `key` | yes | where the result is written in state. Bind to it like any other value. |
| `op` | yes | `sum` or `count`. A third op is a protocol decision, not a convenience. |
| `of` | yes | the collection to read. |
| `field` | for `sum` | the field to total. |
| `where` | no | `{"field": …, "is": …}` — derive over the items whose `field` equals `is`, as a string. Absent means the whole collection. |

`where` is what makes a business document expressible. Without it a collection
has exactly one total under it, so every document comes out a list; with it, one
collection partitioned by status gives outstanding against paid, and a record
moving between them moves two numbers in opposite directions. The transition
itself needs no new verb — it is `setAt`, writing one field on one record.

```json ir:doc
{
	"version": 0,
	"root": {"type": "text", "id": "open", "content": {"$bind": "open"}},
	"state": {
		"invoices": [
			{"amount": "1240.00", "status": "open"},
			{"amount": "2100.00", "status": "paid"}
		]
	},
	"derived": [
		{"key": "open", "op": "sum", "of": "invoices", "field": "amount", "where": {"field": "status", "is": "open"}},
		{"key": "paid", "op": "sum", "of": "invoices", "field": "amount", "where": {"field": "status", "is": "paid"}},
		{"key": "openCount", "op": "count", "of": "invoices", "where": {"field": "status", "is": "open"}}
	]
}
```

String equality is the whole of the predicate, and deliberately so: comparison
operators, conjunction, or arithmetic between two derived keys would each be a
step into an expression language, which is the one thing `derived` exists to
avoid. A record missing the field belongs to no partition rather than to all of
them, so the partitions of a collection never overlap.

## Resolved output

`solve` returns a flat array of `{id, x, y, w, h, z, paint}` — absolute geometry,
no tree. Frames produced by an `each` carry instance ids: `rows[0]/row.title`.
That namespacing is reproduced by the emitters, which is what lets the fidelity
gate diff the browser's own boxes against the solver's node by node.

## What comes out

One document, arbitrary output. `dist/<app>/` holds, for each app:

- `index.html` — a standalone page, no runtime, no build step
- `App.svelte` — the same document as a component
- `app.ir.json` — the document itself, canonically written
- `frames.json` — what the solver says the page must look like

A new target is one class against the same seam. That is the claim the two
existing backends exist to test.

## Round trip

`Parse` has an inverse. `Write` is canonical: field order is spelled out rather
than left to reflection, values the parser would have defaulted are omitted, and
writing an already-written document is a fixed point. The same document
serialises byte-identically on all three targets.

This is the load-bearing property of the whole system. A document that cannot go
back to disk is a session, not a format.

## Author-time edits

The closed edit vocabulary — `Move`, `Resize`, `SetGap`, `SetPadding`, `Insert`,
`Delete` — is how a canvas writes the document. `Move` covers reorder *and*
reparent, because a drag is one gesture: *this node now sits in that slot of that
container*.

Nothing in the vocabulary sets a position, because there is no position to set.
A drag can only mean a structural change. A refused edit is reported — "you
cannot drop that there" is something a canvas has to be able to show — rather
than being silently inert like a state op.

## Validation

The parser is total: any string in, exactly one result out — a document or a
single `(path, reason)`. No partially-built document is ever reachable. The path
is a JSON pointer in `$.root.children[2].sizing.width` form, which is what makes
a generated document debuggable.

Each block below is a document the parser must reject, at exactly the path named.

Unknown node type:

```json ir:reject $.root.type
{"version": 0, "root": {"type": "blob", "id": "root"}}
```

Unknown direction:

```json ir:reject $.root.dir
{"version": 0, "root": {"type": "frame", "id": "root", "dir": "diagonal", "children": []}}
```

Duplicate id:

```json ir:reject $.root.children[1].id
{
	"version": 0,
	"root": {
		"type": "frame",
		"id": "root",
		"dir": "column",
		"children": [
			{"type": "text", "id": "a", "content": "one"},
			{"type": "text", "id": "a", "content": "two"}
		]
	}
}
```

Unknown intent:

```json ir:reject $.root.action.intent
{"version": 0, "root": {"type": "button", "id": "go", "label": "Go", "action": {"intent": "launch"}}}
```

A parameter the op does not take:

```json ir:reject $.root.action.colour
{
	"version": 0,
	"root": {
		"type": "button",
		"id": "go",
		"label": "Go",
		"action": {"intent": "clear", "target": "draft", "colour": "red"}
	}
}
```

Negative size:

```json ir:reject $.root.sizing.width
{"version": 0, "root": {"type": "rect", "id": "root", "sizing": {"width": -1}}}
```

Unsupported version:

```json ir:reject $.version
{"version": 1, "root": {"type": "rect", "id": "root"}}
```
