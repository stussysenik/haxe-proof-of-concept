package kernel.ir;

import kernel.ir.Types;

/**
	`Doc` → JSON, the inverse of `Parse`. This is what makes an edited document
	a *document* rather than a session: a drag on the canvas, a hand edit and a
	regeneration all have to be able to go back to disk and come back again.

	Two properties are load-bearing:

	- **Canonical.** Field order is written out by hand rather than left to
		`Reflect.fields`, whose order is not portable, so the same document
		serialises byte-identically on interp, JS and hxcpp. Writing an
		already-written document is a fixed point.
	- **Implicit defaults.** A value the parser would have defaulted is omitted.
		A canonical document is the app, not a settings dump — otherwise every
		round trip inflates the file with zeros it never claimed.
**/
class Write {
	public static function write(doc:Doc):String {
		final b = new StringBuf();
		b.add("{\n");
		b.add('  "version": ${doc.version},\n');
		b.add('  "root": ');
		node(b, doc.root, 1);
		b.add(",\n");
		b.add('  "state": ');
		value(b, doc.state, 1);
		if (doc.derived.length > 0) {
			b.add(",\n");
			b.add('  "derived": [\n');
			for (i in 0...doc.derived.length) {
				b.add("    ");
				derivation(b, doc.derived[i]);
				b.add(i == doc.derived.length - 1 ? "\n" : ",\n");
			}
			b.add("  ]");
		}
		b.add("\n}\n");
		return b.toString();
	}

	// -- nodes ---------------------------------------------------------------

	static function node(b:StringBuf, n:Node, depth:Int):Void {
		final pad = indent(depth);
		final inner = indent(depth + 1);
		b.add("{\n");

		switch n {
			case Frame(id, dir, gap, padding, sizing, style, children):
				b.add('$inner"type": "frame",\n');
				b.add('$inner"id": ${str(id)},\n');
				switch dir {
					case Row: b.add('$inner"dir": "row"');
					case Column: b.add('$inner"dir": "column"');
					case Stack: b.add('$inner"dir": "stack"');
					case Grid(columns): b.add('$inner"dir": "grid",\n$inner"columns": $columns');
				}
				if (gap != 0)
					b.add(',\n$inner"gap": ${num(gap)}');
				if (padding.top != 0 || padding.right != 0 || padding.bottom != 0 || padding.left != 0)
					b.add(',\n$inner"padding": ${insets(padding)}');
				optional(b, inner, "sizing", sizingOf(sizing));
				optional(b, inner, "style", styleOf(style));
				b.add(',\n$inner"children": ');
				list(b, children, depth + 1);

			case Rect(id, sizing, style):
				b.add('$inner"type": "rect",\n');
				b.add('$inner"id": ${str(id)}');
				optional(b, inner, "sizing", sizingOf(sizing));
				optional(b, inner, "style", styleOf(style));

			case Text(id, content, size, weight, color):
				b.add('$inner"type": "text",\n');
				b.add('$inner"id": ${str(id)},\n');
				b.add('$inner"content": ${switch content {
					case Lit(text): str(text);
					case Bind(path): '{ "$$bind": ${str(path)} }';
				}}');
				if (size != 14)
					b.add(',\n$inner"size": ${num(size)}');
				if (weight != 400)
					b.add(',\n$inner"weight": $weight');
				if (color != 0x111111)
					b.add(',\n$inner"color": ${str(hex(color))}');

			case Button(id, label, action, sizing):
				b.add('$inner"type": "button",\n');
				b.add('$inner"id": ${str(id)},\n');
				b.add('$inner"label": ${str(label)},\n');
				b.add('$inner"action": ${act(action)}');
				optional(b, inner, "sizing", sizingOf(sizing));

			case Input(id, bind, placeholder, sizing):
				b.add('$inner"type": "input",\n');
				b.add('$inner"id": ${str(id)},\n');
				b.add('$inner"bind": ${str(bind)}');
				if (placeholder != "")
					b.add(',\n$inner"placeholder": ${str(placeholder)}');
				optional(b, inner, "sizing", sizingOf(sizing));

			case Each(id, bind, template):
				b.add('$inner"type": "each",\n');
				b.add('$inner"id": ${str(id)},\n');
				b.add('$inner"bind": ${str(bind)},\n');
				b.add('$inner"template": ');
				node(b, template, depth + 1);
		}

