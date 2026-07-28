package kernel.theme;

/**
	A theme is a second document: a flat map of **role → style**. `app = document
	× theme`.

	Roles resolve to literal style *before* the solver runs, so the solver never
	learns what a theme is and the fidelity gate is untouched — it still compares
	solved geometry. Four rules keep it honest, and they live in `Parse`:

	  - a literal value on a node beats the role's (a document stays readable on
	    its own; themes are defaults, never overrides),
	  - an unknown role is a pathed parse error like everything else,
	  - a role may set text `size`/`weight` — which legitimately re-solves, since
	    size has always come from content and sizing — but **paint may not move a
	    box**: `fill`, `cornerRadius`, `borderWidth`, `borderColor` land inside
	    `style` and nowhere else,
	  - the default theme is a shipped file, never a fallback in code.

	Role values are kept as raw JSON and spliced into the document before the node
	walk, so a themed document is validated by exactly the same code as a literal
	one. There is no second definition of what a colour is.
**/
enum ThemeResult {
	TOk(theme:Theme);
	TErr(path:String, reason:String);
}

typedef Theme = {
	final version:Int;

	/** role name → the raw, key-validated JSON object it stands for. **/
	final roles:Map<String, Dynamic>;
}

class Themes {
	static inline final VERSION = 0;

	/** Keys that paint a box. They may only ever reach a node's `style`. **/
	public static final PAINT = ["fill", "cornerRadius", "borderWidth", "borderColor"];

	/** Keys a text leaf carries at its top level. These may re-solve. **/
	public static final TEXT = ["size", "weight", "color"];

	/** Strict JSON → `Theme`. Total: any string in, exactly one result out. **/
	public static function parse(jsonText:String):ThemeResult {
		var raw:Dynamic;
		try {
			raw = haxe.Json.parse(jsonText);
		} catch (e:haxe.Exception) {
			return TErr("$", 'invalid JSON: ${e.message}');
		}
		if (!Reflect.isObject(raw) || Std.isOfType(raw, Array) || Std.isOfType(raw, String))
			return TErr("$", "expected an object");

		if (!Reflect.hasField(raw, "version"))
			return TErr("$", 'missing required field "version"');
		final v = Reflect.field(raw, "version");
		if (!Std.isOfType(v, Float) || Std.isOfType(v, Bool))
			return TErr("$.version", "expected a number");
		if (Std.int(v) != VERSION)
			return TErr("$.version", 'unsupported version ${Std.int(v)}, expected $VERSION');

		if (!Reflect.hasField(raw, "roles"))
			return TErr("$", 'missing required field "roles"');
		final rolesRaw = Reflect.field(raw, "roles");
		if (!Reflect.isObject(rolesRaw) || Std.isOfType(rolesRaw, Array) || Std.isOfType(rolesRaw, String))
			return TErr("$.roles", "expected an object");

		final roles = new Map<String, Dynamic>();
		for (name in Reflect.fields(rolesRaw)) {
			final p = '$$.roles.$name';
			final body = Reflect.field(rolesRaw, name);
			if (!Reflect.isObject(body) || Std.isOfType(body, Array) || Std.isOfType(body, String))
				return TErr(p, "expected an object");
			for (k in Reflect.fields(body))
				if (PAINT.indexOf(k) < 0 && TEXT.indexOf(k) < 0)
					return TErr('$p.$k', 'unknown role property "$k"; a role sets ${PAINT.join("|")}|${TEXT.join("|")}');
			if (Reflect.fields(body).length == 0)
				return TErr(p, "a role must set at least one property");
			roles.set(name, body);
		}
		return TOk({version: VERSION, roles: roles});
	}
}
