package kernel.state;

/**
	Dot-path access over plain JSON state. Writes are copy-on-write over the
	whole value: state is data, and the cheapest correct copy of JSON data is a
	JSON round-trip. At PoC document sizes that is the right trade — no
	structural-sharing machinery to be wrong about.
**/
class Paths {
	public static function get(state:Dynamic, path:String):Dynamic {
		if (path == "")
			return state;
		var cursor = state;
		for (part in path.split(".")) {
			if (cursor == null || !Reflect.isObject(cursor) || Std.isOfType(cursor, String))
				return null;
			cursor = Reflect.field(cursor, part);
		}
		return cursor;
	}

	/** A new state with `path` set to `value`. The input is never touched. **/
	public static function set(state:Dynamic, path:String, value:Dynamic):Dynamic {
		if (path == "")
			return clone(value);

		final parts = path.split(".");
		final out = clone(state);
		var cursor:Dynamic = out;

		for (i in 0...parts.length - 1) {
			var next = Reflect.field(cursor, parts[i]);
			if (next == null || !Reflect.isObject(next) || Std.isOfType(next, String) || Std.isOfType(next, Array)) {
				next = {};
				Reflect.setField(cursor, parts[i], next);
			}
			cursor = next;
		}
		Reflect.setField(cursor, parts[parts.length - 1], value);
		return out;
	}

	public static function clone(v:Dynamic):Dynamic {
		if (v == null || !Reflect.isObject(v) || Std.isOfType(v, String))
			return v;
		return haxe.Json.parse(haxe.Json.stringify(v));
	}
}
