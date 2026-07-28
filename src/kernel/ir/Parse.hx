package kernel.ir;

import kernel.ir.Types;
import kernel.theme.Theme;

/**
	Strict JSON → `Doc`. Total: any string in, exactly one `ParseResult` out.
	No partially-built document is ever reachable — the walk throws
	`ParseError` on the first violation and the boundary turns it into `PErr`.
**/
enum ParseResult {
	POk(doc:Doc);
	PErr(path:String, reason:String);
}

private class ParseError extends haxe.Exception {
	public final path:String;
	public final reason:String;

	public function new(path:String, reason:String) {
		super('$path: $reason');
		this.path = path;
		this.reason = reason;
	}
}

class Parse {
	/**
		With a `theme`, roles resolve to literal style during the walk — the same
		validators see the result, so a themed document is checked by exactly the
		code a literal one is. Without one, a `role` is an error rather than a
		field that is quietly ignored: an unresolved role means the document and
		its theme were separated, and silence there is how a broken pair ships.
	**/
	public static function parse(jsonText:String, ?theme:Theme):ParseResult {
		var raw:Dynamic;
		try {
			raw = haxe.Json.parse(jsonText);
		} catch (e:haxe.Exception) {
			return PErr("$", 'invalid JSON: ${e.message}');
		}
		try {
			return POk(doc(raw, theme));
		} catch (e:ParseError) {
			return PErr(e.path, e.reason);
		}
	}

	// ── document ──────────────────────────────────────────────────────────

	static function doc(raw:Dynamic, theme:Null<Theme>):Doc {
		final o = expectObj(raw, "$");
		final version = Std.int(expectNum(require(o, "version", "$"), "$.version"));
		if (version != VERSION) err("$.version", 'unsupported version $version, expected $VERSION');

		final state:Dynamic = Reflect.hasField(o, "state") ? expectObj(Reflect.field(o, "state"), "$.state") : {};
		final seen = new Map<String, Bool>();
		return {
			version: version,
			root: node(require(o, "root", "$"), "$.root", seen, theme),
			state: state,
			derived: derived(o)
		};
	}

	/**
		`"derived": [ {"key": ..., "op": "sum"|"count", ...} ]` — an array, not
		an object, because `Reflect.fields` order is not portable and these run
		in declaration order.
	**/
	static function derived(o:Dynamic):Array<DerivedEntry> {
		if (!Reflect.hasField(o, "derived"))
			return [];
		final list = expectArr(Reflect.field(o, "derived"), "$.derived");
		final out = [];
		for (i in 0...list.length) {
			final p = '$$.derived[$i]';
			final spec = expectObj(list[i], p);
			out.push({
				key: expectStr(require(spec, "key", p), '$p.key'),
				derivation: switch expectStr(require(spec, "op", p), '$p.op') {
					case "sum": Sum(expectStr(require(spec, "of", p), '$p.of'), expectStr(require(spec, "field", p), '$p.field'));
					case "count": Count(expectStr(require(spec, "of", p), '$p.of'));
					case other: err('$p.op', 'unknown derivation "$other"');
				},
				where: predicate(spec, p)
			});
		}
		return out;
	}

	/**
		`"where": {"field": ..., "is": ...}` — the optional partition. String
		equality is the whole of it; anything richer is an expression language,
		which `derived` exists so the document does not need.
	**/
	static function predicate(spec:Dynamic, path:String):Null<Predicate> {
		if (!Reflect.hasField(spec, "where"))
			return null;
		final p = '$path.where';
		final w = expectObj(Reflect.field(spec, "where"), p);
		return {
			field: expectStr(require(w, "field", p), '$p.field'),
			value: expectStr(require(w, "is", p), '$p.is')
		};
	}

	static inline final VERSION = 0;

	// ── nodes ─────────────────────────────────────────────────────────────

	static function node(raw:Dynamic, path:String, seen:Map<String, Bool>, theme:Null<Theme>):Node {
		final o = expectObj(raw, path);
		final kind = expectStr(require(o, "type", path), '$path.type');
		final id = nodeId(o, path, seen);
		role(o, path, theme);

		return switch kind {
			case "frame":
				final kidsRaw:Array<Dynamic> = expectArr(require(o, "children", path), '$path.children');
				final kids = [for (i in 0...kidsRaw.length) node(kidsRaw[i], '$path.children[$i]', seen, theme)];
				Frame(id, dir(o, path), optNum(o, "gap", path, 0, false), padding(o, path),
					sizing(o, path), style(o, path), kids);

			case "rect":
				Rect(id, sizing(o, path), style(o, path));

			case "text":
				Text(id, content(require(o, "content", path), '$path.content'), optNum(o, "size", path, 14, false),
					weight(o, path), optColor(o, "color", path, 0x111111));

			case "button":
				Button(id, expectStr(require(o, "label", path), '$path.label'), action(require(o, "action", path), '$path.action'),
					sizing(o, path));

			case "input":
				Input(id, bindPath(require(o, "bind", path), '$path.bind'), optStr(o, "placeholder", path, ""), sizing(o, path));

			case "each":
				Each(id, bindPath(require(o, "bind", path), '$path.bind'), node(require(o, "template", path), '$path.template', seen, theme));

			case other:
				err('$path.type', 'unknown node type "$other"');
		}
	}

