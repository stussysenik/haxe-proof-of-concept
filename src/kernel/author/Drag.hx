package kernel.author;

import kernel.author.Edits;
import kernel.ir.Types;
import kernel.layout.Types;

/**
	The inversion: a drop point becomes an edit. This is the only place in the
	kernel that reads geometry in order to *write* the document, and it is
	deliberately thin — it decides which container and which slot, and hands the
	actual change to the closed vocabulary in `Edits`.

	What it never does is write a position. `ResolvedFrame.x/y` are outputs of
	the solver; there is no absolute positioning to invert them into. A drag can
	only mean "this node now belongs in that slot", so that is all this returns.

	**The rule, in one line: the level you point at is the level you edit.** The
	drop lands in the innermost container under the point, and the slot is chosen
	among *that* container's children. Pointing at a row's gap or padding
	reorders the row; pointing inside one of its children edits that child
	instead. One rule, no modes and no tuned edge bands — a canvas that wants a
	forgiving edge affordance snaps the point before asking, which keeps the
	affordance in the viewport where it can be seen and the semantics here where
	they can be tested.
**/
/** A slot candidate's geometry — a child's box, or an each's whole span. **/
private typedef Box = {
	final x:Float;
	final y:Float;
	final w:Float;
	final h:Float;
}

class Drag {
	/**
		The node a grabbed frame edits. Resolved frames carry *instance* ids
		(`items[0]/item.title`), and an instance is not a thing the document
		contains — so dragging row 2 edits the template, and every row moves.
		Reordering the rows themselves is a state op, which M4 already owns.
	**/
	public static function nodeIdOf(frameId:String):String {
		final cut = frameId.lastIndexOf("/");
		return cut < 0 ? frameId : frameId.substr(cut + 1);
	}

	/**
		What dropping the grabbed frame at (x, y) means, or null if it means
		nothing (an unknown grab, the root, or nowhere to put it).
	**/
	public static function drop(doc:Doc, frames:Array<ResolvedFrame>, grabbedFrameId:String, x:Float, y:Float):Null<Edit> {
		final nodeId = nodeIdOf(grabbedFrameId);
		final node = Edits.find(doc.root, nodeId);
		if (node == null || nodeId == Edits.idOf(doc.root))
			return null;

		final target = container(doc, frames, node, x, y);
		if (target == null)
			return null;

		final parentId = nodeIdOf(target.id);
		final dir = dirOf(doc, parentId);
		if (dir == null)
			return null;

		return Move(nodeId, parentId, slot(dir, spans(doc, frames, target, parentId), x, y));
	}

	// -- which container -----------------------------------------------------

	/**
		The innermost container under the point that is not the dragged subtree
		itself. Frames are in painter's order, so scanning backwards finds the
		deepest box first — the same walk the hit-tester does, with one extra
		condition: you cannot drop a node into its own descendant.
	**/
	static function container(doc:Doc, frames:Array<ResolvedFrame>, dragged:Node, x:Float, y:Float):Null<ResolvedFrame> {
		var i = frames.length;
		while (i-- > 0) {
			final f = frames[i];
			if (x < f.x || x >= f.x + f.w || y < f.y || y >= f.y + f.h)
				continue;
			final id = nodeIdOf(f.id);
			if (Edits.find(dragged, id) != null)
				continue; // the dragged node, or something inside it
			if (dirOf(doc, id) != null)
				return f;
		}
		return null;
	}

	static function dirOf(doc:Doc, nodeId:String):Null<Dir> {
		return switch Edits.find(doc.root, nodeId) {
			case Frame(_, dir, _, _, _, _, _): dir;
			case _: null;
		}
	}

	/**
		One box per *document* child of the target container, in document order.

		The two do not correspond one-to-one: an `each` is a single child of the
		document that occupies as many boxes as it has items. A slot is a
		position among the document's children, so an each has to collapse to
		the span its instances cover — otherwise a drop into a grid of rows
		would count tiles and hand back a slot that does not exist.
	**/
	static function spans(doc:Doc, frames:Array<ResolvedFrame>, target:ResolvedFrame, parentId:String):Array<Box> {
		final prefix = target.id.substr(0, target.id.length - parentId.length);
		final kids = Edits.childrenOf(doc.root, parentId);
		final out:Array<Box> = [];
		if (kids == null)
			return out;

		for (k in kids) {
			final id = prefix + Edits.idOf(k);
			// An each emits `<prefix><id>[i]/…` and nothing under its own id.
			final union = switch k {
				case Each(_, _, _): span(frames, id + "[");
				case _: exact(frames, id);
			};
			// A child with no geometry at all (an each over an empty list) still
			// holds a slot; a zero box simply never counts as passed.
			out.push(union == null ? {x: target.x, y: target.y, w: 0, h: 0} : union);
		}
		return out;
	}

	static function exact(frames:Array<ResolvedFrame>, id:String):Null<Box> {
		for (f in frames)
			if (f.id == id)
				return {x: f.x, y: f.y, w: f.w, h: f.h};
		return null;
	}

	static function span(frames:Array<ResolvedFrame>, prefix:String):Null<Box> {
		var box:Null<Box> = null;
		for (f in frames) {
			if (!StringTools.startsWith(f.id, prefix))
				continue;
			box = box == null ? {x: f.x, y: f.y, w: f.w, h: f.h} : {
				x: Math.min(box.x, f.x),
				y: Math.min(box.y, f.y),
				w: Math.max(box.x + box.w, f.x + f.w) - Math.min(box.x, f.x),
				h: Math.max(box.y + box.h, f.y + f.h) - Math.min(box.y, f.y)
			};
		}
		return box;
	}

	// -- which slot ----------------------------------------------------------

	/**
		Midpoints along the container's main axis: a child is "before" the drop
		point once the point passes its centre, which is the only rule that
		behaves at both ends of a list without a special case.
	**/
	static function slot(dir:Dir, kids:Array<Box>, x:Float, y:Float):Int {
		// A stack has no main axis, so the point chooses the parent and nothing
		// else; the node lands on top, which is what z-order means.
		if (dir == Stack)
			return kids.length;

		var n = 0;
		for (k in kids) {
			final before = switch dir {
				case Row: x > k.x + k.w / 2;
				case Column: y > k.y + k.h / 2;
				// Reading order: a whole line above the point is before it, and
				// within the point's own line it is the usual midpoint rule.
				case Grid(_): y >= k.y + k.h || (y >= k.y && x > k.x + k.w / 2);
				case Stack: false;
			};
			if (before)
				n++;
		}
		return n;
	}
}
