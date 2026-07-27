package kernel.state;

/** What a viewport event resolved to. Reducers consume only this. **/
typedef Intent = {
	final name:String;
	final params:Map<String, String>;

	/** `each` instance indices read off the frame id, outermost first. **/
	final path:Array<Int>;

	/** The frame instance id that produced it. **/
	final source:String;
}

/**
	Every op: old state in, new state out, input never touched. State is plain
	JSON data, so "copy" is defined by the data, not by any class.
**/
class Ops {
	public static function apply(state:Dynamic, intent:Intent):Dynamic {
		final p = (k:String) -> {
			final v = intent.params.get(k);
			v == null ? "" : v;
		};

		return switch intent.name {
			case "append":
				final list = arrayAt(state, p("target"));
				if (list == null) return state;
				final next = list.copy();
				next.push(Paths.clone(Paths.get(state, p("from"))));
				clearAt(Paths.set(state, p("target"), next), p("from"));

			case "removeAt":
				final list = arrayAt(state, p("target"));
				final i = index(intent);
				if (list == null || i < 0 || i >= list.length) return state;
				final next = list.copy();
				next.splice(i, 1);
				Paths.set(state, p("target"), next);

			case "replaceAt":
				final list = arrayAt(state, p("target"));
				final i = index(intent);
				if (list == null || i < 0 || i >= list.length) return state;
				final next = list.copy();
				next[i] = Paths.clone(Paths.get(state, p("from")));
				clearAt(Paths.set(state, p("target"), next), p("from"));

			case "loadAt":
				final list = arrayAt(state, p("target"));
				final i = index(intent);
				if (list == null || i < 0 || i >= list.length) return state;
				Paths.set(state, p("into"), Paths.clone(list[i]));

			case "set":
				Paths.set(state, p("target"), p("value"));

			case "setAt":
				final list = arrayAt(state, p("target"));
				final i = index(intent);
				if (list == null || i < 0 || i >= list.length) return state;
				final next = list.copy();
				final item = Paths.clone(next[i]);
				if (!Reflect.isObject(item) || Std.isOfType(item, String)) return state;
				Reflect.setField(item, p("field"), p("value"));
				next[i] = item;
				Paths.set(state, p("target"), next);

			case "clear":
				clearAt(state, p("target"));

			// Unknown intents are inert. The parser already rejected them at
			// load time; a viewport cannot invent one.
			case _:
				state;
		}
	}

	static function index(intent:Intent):Int {
		return intent.path.length > 0 ? intent.path[0] : -1;
	}

	static function arrayAt(state:Dynamic, path:String):Null<Array<Dynamic>> {
		final v = Paths.get(state, path);
		return Std.isOfType(v, Array) ? v : null;
	}

	/** Blank every scalar field of the object at `path`. **/
	static function clearAt(state:Dynamic, path:String):Dynamic {
		final o = Paths.get(state, path);
		if (o == null || !Reflect.isObject(o) || Std.isOfType(o, String) || Std.isOfType(o, Array))
			return state;

		final blanked:Dynamic = {};
		for (f in Reflect.fields(o)) {
			final v = Reflect.field(o, f);
			Reflect.setField(blanked, f, (Reflect.isObject(v) && !Std.isOfType(v, String)) ? Paths.clone(v) : "");
		}
		return Paths.set(state, path, blanked);
	}
}
