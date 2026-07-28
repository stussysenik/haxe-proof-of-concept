package platform.web;

import kernel.author.Drag;
import kernel.author.Edits;
import kernel.author.Edits.Edit;
import kernel.ir.Types;
import kernel.layout.Types.ResolvedFrame;
import platform.web.Scene.Instance;

/**
	The author-time surface: the drawn half of M8.

	It decides nothing about what a drag *means* — `kernel.author.Drag` already
	owns that, and is gated on three targets. This holds the transient state a
	gesture needs (what is grabbed, where the pointer is) and turns the kernel's
	answer into something you can see: the frame under the cursor, the ghost of
	the thing you are holding, and the container that would receive it.

	Everything here is deliberately *transient*. Nothing it holds survives a
	drop: the drop produces an `Edit`, the edit produces a document, and the
	document is the only thing that persists. A canvas that kept its own model
	of the layout beside the document is the failure mode this whole project
	exists to avoid.
**/
class Author {
	static inline final HOVER = 0x4C9AFF;
	static inline final TARGET = 0x2FBF71;
	static inline final GHOST = 0xFFFFFF;
	static inline final REFUSED = 0xE5534B;
	static inline final OUTLINE = 2.0;
	static inline final SLOT = 3.0;

	/** Off by default: the canvas runs the app until you ask to edit it. **/
	public var editing(default, null):Bool = false;

	var grabbed:Null<String> = null;
	var hover:Null<String> = null;
	var x:Float = 0;
	var y:Float = 0;

	public function new() {}

	public function toggle():Void {
		editing = !editing;
		grabbed = null;
		hover = null;
	}

	public var holding(get, never):Bool;

	function get_holding():Bool {
		return grabbed != null;
	}

	// ── the gesture ───────────────────────────────────────────────────────

	/** Grab whatever is under the point. The root is not draggable — nothing contains it. **/
	public function press(doc:Doc, frames:Array<ResolvedFrame>, px:Float, py:Float):Void {
		x = px;
		y = py;
		final hit = innermost(frames, px, py);
		grabbed = hit == null || Drag.nodeIdOf(hit) == Edits.idOf(doc.root) ? null : hit;
	}

	public function move(frames:Array<ResolvedFrame>, px:Float, py:Float):Void {
		x = px;
		y = py;
		hover = innermost(frames, px, py);
	}

	/**
		The drop, as the document sees it. Returns null when the gesture means
		nothing — which is most of them, and must stay cheap and silent.
	**/
	public function release(doc:Doc, frames:Array<ResolvedFrame>):Null<Edit> {
		final edit = grabbed == null ? null : Drag.drop(doc, frames, grabbed, x, y);
		grabbed = null;
		return edit;
	}

	/** What the current gesture would do, asked every frame so the answer can be drawn. **/
	public function preview(doc:Doc, frames:Array<ResolvedFrame>):Null<Edit> {
		return grabbed == null ? null : Drag.drop(doc, frames, grabbed, x, y);
	}

	// ── the drawing ───────────────────────────────────────────────────────

	/**
		Affordances, appended after the app's own instances so they sit on top.
		Note what is *not* here: the grabbed frame is never drawn at the pointer.
		A drag in this system cannot mean "put it at these coordinates" — there
		is no absolute position to invert a pixel into — so the ghost stays in
		its resolved box and the answer is shown where it will actually land.
	**/
	public function overlay(doc:Doc, frames:Array<ResolvedFrame>):Array<Instance> {
		final out:Array<Instance> = [];
		if (!editing)
			return out;

		if (grabbed == null) {
			if (hover != null)
				outline(out, frame(frames, hover), HOVER, OUTLINE);
			return out;
		}

		outline(out, frame(frames, grabbed), GHOST, OUTLINE);

		final edit = preview(doc, frames);
		switch edit {
			case Move(_, parentId, index):
				// Every instance of the container lights up, because the edit is
				// to the template: drop a frame into one row and every row moves.
				// The canvas showing that is the canvas telling the truth.
				for (f in frames)
					if (Drag.nodeIdOf(f.id) == parentId) {
						outline(out, f, TARGET, OUTLINE);
						slot(out, doc, frames, f, parentId, index);
					}
			case null:
				// Held over nowhere it can go. Saying so is the point — a refused
				// edit is information, not a silence (see `Edits.EditResult`).
				out.push(dot(x, y, REFUSED));
			case _:
		}
		return out;
	}

