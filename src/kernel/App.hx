package kernel;

import kernel.input.Intents;
import kernel.ir.Types;
import kernel.layout.Expand;
import kernel.layout.Layout;
import kernel.layout.Measurer;
import kernel.layout.Types;
import kernel.state.Derive;
import kernel.state.Ops;
import kernel.state.Paths;

/** What a viewport reports. Not what it decides — that is the kernel's job. **/
enum Event {
	Tap(frameId:String);
	TextInput(frameId:String, text:String);
}

/**
	The whole loop, in one place and with no memory:

	    state' = step(doc, state, event)
	    frames = solve(doc, state)

	Nothing here retains anything between calls. `Store` adds history on top,
	which is why undo costs nothing to implement.
**/
class App {
	public static function initial(doc:Doc):Dynamic {
		return Derive.apply(doc.derived, Paths.clone(doc.state));
	}

	public static function frames(doc:Doc, state:Dynamic, viewport:Viewport, measurer:Measurer):Array<ResolvedFrame> {
		return Layout.solve(withState(doc, state), viewport, measurer);
	}

	public static function step(doc:Doc, state:Dynamic, event:Event):Dynamic {
		final next = switch event {
			case Tap(frameId): tap(doc, state, frameId);
			case TextInput(frameId, text): typeInto(doc, state, frameId, text);
		};
		return next == state ? state : Derive.apply(doc.derived, next);
	}

	// ── event resolution ──────────────────────────────────────────────────

	static function tap(doc:Doc, state:Dynamic, frameId:String):Dynamic {
		return switch find(Expand.expand(withState(doc, state)).root, frameId) {
			case Button(_, _, action, _):
				Ops.apply(state, {
					name: action.intent,
					params: action.params,
					path: Intents.pathOf(frameId),
					source: frameId
				});
			case _:
				state;
		}
	}

	/**
		Typing writes straight through the input's `bind` path — no action
		needed. An input inside an `each` binds to `item.…`, which has no
		meaning outside its instance, so it is inert in v0: per-row editing goes
		through `loadAt` → draft → `replaceAt`.
	**/
	static function typeInto(doc:Doc, state:Dynamic, frameId:String, text:String):Dynamic {
		return switch find(Expand.expand(withState(doc, state)).root, frameId) {
			case Input(_, bind, _, _) if (!StringTools.startsWith(bind, "item.")):
				Paths.set(state, bind, text);
			case _:
				state;
		}
	}

	static function find(n:Node, id:String):Null<Node> {
		if (idOf(n) == id)
			return n;
		return switch n {
			case Frame(_, _, _, _, _, _, kids):
				for (k in kids) {
					final hit = find(k, id);
					if (hit != null)
						return hit;
				}
				null;
			case _:
				null;
		}
	}

	static function idOf(n:Node):String {
		return switch n {
			case Frame(id, _, _, _, _, _, _), Rect(id, _, _), Text(id, _, _, _, _), Button(id, _, _, _), Input(id, _, _, _),
				Each(id, _, _): id;
		};
	}

	static inline function withState(doc:Doc, state:Dynamic):Doc {
		return {version: doc.version, root: doc.root, state: state, derived: doc.derived};
	}
}
