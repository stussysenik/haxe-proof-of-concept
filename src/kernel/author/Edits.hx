package kernel.author;

import kernel.ir.Types;

/**
	The closed author-time edit vocabulary — the inverse of everything below it.
	`Move` covers both reorder and reparent because a canvas drag is always one
	gesture: *this node now sits in that slot of that container*.

	`index` is a slot in the parent's children **as they stand**, so a drag that
	ends where it started is a no-op rather than a churn.
**/
enum Edit {
	Move(id:String, parentId:String, index:Int);

	/** Declared constraints, per axis. `null` releases an axis rather than zeroing it. **/
	Resize(id:String, width:Null<Float>, height:Null<Float>);

	SetGap(id:String, gap:Float);
	SetPadding(id:String, padding:EdgeInsets);
	Insert(node:Node, parentId:String, index:Int);
	Delete(id:String);
}

/**
	A refused edit is reported, not swallowed. State ops are deliberately inert
	on bad input — a tap in a running app must never fail loudly — but an author
	edit is a direct manipulation, and "you cannot drop that there" is
	information the canvas has to be able to show.
**/
enum EditResult {
	EOk(doc:Doc);
	EErr(reason:String);
}

class Edits {
	public static function apply(doc:Doc, edit:Edit):EditResult {
		return switch edit {
			case Move(id, parentId, index): move(doc, id, parentId, index);
			case Insert(node, parentId, index): insert(doc, node, parentId, index);
			case Delete(id): remove(doc, id);
			case Resize(id, width, height): resize(doc, id, width, height);
			case SetGap(id, gap): respace(doc, id, gap, null);
			case SetPadding(id, padding): respace(doc, id, null, padding);
		}
	}

	// -- structure -----------------------------------------------------------

	static function move(doc:Doc, id:String, parentId:String, index:Int):EditResult {
		final node = find(doc.root, id);
		if (node == null)
			return EErr('unknown node "$id"');
		if (id == idOf(doc.root))
			return EErr("the root cannot be moved — it is the document");
		if (isTemplate(doc.root, id))
			return EErr('"$id" is an each template; move or delete the each itself');
		if (has(node, parentId))
			return EErr('"$parentId" is inside "$id" — a node cannot contain itself');

		final kids = childrenOf(doc.root, parentId);
		if (kids == null)
			return EErr('"$parentId" is not a container');

		if (index < 0 || index > kids.length)
			return EErr('slot $index does not exist in "$parentId"');

		// The slot was counted with the node still in place, so removing it from
		// an earlier slot in the same parent shifts every later slot down one.
		final from = parentOf(doc.root, id);
		final slot = (from != null && from.id == parentId && from.index < index) ? index - 1 : index;
		return EOk(withRoot(doc, put(pull(doc.root, id), parentId, slot, node)));
	}

	static function insert(doc:Doc, node:Node, parentId:String, index:Int):EditResult {
		final taken = new Map<String, Bool>();
		for (id in ids(doc.root))
			taken.set(id, true);
		final adding = new Map<String, Bool>();
		for (id in ids(node)) {
			if (taken.exists(id))
				return EErr('id "$id" is already in the document');
			if (adding.exists(id))
				return EErr('the inserted subtree uses id "$id" twice');
			adding.set(id, true);
		}

		final kids = childrenOf(doc.root, parentId);
		if (kids == null)
			return EErr('"$parentId" is not a container');
		if (index < 0 || index > kids.length)
			return EErr('slot $index does not exist in "$parentId"');

		return EOk(withRoot(doc, put(doc.root, parentId, index, node)));
	}

	static function remove(doc:Doc, id:String):EditResult {
		if (find(doc.root, id) == null)
			return EErr('unknown node "$id"');
		if (id == idOf(doc.root))
			return EErr("the root cannot be deleted — it is the document");
		if (isTemplate(doc.root, id))
			return EErr('"$id" is an each template; delete the each itself');
		return EOk(withRoot(doc, pull(doc.root, id)));
	}

	// -- constraints ---------------------------------------------------------

	static function resize(doc:Doc, id:String, width:Null<Float>, height:Null<Float>):EditResult {
		if ((width != null && width < 0) || (height != null && height < 0))
			return EErr("a size cannot be negative");

		final node = find(doc.root, id);
		if (node == null)
			return EErr('unknown node "$id"');

		final resized = switch node {
			case Frame(i, dir, gap, pad, s, style, kids): Frame(i, dir, gap, pad, sized(s, width, height), style, kids);
			case Rect(i, s, style): Rect(i, sized(s, width, height), style);
			case Button(i, label, action, s): Button(i, label, action, sized(s, width, height));
			case Input(i, bind, ph, s): Input(i, bind, ph, sized(s, width, height));
			case Text(_, _, _, _, _): return EErr('"$id" is text — its box is its content; resize the frame around it');
			case Each(_, _, _): return EErr('"$id" is an each — resize its template');
		};
		return EOk(withRoot(doc, replace(doc.root, id, resized)));
	}

