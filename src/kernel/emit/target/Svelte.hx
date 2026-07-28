package kernel.emit.target;

import kernel.emit.Css;
import kernel.emit.Element;
import kernel.emit.Lower;
import kernel.ir.Types;

/**
	A Svelte 5 component. The output that stays *alive*: the loop is a loop, the
	bind is a bind, and editing the component by hand is editing an app.

	This target exists to prove the seam is real. It differs from `Html` in
	exactly four places — interpolation, iteration, two-way binding and event
	dispatch — and shares everything else through `Lower`. Vue, Angular or React
	are that same four-place diff, which is the whole claim: the output stack is
	a choice, not an architecture.

	The emitted component imports `dispatch` from a runtime module. That runtime
	is the closed op vocabulary in JavaScript and is deliberately not part of
	this milestone: read-only documents run as emitted; interactive ones need
	the runtime M8 provides.
**/
class Svelte {
	public static function emit(doc:Doc):String {
		final root = Lower.lower(doc);
		final markup = new StringBuf();
		node(root, false, "", 0, markup);

		return '<script>\n'
			+ "\timport { dispatch } from './runtime.js';\n\n"
			+ '\tlet state = $$state(${reindent(haxe.Json.stringify(kernel.App.initial(doc), null, "\t"))});\n'
			+ '</script>\n\n'
			+ markup.toString()
			+ '\n<style>\n'
			+ rootRule(root)
			+ "\n"
			+ Css.sheet(root)
			+ '</style>\n';
	}

	// -- tree ----------------------------------------------------------------

	static function node(el:El, scoped:Bool, prefix:String, depth:Int, out:StringBuf):Void {
		final pad = tabs(depth);
		switch el {
			case Elem(tag, id, attrs, _, kids):
				// Inside a loop the instance id is only known at run time, so it
				// becomes an expression. The class stays static — one rule per
				// node, whatever the row.
				final dataId = prefix == "" ? 'data-id="$id"' : 'data-id={`$prefix$id`}';
				out.add('$pad<$tag class="${Css.className(id)}" $dataId');
				for (a in attrs)
					out.add(attr(a, scoped));

				if (VOID.indexOf(tag) != -1) {
					out.add(' />\n');
					return;
				}
				if (kids.length == 1 && !kids[0].match(Elem(_, _, _, _, _) | Repeat(_, _, _, _))) {
					out.add('>');
					node(kids[0], scoped, prefix, 0, out);
					out.add('</$tag>\n');
					return;
				}
				out.add('>\n');
				for (k in kids)
					node(k, scoped, prefix, depth + 1, out);
				out.add('$pad</$tag>\n');

			case Lit(text):
				out.add(text);

			case Interp(path):
				out.add('{${expr(path, scoped)}}');

			case Repeat(id, bind, itemVar, body):
				// The index is not decoration. The kernel reads an intent's
				// `each` index back off the frame instance id (`rows[0]/…`);
				// a component has no instance ids, so the loop must carry it
				// or every row's intent would target row zero.
				out.add('$pad{#each ${expr(bind, scoped)} as $itemVar, $INDEX}\n');
				node(body, true, '$prefix$id[$${$INDEX}]/', depth + 1, out);
				out.add('$pad{/each}\n');
		}
	}

	static function attr(a:Attr, scoped:Bool):String {
		return switch a {
			case Static(name, value):
				' $name="$value"';

			case Model(path, placeholder):
				' placeholder="$placeholder" bind:value={${expr(path, scoped)}}';

			case On(event, action):
				final ps = [for (k in action.params.keys()) '$k: \'${action.params.get(k)}\''];
				if (scoped)
					ps.push('index: $INDEX');
				' on$event={() => state = dispatch(state, \'${action.intent}\', { ${ps.join(", ")} })}';
		}
	}

	// -- scalars -------------------------------------------------------------

	static final VOID = ["input", "img", "br", "hr"];

	/** The loop's index variable, shared by the `{#each}` head and its intents. **/
	static inline final INDEX = "i";

	/** The state literal sits two levels in; `Json.stringify` starts at zero. **/
	static function reindent(json:String):String {
		return StringTools.replace(json, "\n", "\n\t");
	}

	/** Inside an `each` the `item.` prefix is already the loop variable. **/
	static function expr(path:String, scoped:Bool):String {
		if (scoped && (path == "item" || StringTools.startsWith(path, "item.")))
			return path;
		return 'state.$path';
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
}