		b.add('\n$pad}');
	}

	static function list(b:StringBuf, kids:Array<Node>, depth:Int):Void {
		if (kids.length == 0) {
			b.add("[]");
			return;
		}
		final inner = indent(depth + 1);
		b.add("[\n");
		for (i in 0...kids.length) {
			b.add(inner);
			node(b, kids[i], depth + 1);
			b.add(i == kids.length - 1 ? "\n" : ",\n");
		}
		b.add('${indent(depth)}]');
	}

	// -- value objects -------------------------------------------------------

	/** Written inline: these are single facts about a node, not sub-documents. **/
	static function insets(e:EdgeInsets):String {
		final parts = [];
		if (e.top != 0) parts.push('"top": ${num(e.top)}');
		if (e.right != 0) parts.push('"right": ${num(e.right)}');
		if (e.bottom != 0) parts.push('"bottom": ${num(e.bottom)}');
		if (e.left != 0) parts.push('"left": ${num(e.left)}');
		return '{ ${parts.join(", ")} }';
	}

	static final SIZING_FIELDS = ["width", "height", "minWidth", "maxWidth", "minHeight", "maxHeight", "flexGrow", "aspectRatio"];

	static function sizingOf(s:Sizing):Array<String> {
		final parts = [];
		for (f in SIZING_FIELDS) {
			final v:Null<Float> = Reflect.field(s, f);
			if (v != null)
				parts.push('"$f": ${num(v)}');
		}
		return parts;
	}

	static function styleOf(s:Style):Array<String> {
		final parts = [];
		if (s.fill != null) parts.push('"fill": ${str(hex(s.fill))}');
		if (s.cornerRadius != null) parts.push('"cornerRadius": ${num(s.cornerRadius)}');
		if (s.borderWidth != null) parts.push('"borderWidth": ${num(s.borderWidth)}');
		if (s.borderColor != null) parts.push('"borderColor": ${str(hex(s.borderColor))}');
		return parts;
	}

	static function optional(b:StringBuf, inner:String, field:String, parts:Array<String>):Void {
		if (parts.length > 0)
			b.add(',\n$inner"$field": { ${parts.join(", ")} }');
	}

	/** The op vocabulary is closed, so an action writes as intent + its params. **/
	static function act(a:Action):String {
		final parts = ['"intent": ${str(a.intent)}'];
		for (k in Vocabulary.OPS.get(a.intent))
			parts.push('${str(k)}: ${str(a.params.get(k))}');
		return '{ ${parts.join(", ")} }';
	}

	static function derivation(b:StringBuf, e:DerivedEntry):Void {
		final op = switch e.derivation {
			case Sum(of, field): '"key": ${str(e.key)}, "op": "sum", "of": ${str(of)}, "field": ${str(field)}';
			case Count(of): '"key": ${str(e.key)}, "op": "count", "of": ${str(of)}';
		};
		final w = e.where == null ? "" : ', "where": { "field": ${str(e.where.field)}, "is": ${str(e.where.value)} }';
		b.add('{ $op$w }');
	}

	// -- state ---------------------------------------------------------------

	/**
		The state block is plain JSON the kernel never interprets, so it is
		written generically — but with sorted keys and this file's own number
		formatting, so the whole document stays canonical across targets.
	**/
	static function value(b:StringBuf, v:Dynamic, depth:Int):Void {
		if (v == null) {
			b.add("null");
		} else if (Std.isOfType(v, String)) {
			b.add(str(v));
		} else if (Std.isOfType(v, Bool)) {
			b.add(v == true ? "true" : "false");
		} else if (Std.isOfType(v, Float)) {
			b.add(num(v));
		} else if (Std.isOfType(v, Array)) {
			final items:Array<Dynamic> = v;
			if (items.length == 0) {
				b.add("[]");
				return;
			}
			final inner = indent(depth + 1);
			b.add("[\n");
			for (i in 0...items.length) {
				b.add(inner);
				value(b, items[i], depth + 1);
				b.add(i == items.length - 1 ? "\n" : ",\n");
			}
			b.add('${indent(depth)}]');
		} else {
			final keys = Reflect.fields(v);
			keys.sort(Reflect.compare);
			if (keys.length == 0) {
				b.add("{}");
				return;
			}
			final inner = indent(depth + 1);
			b.add("{\n");
			for (i in 0...keys.length) {
				b.add('$inner${str(keys[i])}: ');
				value(b, Reflect.field(v, keys[i]), depth + 1);
				b.add(i == keys.length - 1 ? "\n" : ",\n");
			}
			b.add('${indent(depth)}}');
		}
	}

	// -- scalars -------------------------------------------------------------

	static function indent(depth:Int):String {
		var s = "";
		for (_ in 0...depth)
			s += "  ";
		return s;
	}

	/**
		Whole numbers lose their `.0`, so a written document reads like source and
		formats the same on every target — `Std.string(24.0)` does not.
	**/
	static function num(v:Float):String {
		return v == Std.int(v) ? Std.string(Std.int(v)) : Std.string(v);
	}

	static function hex(color:Int):String {
		return "#" + StringTools.hex(color, 6).toUpperCase();
	}

	static function str(s:String):String {
		return haxe.Json.stringify(s);
	}
}
