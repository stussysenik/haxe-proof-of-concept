package kernel.layout;

import kernel.ir.Types;

/**
	A document with every bind resolved and every `each` instantiated. After
	expansion, layout is a pure geometry problem that knows nothing about state.
**/
typedef Expanded = {
	final root:Node;

	/** Current value per `input` instance id — content, like text. **/
	final inputs:Map<String, String>;
}

/** The value scope a subtree resolves binds against. **/
private typedef Scope = {
	final state:Dynamic;
	final item:Null<Dynamic>;
	final index:Int;
};

class Expand {
	public static function expand(doc:Doc):Expanded {
		final inputs = new Map<String, String>();
		final scope:Scope = {state: doc.state, item: null, index: -1};
		final roots = nodes(doc.root, scope, "", inputs);
		final root = switch doc.root {
			case Each(_, _, _): Frame("#root", Column, 0, ZERO_PAD, cast {}, cast {}, roots);
			case _: roots[0];
		};
		return {root: root, inputs: inputs};
	}

	static final ZERO_PAD:EdgeInsets = {top: 0, right: 0, bottom: 0, left: 0};

	/** One IR node becomes zero, one, or many expanded nodes (`each`). **/
	static function nodes(n:Node, scope:Scope, prefix:String, inputs:Map<String, String>):Array<Node> {
		return switch n {
			case Each(id, bind, template):
				final raw = lookup(bind, scope);
				if (!Std.isOfType(raw, Array)) return [];
				final items:Array<Dynamic> = raw;
				final out = [];
				for (i in 0...items.length) {
					final inner:Scope = {state: scope.state, item: items[i], index: i};
					for (node in nodes(template, inner, '$prefix$id[$i]/', inputs))
						out.push(node);
				}
				out;

			case Frame(id, dir, gap, padding, sizing, style, children):
				final kids = [];
				for (c in children)
					for (node in nodes(c, scope, prefix, inputs))
						kids.push(node);
				[Frame(prefix + id, dir, gap, padding, sizing, style, kids)];

			case Rect(id, sizing, style):
				[Rect(prefix + id, sizing, style)];

			case Text(id, content, size, weight, color):
				[Text(prefix + id, Lit(text(content, scope)), size, weight, color)];

			case Button(id, label, action, sizing):
				[Button(prefix + id, label, action, sizing)];

			case Input(id, bind, placeholder, sizing):
				final instanceId = prefix + id;
				inputs.set(instanceId, stringify(lookup(bind, scope)));
				[Input(instanceId, bind, placeholder, sizing)];
		}
	}

	static function text(src:TextSource, scope:Scope):String {
		return switch src {
			case Lit(s): s;
			case Bind(path): stringify(lookup(path, scope));
		};
	}

	/**
		Dot-walk a state path. `item` addresses the current `each` element and
		`index` its position. A path that does not resolve yields `null` — a
		partially-streamed document must still lay out.
	**/
	static function lookup(path:String, scope:Scope):Dynamic {
		final parts = path.split(".");
		var cursor:Dynamic;

		if (parts[0] == "item" && scope.item != null) {
			cursor = scope.item;
			parts.shift();
		} else if (parts[0] == "index" && scope.index >= 0) {
			return parts.length == 1 ? scope.index : null;
		} else {
			cursor = scope.state;
		}

		for (p in parts) {
			if (cursor == null || !Reflect.isObject(cursor) || Std.isOfType(cursor, String))
				return null;
			cursor = Reflect.field(cursor, p);
		}
		return cursor;
	}

	static function stringify(v:Dynamic):String {
		if (v == null || Std.isOfType(v, Array) || (Reflect.isObject(v) && !Std.isOfType(v, String)))
			return "";
		return Std.string(v);
	}
}
