# M4 design — the closed op vocabulary and the loop

## Action wire shape

```json
"action": { "intent": "append", "target": "records", "from": "draft" }
```

`intent` is required and must name a known op. Each op declares its parameters;
unknown intents and missing/extra parameters are parse errors, so a bad app
document fails at load, not at tap time.

| intent | params | effect |
|---|---|---|
| `append` | `target` (array path), `from` (object path) | push a deep copy of `from` onto `target`, then clear `from` |
| `removeAt` | `target` (array path) | remove `target[i]`, `i` from the intent path |
| `replaceAt` | `target`, `from` | `target[i] = copy(from)`, then clear `from` |
| `loadAt` | `target`, `into` (object path) | `into = copy(target[i])` — the Update entry point |
| `set` | `target` (path), `value` (string) | write a literal |
| `clear` | `target` (object path) | set every field of `target` to `""` |

"Clear" means every scalar field of the object becomes `""`. The shape of the
draft object is the app's business; the kernel only blanks what is there.

## Derived state

```json
"derived": [ { "key": "total", "op": "sum", "of": "records", "field": "amount" } ]
```

An array, not an object: derivations run in declaration order, and
`Reflect.fields` order is not portable across Haxe targets. The wire format has
to carry the order itself.

Ops: `sum` (parse each field as a float, add, format to 2 decimals) and
`count` (array length). Derivations run after every reduce, in declaration
order, writing into the state root. A derived key overwrites whatever is at
that path — the document declares it, so the document owns it.

Unparseable values contribute `0`; a missing or non-array `of` yields `0`.

## Intents

```haxe
typedef Intent = {
  final name:String;
  final params:Map<String, String>;
  final path:Array<Int>;   // each-instance indices, outermost first
  final source:String;     // the frame instance id that produced it
}
```

`path` is read off the instance id: `rows[0]/row.delete` → `[0]`. That keeps
`ResolvedFrame` the only thing the input layer consumes — no side table, no
pointer back into the IR.

## Events

```haxe
enum Event {
  Tap(frameId:String);
  TextInput(frameId:String, text:String);
}
```

- `Tap` on a `PButton` → its intent. `Tap` on anything else → no state change.
- `TextInput` on a `PInput` → write `text` at the input's `bind` path, with the
  intent path applied so a per-row input writes to that row.

## Hit-testing

```haxe
HitTest.topmost(frames, x, y):Null<ResolvedFrame>      // any frame
HitTest.interactive(frames, x, y):Null<ResolvedFrame>  // PButton | PInput only
```

Scan from the highest `z` down and return the first frame whose box contains
the point (`x` in `[x, x+w)`). Painter's order makes the last-painted frame the
one you touched.

## The loop

```haxe
App.step(doc, state, event):State          // pure: old state in, new state out
App.frames(doc, state, viewport, m):Array<ResolvedFrame>
```

`step` = resolve event → intent → apply op → apply derivations. `frames` =
solve the document against the given state. Neither retains anything.

`Store` wraps `step` with history:

```haxe
Store.of(doc)          // initial state with derivations applied
store.dispatch(event)  // new Store, previous state pushed onto history
store.undo()           // new Store one step back; a no-op at the root
```

Every state from step one is kept, because they are immutable values and
nothing else was ever true. Undo is a consequence, not a feature.

## Invariants (tested)

- Reducers are pure: dispatching never mutates the state object it was given
  (asserted by re-checking the old value after dispatch).
- Unknown or inapplicable intents leave state untouched — no crash, no partial
  write.
- `Tap` on a row's delete button removes exactly that row, at every viewport.
- The derived total tracks create, replace, and delete.
- Undo restores both state *and* geometry: `frames(undo(x)) == frames(x)`.
