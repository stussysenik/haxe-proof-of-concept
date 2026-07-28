package studio;

import kernel.App;
import kernel.ir.Parse;
import kernel.ir.Types;
import kernel.layout.Measurer;
import kernel.layout.Types;
import kernel.state.Paths;
import kernel.studio.Compose;
import kernel.studio.Session;
import kernel.theme.Theme;
import utest.Assert;
import utest.Test;

/**
	The studio, gated the way an app is gated — because it is one.

	Two claims are being held down here, and neither of them is about pixels:

	  1. **The chrome is a document.** The rail, the library and the inspector
	     parse, resolve against a theme, and solve through the same code every
	     fixture goes through. If that were untrue the tool would be a viewer with
	     a canvas inside it, which is what the first macOS build was.
	  2. **Navigation is the morph.** Going library → demo → editor → library
	     pairs frames by id and carries one store across all of it. What is
	     asserted is the *pairing*, not the picture: the same node ids on both
	     sides of a transition is what makes it an interpolation rather than a
	     swap.
**/
class StudioTest extends Test {
	static final M = new FixedMeasurer();
	static final VP:Viewport = {w: 1000, h: 700};
	static final POSES = ["library", "demo", "editor"];

	static function theme():Theme {
		return switch Themes.parse(haxe.Resource.getString("theme-studio")) {
			case TOk(t): t;
			case TErr(path, reason): throw 'the studio theme must parse: $path — $reason';
		}
	}

	static function pose(name:String):Doc {
		return switch Parse.parse(haxe.Resource.getString('studio-$name'), theme()) {
			case POk(d): d;
			case PErr(path, reason): throw 'studio-$name must parse: $path — $reason';
		}
	}

	static function session():Session {
		final map = new Map<String, Doc>();
		for (p in POSES)
			map.set(p, pose(p));
		return Session.of(map, "library");
	}

	static function ids(fs:Array<ResolvedFrame>):Map<String, Bool> {
		final m = new Map<String, Bool>();
		for (f in fs)
			m.set(f.id, true);
		return m;
	}

	static function byId(fs:Array<ResolvedFrame>, id:String):Null<ResolvedFrame> {
		return Lambda.find(fs, f -> f.id == id);
	}

	/** The state a document declares, as text — so "the poses share their state" is a string comparison. **/
	static function declared(name:String):String {
		final raw:Dynamic = haxe.Json.parse(haxe.Resource.getString('studio-$name'));
		return haxe.Json.stringify({state: Reflect.field(raw, "state"), derived: Reflect.field(raw, "derived")});
	}

	// ── 1. the chrome is a document ───────────────────────────────────────

	function testEveryPoseParsesAndSolvesLikeAnyApp() {
		for (name in POSES) {
			final doc = pose(name);
			final frames = App.frames(doc, App.initial(doc), VP, M);
			Assert.isTrue(frames.length > 0, '$name must solve to frames');
			// The rail is in every pose, and it is a real node with a real box.
			final railFrame = byId(frames, "studio.rail");
			Assert.notNull(railFrame, '$name must draw the rail');
			Assert.isTrue(railFrame.w > 0 && railFrame.h > 0, '$name rail must have a box');
		}
	}

	/** A pose without its theme is a broken pair, and the parser says which role. **/
	function testAPoseWithoutItsThemeIsRefusedWithAPath() {
		switch Parse.parse(haxe.Resource.getString("studio-library")) {
			case POk(_): Assert.fail("a roled document must not parse without a theme");
			case PErr(path, reason):
				Assert.isTrue(path.indexOf(".role") > 0, 'the path must name the role, got "$path"');
				Assert.isTrue(reason.indexOf("theme") >= 0, 'the reason must name the theme, got "$reason"');
		}
	}

	/**
		The poses are one application, so they declare one state. Nothing in the
		kernel enforces this — `Session` would happily hold three documents that
		disagree — so it is enforced here, where it is cheap, rather than
		discovered later as a value that resets when you navigate.
	**/
	function testThePosesShareOneStateAndOneSetOfDerivations() {
		final first = declared("library");
		for (name in POSES)
			Assert.equals(first, declared(name), '$name must declare the same state as library');
	}

	/** The library is a template like any other: its cards come from the state. **/
	function testTheLibraryIsItselfATemplate() {
		final doc = pose("library");
		final frames = App.frames(doc, App.initial(doc), VP, M);
		final cards = Lambda.count(frames, f -> StringTools.endsWith(f.id, "/card.open"));
		Assert.equals(6, cards, "one Open button per template in the state");
	}

	// ── 2. navigation is the morph ────────────────────────────────────────

	function testTheStartingPoseComesFromTheState() {
		Assert.equals("library", session().pose);
	}