	/**
		`role` → literal style, in place, before anything reads this node. The
		document keeps the last word: a key the node already carries is left
		exactly as written, so a themed document still says what it looks like.
		Paint lands under `style` and only there — a theme may restyle a box, it
		may never move one.
	**/
	static function role(o:Dynamic, path:String, theme:Null<Theme>):Void {
		if (!Reflect.hasField(o, "role")) return;
		final p = '$path.role';
		final name = expectStr(Reflect.field(o, "role"), p);
		if (theme == null) err(p, 'role "$name" needs a theme; this document was parsed without one');
		final body = theme.roles.get(name);
		if (body == null) err(p, 'unknown role "$name"');

		var style:Dynamic = Reflect.hasField(o, "style") ? expectObj(Reflect.field(o, "style"), '$path.style') : null;
		for (k in Reflect.fields(body)) {
			if (Themes.PAINT.indexOf(k) >= 0) {
				if (style == null) {
					style = {};
					Reflect.setField(o, "style", style);
				}
				if (!Reflect.hasField(style, k)) Reflect.setField(style, k, Reflect.field(body, k));
			} else if (!Reflect.hasField(o, k)) {
				Reflect.setField(o, k, Reflect.field(body, k));
			}
		}
		Reflect.deleteField(o, "role");
	}

	static function nodeId(o:Dynamic, path:String, seen:Map<String, Bool>):String {
		final id = expectStr(require(o, "id", path), '$path.id');
		if (id == "") err('$path.id', "id must be non-empty");
		if (seen.exists(id)) err('$path.id', 'duplicate id "$id"');
		seen.set(id, true);
		return id;
	}

	static function dir(o:Dynamic, path:String):Dir {
		final p = '$path.dir';
		return switch expectStr(require(o, "dir", path), p) {
			case "row": Row;
			case "column": Column;
			case "stack": Stack;
			case "grid": Grid(columns(o, path));
			case other: err(p, 'dir must be row|column|stack|grid, got "$other"');
		}
	}

	/** A grid declares its columns; the count is part of the document. **/
	static function columns(o:Dynamic, path:String):Int {
		final n = expectNum(require(o, "columns", path), '$path.columns');
		if (n < 1 || n != Std.int(n)) err('$path.columns', 'columns must be a whole number >= 1, got $n');
		return Std.int(n);
	}

	static function content(raw:Dynamic, path:String):TextSource {
		if (Std.isOfType(raw, String)) return Lit(raw);
		final o = expectObj(raw, path);
		if (!Reflect.hasField(o, "$bind")) err(path, 'content must be a string or {"$$bind": "<path>"}');
		return Bind(bindPath(Reflect.field(o, "$bind"), '$path.$$bind'));
	}

	static function bindPath(raw:Dynamic, path:String):String {
		final s = expectStr(raw, path);
		if (s == "") err(path, "bind path must be non-empty");
		return s;
	}

	/** An action names a kernel op and supplies exactly that op's parameters. **/
	static function action(raw:Dynamic, path:String):Action {
		final o = expectObj(raw, path);
		final intent = expectStr(require(o, "intent", path), '$path.intent');
		final spec = Vocabulary.OPS.get(intent);
		if (spec == null) err('$path.intent', 'unknown intent "$intent"');

		final params = new Map<String, String>();
		for (k in spec)
			params.set(k, expectStr(require(o, k, path), '$path.$k'));

		for (f in Reflect.fields(o))
			if (f != "intent" && !params.exists(f))
				err('$path.$f', 'intent "$intent" takes no parameter "$f"');

		return {intent: intent, params: params};
	}

	static function weight(o:Dynamic, path:String):Int {
		final w = Std.int(optNum(o, "weight", path, 400, false));
		if (w < 100 || w > 900 || w % 100 != 0) err('$path.weight', 'weight must be 100..900 in steps of 100, got $w');
		return w;
	}

	// ── value objects ─────────────────────────────────────────────────────