	static function respace(doc:Doc, id:String, gap:Null<Float>, padding:Null<EdgeInsets>):EditResult {
		if (gap != null && gap < 0)
			return EErr("a gap cannot be negative");
		if (padding != null && (padding.top < 0 || padding.right < 0 || padding.bottom < 0 || padding.left < 0))
			return EErr("padding cannot be negative");

		return switch find(doc.root, id) {
			case Frame(i, dir, g, pad, s, style, kids):
				EOk(withRoot(doc, replace(doc.root, id, Frame(i, dir, gap == null ? g : gap, padding == null ? pad : padding, s, style, kids))));
			case null:
				EErr('unknown node "$id"');
			case _:
				EErr('"$id" is not a container — only containers have gap and padding');
		}
	}

	/** Every other constraint is carried over; a null axis is released. **/
	static function sized(s:Sizing, width:Null<Float>, height:Null<Float>):Sizing {
		final out:Dynamic = {};
		for (f in Reflect.fields(s))
			if (f != "width" && f != "height")
				Reflect.setField(out, f, Reflect.field(s, f));
		if (width != null)
			Reflect.setField(out, "width", width);
		if (height != null)
			Reflect.setField(out, "height", height);
		return cast out;
	}

	// -- tree surgery (pure: every walk returns a new tree) -------------------

	/** The tree without `id`. An each's template is never pulled out from under it. **/
	static function pull(n:Node, id:String):Node {
		return switch n {
			case Frame(i, dir, gap, pad, s, style, kids):
				Frame(i, dir, gap, pad, s, style, [for (k in kids) if (idOf(k) != id) pull(k, id)]);
			case Each(i, bind, template):
				Each(i, bind, pull(template, id));
			case _:
				n;
		}
	}

	static function put(n:Node, parentId:String, index:Int, child:Node):Node {
		return switch n {
			case Frame(i, dir, gap, pad, s, style, kids):
				final next = [for (k in kids) put(k, parentId, index, child)];
				if (i == parentId) {
					final at = index < next.length ? index : next.length;
					next.insert(at, child);
				}
				Frame(i, dir, gap, pad, s, style, next);
			case Each(i, bind, template):
				Each(i, bind, put(template, parentId, index, child));
			case _:
				n;
		}
	}

	static function replace(n:Node, id:String, next:Node):Node {
		if (idOf(n) == id)
			return next;
		return switch n {
			case Frame(i, dir, gap, pad, s, style, kids):
				Frame(i, dir, gap, pad, s, style, [for (k in kids) replace(k, id, next)]);
			case Each(i, bind, template):
				Each(i, bind, replace(template, id, next));
			case _:
				n;
		}
	}

	// -- reading the tree ----------------------------------------------------

	/**
		Depth-first by id, through `each` templates as well as frame children —
		a template's insides are exactly what a canvas edits when it edits a row.
	**/
	public static function find(n:Node, id:String):Null<Node> {
		if (idOf(n) == id)
			return n;
		return switch n {
			case Frame(_, _, _, _, _, _, kids):
				var hit:Null<Node> = null;
				for (k in kids)
					if (hit == null)
						hit = find(k, id);
				hit;
			case Each(_, _, template):
				find(template, id);
			case _:
				null;
		}
	}

	public static function idOf(n:Node):String {
		return switch n {
			case Frame(id, _, _, _, _, _, _), Rect(id, _, _), Text(id, _, _, _, _), Button(id, _, _, _), Input(id, _, _, _),
				Each(id, _, _): id;
		};
	}

	/** The children of `id` if it is a container, else null. **/
	public static function childrenOf(root:Node, id:String):Null<Array<Node>> {
		return switch find(root, id) {
			case Frame(_, _, _, _, _, _, kids): kids;
			case _: null;
		}
	}

	/** Which container holds `id`, and in which slot. **/
	public static function parentOf(n:Node, id:String):Null<{id:String, index:Int}> {
		return switch n {
			case Frame(pid, _, _, _, _, _, kids):
				for (i in 0...kids.length)
					if (idOf(kids[i]) == id)
						return {id: pid, index: i};
				var hit = null;
				for (k in kids)
					if (hit == null)
						hit = parentOf(k, id);
				hit;
			case Each(_, _, template):
				parentOf(template, id);
			case _:
				null;
		}
	}

	static function isTemplate(n:Node, id:String):Bool {
		return switch n {
			case Each(_, _, template):
				idOf(template) == id || isTemplate(template, id);
			case Frame(_, _, _, _, _, _, kids):
				for (k in kids)
					if (isTemplate(k, id))
						return true;
				false;
			case _:
				false;
		}
	}

	static function has(n:Node, id:String):Bool {
		return find(n, id) != null;
	}

	static function ids(n:Node):Array<String> {
		final out = [idOf(n)];
		switch n {
			case Frame(_, _, _, _, _, _, kids):
				for (k in kids)
					for (id in ids(k))
						out.push(id);
			case Each(_, _, template):
				for (id in ids(template))
					out.push(id);
			case _:
		}
		return out;
	}

	static function withRoot(doc:Doc, root:Node):Doc {
		return {version: doc.version, root: root, state: doc.state, derived: doc.derived};
	}
}