	/**
		The scripted navigation: library → open a template → editor → back. Every
		step is an ordinary tap on an ordinary button, and the assertions are about
		identity — the store's state carried through, the frames paired.
	**/
	function testAScriptedNavigationPairsFramesAndKeepsTheStore() {
		var s = session();
		final startFrames = s.frames(VP, M);

		// Open the third template. This is `loadAt`, the same op a list row uses.
		s = s.dispatch(Tap("studio.library.cards[2]/card.open"));
		Assert.equals("Todo", Paths.get(s.store.state, "opened.title"));
		Assert.equals("library", s.pose, "opening a template must not navigate");

		// Now navigate. The rail button writes the pose; the document follows.
		final beforeState = s.store.state;
		s = s.dispatch(Tap("studio.rail.editor"));
		Assert.equals("editor", s.pose);
		Assert.isTrue(s.morphing, "a pose change must be in flight, not already applied");
		Assert.equals(0.0, s.t);

		// The store crossed the transition: same opened template, still there.
		Assert.equals("Todo", Paths.get(s.store.state, "opened.title"));
		Assert.notEquals(beforeState, s.store.state, "the pose write is a state change");

		// Mid-flight, both sides are present and the shell is paired.
		final mid = s.advance(Session.DURATION / 2).frames(VP, M);
		final live = ids(mid);
		for (id in ["studio", "studio.head", "studio.rail", "studio.rail.editor", "studio.stage"])
			Assert.isTrue(live.exists(id), 'the shell node "$id" must survive the transition');
		Assert.isTrue(live.exists("studio.inspector"), "the arriving inspector must be drawn");
		Assert.isTrue(live.exists("studio.library.heading"), "the leaving library must still be drawn");

		// And it settles exactly on the target pose.
		final settled = s.advance(Session.DURATION * 2);
		Assert.isFalse(settled.morphing);
		Assert.equals(1.0, settled.t);
		final end = ids(settled.frames(VP, M));
		Assert.isTrue(end.exists("studio.inspector"), "the editor's inspector must remain");
		Assert.isFalse(end.exists("studio.library.heading"), "the library must be gone once settled");

		// Back. The same nodes are the ones that came with us.
		final home = settled.dispatch(Tap("studio.rail.library")).advance(Session.DURATION * 2);
		Assert.equals("library", home.pose);
		Assert.equals("Todo", Paths.get(home.store.state, "opened.title"), "the store outlived two transitions");
		final shellStart = ids(startFrames);
		for (id in ids(home.frames(VP, M)).keys())
			if (StringTools.startsWith(id, "studio.head") || StringTools.startsWith(id, "studio.rail"))
				Assert.isTrue(shellStart.exists(id), 'the shell node "$id" is not the one we started with');
	}

	/**
		The pose is a field of the state, so undo walks back through a transition
		without leaving the document behind. This is the whole reason `retarget`
		exists — one undo, one step.
	**/
	function testUndoWalksBackThroughATransition() {
		var s = session().dispatch(Tap("studio.rail.demo")).advance(Session.DURATION * 2);
		Assert.equals("demo", s.pose);

		s = s.undo();
		Assert.equals("library", s.pose, "undo must restore the pose");
		Assert.isTrue(s.morphing, "and coming back is a transition too");

		final settled = s.advance(Session.DURATION * 2);
		Assert.isFalse(ids(settled.frames(VP, M)).exists("studio.inspector"));
		Assert.isTrue(ids(settled.frames(VP, M)).exists("studio.library.heading"));
	}

	/** A plain app is a studio with one pose: the same loop, nothing switched off. **/
	function testASingleDocumentRunsThroughTheSameLoop() {
		final doc = switch Parse.parse(haxe.Resource.getString("ledger")) {
			case POk(d): d;
			case PErr(path, reason): throw 'ledger must parse: $path — $reason';
		};
		final s = Session.single(doc);
		Assert.equals("", s.pose);
		Assert.isFalse(s.morphing);
		Assert.equals(App.frames(doc, App.initial(doc), VP, M).length, s.frames(VP, M).length);
	}

	// ── the hole: two documents, one frame ────────────────────────────────

	/**
		The demo pose leaves a hole and the opened document is solved at its size
		and moved into it. No nesting was added to the IR — the chrome cannot
		address the app and the app does not know it is inside anything. Placing a
		document is addition.
	**/
	function testAnOpenedDocumentIsSolvedIntoTheHole() {
		final chrome = pose("demo");
		final outer = App.frames(chrome, App.initial(chrome), VP, M);
		final box = Compose.hole(outer, "studio.stage.hole");
		Assert.notNull(box, "the demo pose must leave a hole");

		final app = switch Parse.parse(haxe.Resource.getString("ledger")) {
			case POk(d): d;
			case PErr(path, reason): throw 'ledger must parse: $path — $reason';
		};
		final within = Compose.within(box);
		Assert.equals(box.w, within.w);
		final inner = App.frames(app, App.initial(app), within, M);
		final all = Compose.into(outer, "studio.stage.hole", inner, "app");

		Assert.equals(outer.length + inner.length, all.length);
		final root = byId(all, "app/root");
		Assert.notNull(root, "the app's root must be in the composed frame");
		Assert.equals(box.x, root.x, "the app sits at the hole's origin");
		Assert.equals(box.y, root.y);
		Assert.isTrue(root.w <= box.w, "and inside it");

		// Routing back out is the inverse, and nothing else answers to it.
		Assert.equals("root", Compose.inner("app", "app/root"));
		Assert.isNull(Compose.inner("app", "studio.rail"));
	}

	/** A pose with no hole is legitimate — the library shows no app — and composing is then a no-op. **/
	function testAPoseWithNoHoleComposesToItself() {
		final chrome = pose("library");
		final outer = App.frames(chrome, App.initial(chrome), VP, M);
		Assert.isNull(Compose.hole(outer, "studio.stage.hole"));
		Assert.equals(outer.length, Compose.into(outer, "studio.stage.hole", [], "app").length);
	}
}