	static function padding(o:Dynamic, path:String):EdgeInsets {
		if (!Reflect.hasField(o, "padding")) return {top: 0, right: 0, bottom: 0, left: 0};
		final p = '$path.padding';
		final raw = Reflect.field(o, "padding");
		if (Std.isOfType(raw, Float)) {
			final n = nonNegative(raw, p);
			return {top: n, right: n, bottom: n, left: n};
		}
		final e = expectObj(raw, p);
		return {
			top: optNum(e, "top", p, 0, false),
			right: optNum(e, "right", p, 0, false),
			bottom: optNum(e, "bottom", p, 0, false),
			left: optNum(e, "left", p, 0, false)
		};
	}

	static final SIZING_FIELDS = ["width", "height", "minWidth", "maxWidth", "minHeight", "maxHeight", "flexGrow", "aspectRatio"];

	static function sizing(o:Dynamic, path:String):Sizing {
		if (!Reflect.hasField(o, "sizing")) return cast {};
		final p = '$path.sizing';
		final s = expectObj(Reflect.field(o, "sizing"), p);
		final out:Dynamic = {};
		for (f in SIZING_FIELDS) {
			if (!Reflect.hasField(s, f)) continue;
			final n = expectNum(Reflect.field(s, f), '$p.$f');
			if (f == "aspectRatio") {
				if (n <= 0) err('$p.$f', "aspectRatio must be > 0");
			} else if (n < 0) {
				err('$p.$f', '$f must be >= 0');
			}
			Reflect.setField(out, f, n);
		}
		return cast out;
	}

	static function style(o:Dynamic, path:String):Style {
		if (!Reflect.hasField(o, "style")) return cast {};
		final p = '$path.style';
		final s = expectObj(Reflect.field(o, "style"), p);
		final out:Dynamic = {};
		if (Reflect.hasField(s, "fill")) Reflect.setField(out, "fill", color(Reflect.field(s, "fill"), '$p.fill'));
		if (Reflect.hasField(s, "borderColor")) Reflect.setField(out, "borderColor", color(Reflect.field(s, "borderColor"), '$p.borderColor'));
		if (Reflect.hasField(s, "cornerRadius")) Reflect.setField(out, "cornerRadius", nonNegative(Reflect.field(s, "cornerRadius"), '$p.cornerRadius'));
		if (Reflect.hasField(s, "borderWidth")) Reflect.setField(out, "borderWidth", nonNegative(Reflect.field(s, "borderWidth"), '$p.borderWidth'));
		return cast out;
	}

	static function color(raw:Dynamic, path:String):Int {
		final s = expectStr(raw, path);
		if (s.length != 7 || s.charAt(0) != "#") err(path, 'color must be "#RRGGBB", got "$s"');
		final n = Std.parseInt("0x" + s.substr(1));
		if (n == null) err(path, 'color must be "#RRGGBB", got "$s"');
		return n;
	}

	// ── primitives ────────────────────────────────────────────────────────

	static function require(o:Dynamic, field:String, path:String):Dynamic {
		if (!Reflect.hasField(o, field)) err(path, 'missing required field "$field"');
		return Reflect.field(o, field);
	}

	static function expectObj(v:Dynamic, path:String):Dynamic {
		if (v == null || Std.isOfType(v, String) || Std.isOfType(v, Array) || Std.isOfType(v, Float) || Std.isOfType(v, Bool)
			|| !Reflect.isObject(v)) {
			err(path, "expected an object");
		}
		return v;
	}

	static function expectArr(v:Dynamic, path:String):Array<Dynamic> {
		if (!Std.isOfType(v, Array)) err(path, "expected an array");
		return v;
	}

	static function expectStr(v:Dynamic, path:String):String {
		if (!Std.isOfType(v, String)) err(path, "expected a string");
		return v;
	}

	static function expectNum(v:Dynamic, path:String):Float {
		if (!Std.isOfType(v, Float) || Std.isOfType(v, Bool)) err(path, "expected a number");
		return v;
	}

	static function nonNegative(v:Dynamic, path:String):Float {
		final n = expectNum(v, path);
		if (n < 0) err(path, "must be >= 0");
		return n;
	}

	static function optNum(o:Dynamic, field:String, path:String, def:Float, allowNegative:Bool):Float {
		if (!Reflect.hasField(o, field)) return def;
		final n = expectNum(Reflect.field(o, field), '$path.$field');
		if (!allowNegative && n < 0) err('$path.$field', '$field must be >= 0');
		return n;
	}

	static function optStr(o:Dynamic, field:String, path:String, def:String):String {
		return Reflect.hasField(o, field) ? expectStr(Reflect.field(o, field), '$path.$field') : def;
	}

	static function optColor(o:Dynamic, field:String, path:String, def:Int):Int {
		return Reflect.hasField(o, field) ? color(Reflect.field(o, field), '$path.$field') : def;
	}

	static function err(path:String, reason:String):Dynamic {
		throw new ParseError(path, reason);
	}
}
