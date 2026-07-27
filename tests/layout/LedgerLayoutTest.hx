package layout;

import kernel.ir.Parse;
import kernel.ir.Types;
import kernel.layout.Layout;
import kernel.layout.Measurer;
import kernel.layout.Types;
import utest.Assert;
import utest.Test;

/**
	The invariants that must hold for a *real app document*, not a hand-built
	tree — at several viewports, on every target. This is the milestone's actual
	claim: layout of a real UI is pure math.
**/
class LedgerLayoutTest extends Test {
	static final M = new FixedMeasurer();
	static final VIEWPORTS:Array<Viewport> = [{w: 390, h: 844}, {w: 800, h: 600}, {w: 1440, h: 900}];

	static function ledger():Doc {
		return switch Parse.parse(haxe.Resource.getString("ledger")) {
			case POk(doc): doc;
			case PErr(path, reason): throw 'ledger must parse: $path — $reason';
		}
	}

	static function solve(vp:Viewport):Array<ResolvedFrame> {
		final doc = ledger();
		return kernel.App.frames(doc, kernel.App.initial(doc), vp, M);
	}

	static function contains(outer:ResolvedFrame, inner:ResolvedFrame):Bool {
		final eps = 0.001;
		return inner.x >= outer.x - eps
			&& inner.y >= outer.y - eps
			&& inner.x + inner.w <= outer.x + outer.w + eps
			&& inner.y + inner.h <= outer.y + outer.h + eps;
	}

	function testSolveIsDeterministic() {
		for (vp in VIEWPORTS)
			Assert.same(solve(vp), solve(vp));
	}

	function testEveryInstanceIdIsUnique() {
		for (vp in VIEWPORTS) {
			final seen = new Map<String, Bool>();
			for (f in solve(vp)) {
				Assert.isFalse(seen.exists(f.id), 'duplicate frame id "${f.id}"');
				seen.set(f.id, true);
			}
		}
	}

	function testBoundRecordsBothRender() {
		for (vp in VIEWPORTS) {
			final titles = [
				for (f in solve(vp))
					switch f.paint {
						case PText(t, _, _, _) if (t != ""): t;
						case _: continue;
					}
			];
			Assert.contains("Coffee beans", titles);
			Assert.contains("Domain renewal", titles);
			Assert.contains("30.00", titles);
		}
	}

	function testRowInstancesAreNamespacedAndOrdered() {
		final fs = solve(VIEWPORTS[1]);
		final zeroth = Lambda.find(fs, f -> f.id == "rows[0]/row");
		final first = Lambda.find(fs, f -> f.id == "rows[1]/row");
		Assert.notNull(zeroth);
		Assert.notNull(first);
		Assert.isTrue(first.y > zeroth.y, "second record sits below the first");
		Assert.equals(zeroth.h, first.h, "identically shaped records share a height");
	}

	function testEveryFrameFitsInsideTheHeaderRowItBelongsTo() {
		for (vp in VIEWPORTS) {
			final fs = solve(vp);
			final header = Lambda.find(fs, f -> f.id == "header");
			for (f in fs)
				if (StringTools.startsWith(f.id, "header."))
					Assert.isTrue(contains(header, f), '${f.id} escapes the header at ${vp.w}x${vp.h}');
		}
	}

	function testRowSiblingsDoNotOverlap() {
		for (vp in VIEWPORTS) {
			final fs = solve(vp);
			final row = Lambda.find(fs, f -> f.id == "rows[0]/row");
			final kids = [for (f in fs) if (StringTools.startsWith(f.id, "rows[0]/row.")) f];
			Assert.isTrue(kids.length >= 4);
			kids.sort((a, b) -> a.x < b.x ? -1 : (a.x > b.x ? 1 : 0));
			for (i in 1...kids.length)
				Assert.isTrue(kids[i].x >= kids[i - 1].x + kids[i - 1].w - 0.001,
					'${kids[i].id} overlaps ${kids[i - 1].id} at ${vp.w}x${vp.h}');
			Assert.isTrue(contains(row, kids[0]));
		}
	}

	function testHeaderTotalTracksTheRightEdgeOfTheViewport() {
		// The spacer's flexGrow is what pushes the total right; a wider viewport
		// must move it, or the flex distribution is not actually doing anything.
		final narrow = Lambda.find(solve(VIEWPORTS[0]), f -> f.id == "header.total");
		final wide = Lambda.find(solve(VIEWPORTS[2]), f -> f.id == "header.total");
		Assert.isTrue(wide.x > narrow.x + 500, 'total moved from ${narrow.x} to ${wide.x}');
	}

	function testRootCoversTheViewport() {
		for (vp in VIEWPORTS) {
			final root = solve(vp)[0];
			Assert.equals("root", root.id);
			Assert.equals(vp.w, root.w);
			Assert.equals(vp.h, root.h);
		}
	}
}
