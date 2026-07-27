import kernel.App;
import kernel.input.HitTest;
import kernel.ir.Parse;
import kernel.ir.Types;
import kernel.layout.Measurer;
import kernel.layout.Types;
import kernel.state.Paths;
import kernel.state.Store;
import utest.Assert;
import utest.Test;

/**
	The whole loop against the real ledger document: tap → intent → state →
	geometry. Interaction is driven the way a viewport would drive it — by
	hit-testing resolved frames, never by naming nodes the app author wrote.
**/
class AppTest extends Test {
	static final M = new FixedMeasurer();
	static final VP:Viewport = {w: 800, h: 600};

	static function ledger():Doc {
		return switch Parse.parse(haxe.Resource.getString("ledger")) {
			case POk(doc): doc;
			case PErr(path, reason): throw 'ledger must parse: $path — $reason';
		}
	}

	static function records(s:Dynamic):Array<Dynamic> {
		return Paths.get(s, "records");
	}

	static function titles(s:Dynamic):Array<String> {
		return [for (r in records(s)) Reflect.field(r, "title")];
	}

	/** Tap the centre of the frame with this id — through the hit-tester. **/
	static function tapOn(store:Store, id:String):Store {
		final frames = App.frames(store.doc, store.state, VP, M);
		final target = Lambda.find(frames, f -> f.id == id);
		if (target == null)
			throw 'no frame "$id" on screen';

		final hit = HitTest.interactive(frames, target.x + target.w / 2, target.y + target.h / 2);
		Assert.equals(id, hit.id, 'hit-testing the centre of "$id" must reach it');
		return store.dispatch(Tap(hit.id));
	}

	static function typeInto(store:Store, id:String, text:String):Store {
		return store.dispatch(TextInput(id, text));
	}

	// ── the CRUD paths ────────────────────────────────────────────────────

	function testInitialStateHasTheDerivedTotal() {
		final s = Store.of(ledger());
		Assert.equals("30.00", Paths.get(s.state, "total"));
		Assert.equals("2", Paths.get(s.state, "count"));
	}

	function testCreate() {
		var s = Store.of(ledger());
		s = typeInto(s, "form.title", "Notebook");
		s = typeInto(s, "form.amount", "9.50");
		s = tapOn(s, "form.add");

		Assert.same(["Coffee beans", "Domain renewal", "Notebook"], titles(s.state));
		Assert.equals("39.50", Paths.get(s.state, "total"), "the total is derived, not stored");
		Assert.equals("", Paths.get(s.state, "draft.title"), "the draft clears after append");
	}

	function testUpdateGoesThroughLoadThenReplace() {
		var s = Store.of(ledger());
		s = tapOn(s, "rows[1]/row.edit");
		Assert.equals("Domain renewal", Paths.get(s.state, "draft.title"), "edit loads the row into the draft");

		s = typeInto(s, "form.title", "Domain renewal (2yr)");
		s = typeInto(s, "form.amount", "24.00");
		s = tapOn(s, "rows[1]/row.save");

		Assert.same(["Coffee beans", "Domain renewal (2yr)"], titles(s.state));
		Assert.equals("42.00", Paths.get(s.state, "total"));
	}

	function testDeleteRemovesExactlyThatRow() {
		var s = Store.of(ledger());
		s = tapOn(s, "rows[0]/row.delete");

		Assert.same(["Domain renewal"], titles(s.state));
		Assert.equals("12.00", Paths.get(s.state, "total"));
	}

	function testTheSameTemplateButtonDeletesDifferentRows() {
		final a = tapOn(Store.of(ledger()), "rows[0]/row.delete");
		final b = tapOn(Store.of(ledger()), "rows[1]/row.delete");
		Assert.same(["Domain renewal"], titles(a.state));
		Assert.same(["Coffee beans"], titles(b.state));
	}

	// ── the loop's guarantees ─────────────────────────────────────────────

	function testUndoRestoresStateAndGeometry() {
		final start = Store.of(ledger());
		final before = App.frames(start.doc, start.state, VP, M);

		final after = tapOn(tapOn(start, "rows[0]/row.delete"), "rows[0]/row.delete");
		Assert.equals(0, records(after.state).length);
		Assert.equals(2, after.depth);

		final back = after.undo().undo();
		Assert.same(titles(start.state), titles(back.state));
		Assert.same(before, App.frames(back.doc, back.state, VP, M), "undo restores geometry, not just state");
		Assert.equals(0, back.depth);
		Assert.equals(0, back.undo().depth, "undo at the root is a no-op");
	}

	function testDispatchNeverMutatesTheStateItWasGiven() {
		final s = Store.of(ledger());
		final snapshot = haxe.Json.stringify(s.state);
		tapOn(s, "rows[0]/row.delete");
		typeInto(s, "form.title", "x");
		Assert.equals(snapshot, haxe.Json.stringify(s.state));
	}

	function testInertEventsRecordNoHistory() {
		final s = Store.of(ledger());
		Assert.equals(0, s.dispatch(Tap("header.title")).depth, "tapping decoration does nothing");
		Assert.equals(0, s.dispatch(Tap("no-such-frame")).depth);
		Assert.equals(0, s.dispatch(TextInput("header.title", "x")).depth);
	}

	function testGeometryFollowsStateWithoutAnyRendererInvolved() {
		var s = Store.of(ledger());
		final rowsBefore = rowCount(s);
		s = tapOn(s, "form.add");
		Assert.equals(rowCount(s), rowsBefore + 1, "appending an empty draft still adds a row");

		s = tapOn(s, "rows[2]/row.delete");
		Assert.equals(rowsBefore, rowCount(s));
	}

	static function rowCount(s:Store):Int {
		var n = 0;
		for (f in App.frames(s.doc, s.state, VP, M))
			if (StringTools.endsWith(f.id, "/row"))
				n++;
		return n;
	}

	function testEveryRowIsReachableByPointAtEveryViewport() {
		final s = Store.of(ledger());
		final viewports:Array<Viewport> = [{w: 390, h: 844}, {w: 800, h: 600}, {w: 1440, h: 900}];
		for (vp in viewports) {
			final frames = App.frames(s.doc, s.state, vp, M);
			for (i in 0...2) {
				final id = 'rows[$i]/row.delete';
				final b = Lambda.find(frames, f -> f.id == id);
				Assert.notNull(b, '$id must be laid out at ${vp.w}x${vp.h}');
				Assert.equals(id, HitTest.interactive(frames, b.x + 1, b.y + 1).id);
			}
		}
	}
}
