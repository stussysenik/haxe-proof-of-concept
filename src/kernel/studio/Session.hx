package kernel.studio;

import kernel.App;
import kernel.ir.Types;
import kernel.layout.Measurer;
import kernel.layout.Types;
import kernel.morph.Morph;
import kernel.state.Paths;
import kernel.state.Store;

/**
	Navigation, and there is no router in it.

	The application's own chrome is a set of documents — one per **pose** — that
	share their state, their derivations and most of their node ids. Which pose is
	live is not a variable this class owns: it is a field of the state, written by
	the same `set` op any app uses, so the pose document is *derived* from the
	state rather than chosen beside it. That single decision is what removes the
	router:

	  - a rail button is an ordinary `Button` firing an ordinary intent,
	  - the document that follows is a map lookup,
	  - and the transition is `Morph.at` over two solves of the same store,
	    which the kernel has owned since M5.

	Nothing unmounts, nothing reloads, and the store is the same store on both
	sides — which is why "navigation is interpolation" is a description of the
	implementation rather than an aspiration about it.
**/
class Session {
	/** The state field the pose lives in. One word, and it is part of the protocol. **/
	public static inline final POSE = "pose";

	/** Seconds for a full transition. Taste, and the only number here that is. **/
	public static inline final DURATION = 0.28;

	public final poses:Map<String, Doc>;
	public final store:Store;

	/** The pose being left, while `t < 1`. `null` when nothing is in flight. **/
	public final leaving:Null<Doc>;

	public final t:Float;

	public static function of(poses:Map<String, Doc>, start:String):Session {
		final doc = poses.get(start);
		if (doc == null)
			throw 'no pose "$start"';
		return new Session(poses, Store.of(doc), null, 1);
	}

	/**
		One document, driven through the same loop. A plain app is a studio with a
		single pose, so the viewport has one code path rather than two.
	**/
	public static function single(doc:Doc):Session {
		return new Session(new Map(), Store.of(doc), null, 1);
	}

	function new(poses:Map<String, Doc>, store:Store, leaving:Null<Doc>, t:Float) {
		this.poses = poses;
		this.store = store;
		this.leaving = leaving;
		this.t = t;
	}

	public var pose(get, never):String;

	function get_pose():String {
		return poseOf(store.state);
	}

	public var morphing(get, never):Bool;

	function get_morphing():Bool {
		return leaving != null && t < 1;
	}

	// ── the loop ──────────────────────────────────────────────────────────

	public function dispatch(event:Event):Session {
		return settle(store.dispatch(event));
	}

	public function undo():Session {
		return settle(store.undo());
	}

	/** An author-time edit of the live pose. Never a transition — the ids are the same document's. **/
	public function withDoc(next:Doc):Session {
		return new Session(poses, store.withDoc(next), leaving, t);
	}

	/** `dt` in seconds. A settled session advances to nothing, so this is safe to call every frame. **/
	public function advance(dt:Float):Session {
		if (!morphing)
			return this;
		final next = t + dt / DURATION;
		return next >= 1 ? new Session(poses, store, null, 1) : new Session(poses, store, leaving, next);
	}

	public function frames(viewport:Viewport, measurer:Measurer):Array<ResolvedFrame> {
		final now = App.frames(store.doc, store.state, viewport, measurer);
		if (!morphing)
			return now;
		// Both sides are the same state. That is the M5 trick unchanged: one
		// store, two documents, pair by id and interpolate the numbers.
		return Morph.at(App.frames(leaving, store.state, viewport, measurer), now, t);
	}

	// ── the pose is a function of the state ───────────────────────────────

	/**
		Bring the document back in line with the state, and if that moved it, call
		the move a transition. Every entry point goes through here — a tap, an
		undo — so the invariant `doc == poses[state.pose]` cannot be broken by one
		of them forgetting.
	**/
	function settle(next:Store):Session {
		final want = poses.get(poseOf(next.state));
		if (want == null)
			return next == store ? this : new Session(poses, next, leaving, t);
		// The transition is measured from the document *on screen* to the one the
		// state now asks for — not from the one the incoming store happens to
		// carry. That distinction is the whole of undo: history restores state and
		// document together, so an undo across a transition would otherwise arrive
		// already aligned and read as a cut.
		if (store.doc == want)
			return next == store ? this : new Session(poses, next.retarget(want), leaving, t);
		return new Session(poses, next.retarget(want), store.doc, 0);
	}

	static function poseOf(state:Dynamic):String {
		final v = Paths.get(state, POSE);
		return Std.isOfType(v, String) ? v : "";
	}
}
