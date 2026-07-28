package kernel.emit;

import kernel.emit.Element;

/**
	Declarations → a stylesheet. One class per node, named from the node id.

	A stylesheet rather than inline `style` attributes: inline would be a
	shorter emitter and worse output. What we hand over should be what a person
	would have written, which means markup you can read and rules you can edit.

	A node inside a `Repeat` contributes exactly one rule no matter how many
	items it is instantiated for — the class is the node's identity, not the
	instance's.
**/
class Css {
	/** `head.title` → `n-head_title`. Stable, collision-free, CSS-safe. **/
	public static function className(id:String):String {
		final out = new StringBuf();
		out.add("n-");
		for (i in 0...id.length) {
			final c = id.charCodeAt(i);
			final alnum = (c >= "a".code && c <= "z".code) || (c >= "A".code && c <= "Z".code) || (c >= "0".code && c <= "9".code);
			out.addChar(alnum || c == "-".code ? c : "_".code);
		}
		return out.toString();
	}

	/** Rules in first-seen document order, so the sheet reads like the tree. **/
	public static function sheet(root:El):String {
		final seen = new Map<String, Bool>();
		final out = new StringBuf();
		collect(root, seen, out);
		return out.toString();
	}

	static function collect(el:El, seen:Map<String, Bool>, out:StringBuf):Void {
		switch el {
			case Elem(_, id, _, decls, kids):
				final cls = className(id);
				if (!seen.exists(cls) && decls.length > 0) {
					seen.set(cls, true);
					out.add('.$cls {\n');
					for (d in decls)
						out.add('\t${d.prop}: ${d.value};\n');
					out.add("}\n\n");
				}
				for (k in kids)
					collect(k, seen, out);

			case Repeat(_, _, _, body):
				collect(body, seen, out);

			case Lit(_) | Interp(_):
		}
	}
}
