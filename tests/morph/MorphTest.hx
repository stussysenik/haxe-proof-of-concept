package morph;

import kernel.App;
import kernel.ir.Parse;
import kernel.ir.Types;
import kernel.layout.Measurer;
import kernel.layout.Types;
import kernel.morph.Ease;
import kernel.morph.Morph;
import kernel.state.Paths;
import kernel.state.Store;
import utest.Assert;
import utest.Test;

class MorphTest extends Test {
	static final M = new FixedMeasurer();
	static final VP:Viewport = {w: 900, h: 700};

	static function f(id:String, x:Float, y:Float, w:Float, h:Float, ?paint:Paint):ResolvedFrame {
		return {id: id, x: x, y: y, w: w, h: h, z: 0, paint: paint == null ? PBox(cast {}) : paint, opacity: 1};
	}

	static function byId(fs:Array<ResolvedFrame>, id:String):Null<ResolvedFrame> {
		return Lambda.find(fs, x -> x.id == id);
	}

	static function doc(resource:String):Doc {
		return switch Parse.parse(haxe.Resource.getString(resource)) {
			case POk(d): d;
			case PErr(path, reason): throw '$resource must parse: $path — $reason';
		}
	}

	// ── the curve ─────────────────────────────────────────────────────────

	function testEaseHasExactEndpointsAndSettlesMonotonically() {
		Assert.equals(0.0, Ease.spring(0));
		Assert.equals(1.0, Ease.spring(1));
		Assert.equals(0.0, Ease.spring(-0.5));
		Assert.equals(1.0, Ease.spring(2));

		var prev = -1.0;
		for (i in 0...21) {
			final v = Ease.spring(i / 20);
			Assert.isTrue(v > prev, 'spring must increase at t=${i / 20}');
			Assert.isTrue(v <= 1.0, "a critically damped spring never overshoots");
			prev = v;
		}
	}

	// ── pairing ───────────────────────────────────────────────────────────

	function testEndpointsAreTheInputsExactly() {
		final a = [f("x", 0, 0, 10, 10)];
		final b = [f("x", 100, 0, 10, 10)];
		Assert.same(a, Morph.at(a, b, 0));
		Assert.same(b, Morph.at(a, b, 1));
	}

	function testPairedFramesInterpolateTheirBox() {
		final a = [f("x", 0, 0, 10, 20)];
		final b = [f("x", 100, 50, 30, 20)];
		final mid = byId(Morph.at(a, b, 0.5), "x");

		final k = Ease.spring(0.5);
		Assert.floatEquals(100 * k, mid.x);
		Assert.floatEquals(50 * k, mid.y);
		Assert.floatEquals(10 + 20 * k, mid.w);
		Assert.equals(1.0, mid.opacity);
	}

	function testUnpairedFramesFadeOutAndIn() {
		final a = [f("leaving", 0, 0, 10, 10)];
		final b = [f("arriving", 0, 0, 10, 10)];
		final mid = Morph.at(a, b, 0.5);
		final k = Ease.spring(0.5);

		Assert.equals(2, mid.length);
		Assert.floatEquals(1 - k, byId(mid, "leaving").opacity);
		Assert.floatEquals(k, byId(mid, "arriving").opacity);
		Assert.isTrue(byId(mid, "leaving").z < byId(mid, "arriving").z, "what is leaving paints underneath");
	}

	function testInterpolationIsMonotoneAcrossTheWholeMorph() {
		final a = [f("x", 0, 0, 10, 10)];
		final b = [f("x", 400, 0, 10, 10)];
		var prev = -1.0;
		for (i in 0...21) {
			final x = byId(Morph.at(a, b, i / 20), "x").x;
			Assert.isTrue(x > prev);
			prev = x;
		}
		Assert.equals(400.0, prev);
	}

	function testColoursInterpolate() {
		Assert.equals(0x808080, Morph.color(0x000000, 0xFFFFFF, 0.5019607843137255));
		Assert.equals(0xFF0000, Morph.color(0xFF0000, 0x00FF00, 0));
		Assert.equals(0x00FF00, Morph.color(0xFF0000, 0x00FF00, 1));

		final a = [f("x", 0, 0, 10, 10, PBox(cast {fill: 0x000000, cornerRadius: 0}))];
		final b = [f("x", 0, 0, 10, 10, PBox(cast {fill: 0xFFFFFF, cornerRadius: 20}))];
		switch byId(Morph.at(a, b, 0.5), "x").paint {
			case PBox(style):
				Assert.isTrue(style.fill > 0x000000 && style.fill < 0xFFFFFF);
				Assert.floatEquals(20 * Ease.spring(0.5), style.cornerRadius);
			case other:
				Assert.fail('expected PBox, got $other');
		}
	}

	// ── the actual claim: one state, two documents ────────────────────────

	function testTheSameStoreDrivesBothDocumentsAndTheMorphBetweenThem() {
		// One store. Edit through the dense layout, render through both.
		var store = Store.of(doc("ledger"));
		store = store.dispatch(TextInput("form.title", "Ink cartridges"));
		store = store.dispatch(TextInput("form.amount", "31.00"));
		store = store.dispatch(Tap("form.add"));

		final dense = App.frames(doc("ledger"), store.state, VP, M);
		final editorial = App.frames(doc("ledger-editorial"), store.state, VP, M);

		Assert.equals("61.00", Paths.get(store.state, "total"));

		for (frames in [dense, editorial])
			Assert.notNull(Lambda.find(frames, f -> switch f.paint {
				case PText("Ink cartridges", _, _, _): true;
				case _: false;
			}), "the record survives the layout it is rendered through");

		// Every row exists in both, so the morph carries them rather than
		// cross-fading them — that is the whole trick.
		final mid = Morph.at(dense, editorial, 0.5);
		for (i in 0...3) {
			final id = 'rows[$i]/row.title';
			Assert.equals(1.0, byId(mid, id).opacity, '$id is carried, not faded');
			final from = byId(dense, id);
			final to = byId(editorial, id);
			final now = byId(mid, id);
			Assert.isTrue((now.y - from.y) * (to.y - from.y) >= 0, '$id travels toward its target');
		}

		Assert.same(dense, Morph.at(dense, editorial, 0));
		Assert.same(editorial, Morph.at(dense, editorial, 1));
	}

	function testTheTwoLayoutsAreGenuinelyDifferent() {
		final state = App.initial(doc("ledger"));
		final dense = App.frames(doc("ledger"), state, VP, M);
		final editorial = App.frames(doc("ledger-editorial"), state, VP, M);

		final a = byId(dense, "rows[0]/row");
		final b = byId(editorial, "rows[0]/row");
		Assert.isTrue(b.h > a.h * 2, 'editorial rows are taller (${a.h} -> ${b.h})');
		Assert.notEquals(byId(dense, "header.title").h, byId(editorial, "header.title").h);
	}
}