	/** The insertion line: where in the container's children the drop would land. **/
	function slot(out:Array<Instance>, doc:Doc, frames:Array<ResolvedFrame>, container:ResolvedFrame, parentId:String,
			index:Int):Void {
		final kids = Edits.childrenOf(doc.root, parentId);
		if (kids == null)
			return;

		final row = switch Edits.find(doc.root, parentId) {
			case Frame(_, Row, _, _, _, _, _): true;
			case _: false;
		}
		// The line sits before child `index`, or after the last one when the drop
		// is at the end. Instance ids are namespaced by the container's own, so a
		// row inside an `each` finds its own children and not another row's.
		final prefix = container.id.substr(0, container.id.length - parentId.length);
		final at = (i:Int) -> {
			final id = prefix + Edits.idOf(kids[i]);
			for (f in frames)
				if (f.id == id)
					return f;
			return null;
		};

		final before = index < kids.length ? at(index) : null;
		final after = index > 0 ? at(index - 1) : null;
		if (before == null && after == null)
			return;

		if (row) {
			final lx = before != null ? before.x : after.x + after.w;
			final box = before != null ? before : after;
			out.push(bar(lx - SLOT / 2, box.y, SLOT, box.h));
		} else {
			final ly = before != null ? before.y : after.y + after.h;
			final box = before != null ? before : after;
			out.push(bar(box.x, ly - SLOT / 2, box.w, SLOT));
		}
	}

	// ── instances ─────────────────────────────────────────────────────────

	static function outline(out:Array<Instance>, f:Null<ResolvedFrame>, color:Int, width:Float):Void {
		if (f == null)
			return;
		out.push({
			x: f.x, y: f.y, w: f.w, h: f.h,
			radius: 0, border: width,
			fill: 0, borderColor: color, alpha: 0.9,
			u: 0, v: 0, uw: 0, vh: 0, kind: Scene.KIND_BOX
		});
	}

	static function bar(x:Float, y:Float, w:Float, h:Float):Instance {
		return {
			x: x, y: y, w: Math.max(w, SLOT), h: Math.max(h, SLOT),
			radius: SLOT / 2, border: 0,
			fill: TARGET, borderColor: TARGET, alpha: 1,
			u: 0, v: 0, uw: 0, vh: 0, kind: Scene.KIND_BOX
		};
	}

	static function dot(x:Float, y:Float, color:Int):Instance {
		return {
			x: x - 5, y: y - 5, w: 10, h: 10,
			radius: 5, border: 0,
			fill: color, borderColor: color, alpha: 0.85,
			u: 0, v: 0, uw: 0, vh: 0, kind: Scene.KIND_BOX
		};
	}

	// ── lookup ────────────────────────────────────────────────────────────

	/**
		The deepest frame containing the point. `HitTest.interactive` answers a
		different question — which *control* was tapped — and an author can grab
		anything, including the containers that have no behaviour at all.
	**/
	static function innermost(frames:Array<ResolvedFrame>, px:Float, py:Float):Null<String> {
		var best:Null<ResolvedFrame> = null;
		for (f in frames) {
			if (px < f.x || py < f.y || px > f.x + f.w || py > f.y + f.h)
				continue;
			if (best == null || f.w * f.h <= best.w * best.h)
				best = f;
		}
		return best == null ? null : best.id;
	}

	static function frame(frames:Array<ResolvedFrame>, id:String):Null<ResolvedFrame> {
		for (f in frames)
			if (f.id == id)
				return f;
		return null;
	}
}
