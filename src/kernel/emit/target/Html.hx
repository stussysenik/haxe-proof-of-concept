package kernel.emit.target;

import kernel.emit.Css;
import kernel.emit.Face;
import kernel.emit.Element;
import kernel.emit.Lower;
import kernel.ir.Types;
import kernel.state.Paths;

/**
	Static HTML + CSS. The one output that works everywhere, forever: no build
	step, no runtime, no framework.

	This is the target that *chooses* to resolve `Interp` and `Repeat` against
	`doc.state`, collapsing the document to the page it describes right now.
	Every intent still travels with the markup as `data-intent` attributes, so
	the page stays a description of an app rather than a screenshot of one — a
	few hundred bytes of listener is enough to make it live again.
**/
class Html {
	/**
		`font` describes the face the solver measured with. It is passed in
		rather than read, because the kernel owns no files — but a page emitted
		without it is a page whose text is measured by whatever the viewing
		machine happens to have installed, and then the geometry the solver
		resolved is not the geometry the page has.
	**/
	public static function emit(doc:Doc, ?font:Null<Face>):String {
		final root = Lower.lower(doc);
		final body = new StringBuf();
		// Derived fields are state the document computes rather than stores, and
		// a page that renders `doc.state` raw prints an empty box where the total
		// goes. The solver resolves against `App.initial`; so must this.
		node(root, kernel.App.initial(doc), null, "", 3, body);

		return '<!doctype html>\n'
			+ '<html lang="en">\n'
			+ '<head>\n'
			+ '\t<meta charset="utf-8">\n'
			+ '\t<meta name="viewport" content="width=device-width, initial-scale=1">\n'
			+ '\t<style>\n'
			+ reset(font)
			+ indent(rootRule(root) + "\n" + Css.sheet(root), 2)
			+ '\t</style>\n'
			+ '</head>\n'
			+ '<body>\n'
			+ body.toString()
			+ '</body>\n'
			+ '</html>\n';
	}

	/**
		`font-synthesis: none` is load-bearing, not cosmetic: the shipped face is
		Regular alone, so a `font-weight: 600` heading would otherwise be smeared
		bold by the browser — widening every glyph past what the solver measured.
		The kernel renders one weight too, so refusing the fake is also the more
		honest picture.
	**/
	static function reset(font:Null<Face>):String {
		if (font == null)
			return '\t\t*, *::before, *::after { box-sizing: border-box; }\n'
				+ '\t\tbody { margin: 0; font-family: Inter, system-ui, sans-serif; }\n'
				+ '\t\tbutton, input { font: inherit; }\n\n';

		// The line box is stated, not re-derived. Left to itself the browser
		// rounds a font's ascent and descent to whole pixels, so a 13px label is
		// 15px tall where the solver says 15.73 — and that fraction is paid again
		// by every line below it, which is how a long page slides out of true.
		return '\t\t*, *::before, *::after { box-sizing: border-box; }\n'
			+ '\t\t@font-face { font-family: Inter; font-style: normal; font-weight: 400;'
			+ ' src: url(${font.uri}) format("woff2"); }\n'
			+ '\t\tbody { margin: 0; font-family: Inter, system-ui, sans-serif; font-synthesis: none; }\n'
			+ '\t\tbutton, input { font: inherit; }\n'
			+ '\t\tspan { line-height: ${font.lineHeight}; }\n\n';
	}

	// -- tree ----------------------------------------------------------------

	/**
		`scope` is the current `each` item, or null at document level. It is the
		only context the walk carries, which is what keeps this a fold rather
		than an interpreter.
	**/
	static function node(el:El, state:Dynamic, scope:Dynamic, prefix:String, depth:Int, out:StringBuf):Void {
		final pad = tabs(depth);
		switch el {
			case Elem(tag, id, attrs, _, kids):
				// The class is the node's identity, the `data-id` the instance's.
				out.add('$pad<$tag class="${Css.className(id)}" data-id="$prefix$id"');
				for (a in attrs)
					out.add(attr(a, state, scope));

				if (VOID.indexOf(tag) != -1) {
					out.add('>\n');
					return;
				}
				// A leaf holding only text stays on one line; that is how the
				// markup would have been written by hand.
				if (kids.length == 1 && !kids[0].match(Elem(_, _, _, _, _) | Repeat(_, _, _, _))) {
					out.add('>');
					node(kids[0], state, scope, prefix, 0, out);
					out.add('</$tag>\n');
					return;
				}
				out.add('>\n');
				for (k in kids)
					node(k, state, scope, prefix, depth + 1, out);
				out.add('$pad</$tag>\n');

			case Lit(text):
				out.add(escape(text));

			case Interp(path):
				out.add(escape(str(resolve(path, state, scope))));

			case Repeat(id, bind, _, body):
				final items:Dynamic = resolve(bind, state, scope);
				if (!Std.isOfType(items, Array))
					return;
				final list = (cast items : Array<Dynamic>);
				for (i in 0...list.length)
					node(body, state, list[i], '$prefix$id[$i]/', depth, out);
		}
	}

	static function attr(a:Attr, state:Dynamic, scope:Dynamic):String {
		return switch a {
			case Static(name, value):
				' $name="${escape(value)}"';

			case Model(path, placeholder):
				final v = str(resolve(path, state, scope));
				' name="$path" placeholder="${escape(placeholder)}" value="${escape(v)}"';

			case On(_, action):
				// The intent rides along declaratively. No script, no handler
				// name — the vocabulary is closed, so a listener needs nothing
				// but these attributes to dispatch correctly.
				final b = new StringBuf();
				b.add(' data-intent="${action.intent}"');
				for (k in action.params.keys())
					b.add(' data-p-$k="${escape(action.params.get(k))}"');
				b.toString();
		}
	}

	// -- scalars -------------------------------------------------------------

	static final VOID = ["input", "img", "br", "hr"];

	/** `item.title` inside a repeat reads the item; everything else the root. **/
	static function resolve(path:String, state:Dynamic, scope:Dynamic):Dynamic {
		if (scope != null && StringTools.startsWith(path, "item."))
			return Paths.get(scope, path.substr(5));
		if (scope != null && path == "item")
			return scope;
		return Paths.get(state, path);
	}

	static function str(v:Dynamic):String {
		if (v == null)
			return "";
		if (Std.isOfType(v, String))
			return v;
		if (Std.isOfType(v, Float) || Std.isOfType(v, Int))
			return Lower.num(v);
		return Std.string(v);
	}

	static function escape(s:String):String {
		var out = StringTools.replace(s, "&", "&amp;");
		out = StringTools.replace(out, "<", "&lt;");
		out = StringTools.replace(out, ">", "&gt;");
		return StringTools.replace(out, '"', "&quot;");
	}

	/**
		The solver gives the root the whole viewport; CSS would let it size to its
		content instead. Without this the emitted page is shorter than the layout
		the kernel resolved, and every fidelity number inherits the difference.
	**/
	static function rootRule(root:El):String {
		return switch root {
			case Elem(_, id, _, _, _): '.${Css.className(id)} { min-height: 100vh; }\n';
			case _: "";
		}
	}

	static function tabs(n:Int):String {
		final b = new StringBuf();
		for (_ in 0...n)
			b.add("\t");
		return b.toString();
	}

	static function indent(block:String, depth:Int):String {
		final pad = tabs(depth);
		final out = new StringBuf();
		for (line in block.split("\n"))
			out.add(line == "" ? "\n" : '$pad$line\n');
		return out.toString();
	}
}
