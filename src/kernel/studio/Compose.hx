package kernel.studio;

import kernel.layout.Types;

/**
	Two documents, one frame.

	The studio's chrome leaves a **hole** — an ordinary `Frame` whose id the shell
	knows — and the document being worked on is solved at the size of that hole and
	moved into it. Nothing floats over anything: there is one array of resolved
	frames, one command buffer, one draw. That is rule 1 of `docs/STUDIO.md` as
	arithmetic.

	It works for the same reason the morph works: resolved geometry is plain
	numbers keyed by stable ids, so *placing* a document is addition. There is no
	nesting in the IR and this does not add any — an app is not a node inside the
	chrome, and the chrome cannot address it. It is a second solve, offset.

	Ids are namespaced with the same `/` the kernel already uses for `each`
	instances, which is what keeps the composed array collision-free and lets a
	viewport route a tap to the right document by reading its prefix.
**/
class Compose {
	public static inline final SEP = "/";

	public static function hole(frames:Array<ResolvedFrame>, id:String):Null<ResolvedFrame> {
		for (f in frames)
			if (f.id == id)
				return f;
		return null;
	}

	/** The viewport an inner document is solved at: the hole, and nothing about the window. **/
	public static function within(box:ResolvedFrame):Viewport {
		return {w: box.w, h: box.h};
	}

	/**
		`outer` with `inner` translated into `outer`'s `hole`. A missing hole means
		the live pose has nowhere to put a document — the outer frames come back
		untouched, because a pose that shows no app is a legitimate pose (the
		library is one) and not an error.
	**/
	public static function into(outer:Array<ResolvedFrame>, hole:String, inner:Array<ResolvedFrame>, prefix:String):Array<ResolvedFrame> {
		final box = Compose.hole(outer, hole);
		if (box == null)
			return outer;

		final out = outer.copy();
		for (f in inner)
			out.push({
				id: prefix + SEP + f.id,
				x: f.x + box.x,
				y: f.y + box.y,
				w: f.w,
				h: f.h,
				z: out.length,
				paint: f.paint,
				opacity: f.opacity
			});
		return out;
	}

	/** The composed id of `inner`'s node — and its inverse, for routing a hit back. **/
	public static function inner(prefix:String, id:String):Null<String> {
		final head = prefix + SEP;
		return StringTools.startsWith(id, head) ? id.substr(head.length) : null;
	}
}
