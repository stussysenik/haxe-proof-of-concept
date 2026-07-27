# M1 design — the IR v0 JSON contract

The typed side already exists: `src/kernel/ir/Types.hx`. This file pins the JSON
wire shape the parser accepts. The parser is strict: unknown `type` values,
wrong JSON types, and constraint violations are errors — never warnings.

## Document

```json
{ "version": 0, "root": <node>, "state": { ... } }
```

- `version` — required int, must equal `0`.
- `root` — required node.
- `state` — optional object (default `{}`). Kept as raw JSON in `Doc.state`
  until M4's store owns it. Non-object → error.

## Nodes (discriminated by required `"type"`)

Every node has a required, non-empty string `id`. Ids must be unique across the
static document (the `Each` template counts once; per-item instantiation is a
solve-time concern, M2+). Duplicate → error at the *second* occurrence's path.

| type | required | optional (default) |
|---|---|---|
| `frame` | `id`, `dir` (`"row"`\|`"column"`\|`"stack"`), `children` (array) | `gap` (0), `padding` (0), `sizing`, `style` |
| `rect` | `id` | `sizing`, `style` |
| `text` | `id`, `content` | `size` (14), `weight` (400), `color` (`"#111111"`) |
| `button` | `id`, `label`, `action` | `sizing` |
| `input` | `id`, `bind` | `placeholder` (`""`), `sizing` |
| `each` | `id`, `bind`, `template` (node) | — |

- `content` — string literal, or `{"$bind": "<state path>"}` → `Lit`/`Bind`.
- `action` — `{"intent": "<non-empty string>"}`. Nothing else. Closed vocabulary.
- `bind` — non-empty string state path (`"records"`, `"draft.title"`).
- `padding` — number (uniform) or `{top,right,bottom,left}` object, missing
  sides default 0. All sides ≥ 0.
- `sizing` — object, all fields optional: `width,height,minWidth,maxWidth,`
  `minHeight,maxHeight,flexGrow,aspectRatio`. All ≥ 0; `aspectRatio` > 0.
- `style` — object, all optional: `fill`, `cornerRadius` (≥0), `borderWidth`
  (≥0), `borderColor`. Colors are `"#RRGGBB"` strings → `Int` 0xRRGGBB.
- `weight` — int in {100..900, multiples of 100}.

## Parser API

```haxe
enum ParseResult { POk(doc:Doc); PErr(path:String, reason:String); }
class Parse { public static function parse(jsonText:String):ParseResult; }
```

- Paths are JSON-path style rooted at `$`: `$.root.children[2].gap`.
- Malformed JSON → `PErr("$", "invalid JSON: ...")`.
- Internally: throw a `ParseError(path, reason)` exception, catch once at the
  boundary. Helpers (`expectObj/expectStr/expectNum/expectColor/...`) thread
  the path. `Reflect.hasField`/`Reflect.field` for dynamic access;
  `Std.isOfType(v, Float)` accepts JSON ints and floats.

## Invalid fixtures (name = violation, one each)

`missing-id`, `unknown-type`, `bad-dir`, `gap-not-number`, `negative-size`,
`button-missing-action`, `each-bind-not-string`, `duplicate-id`. Tests assert
`PErr` **and** that the error path points at the offending location.

## Cross-target fixtures

`sys.io.File` doesn't exist on the JS target. Embed every fixture via
`--resource fixtures/<f>.ir.json@fixtures/<name>` in a shared
`build/common.hxml` included by all three target hxmls; tests read
`haxe.Resource.getString("fixtures/ledger")`. One list, three targets.

## Invariants

- `kernel.ir.*` stays platform-free (compiles on interp/js/cpp unchanged).
- Parse is total: any string input → exactly one `ParseResult`, no exceptions
  escape, no partially-built `Doc` is reachable.
- The ledger fixture is a real app document (the M4 scenario: header + total,
  create form, bound row list with delete) — not minimal test scaffolding.
