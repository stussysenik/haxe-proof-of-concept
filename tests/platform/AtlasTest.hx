package platform;

import kernel.App;
import kernel.ir.Parse;
import kernel.layout.Measurer;
import platform.web.Atlas;
import platform.web.BmfAtlas;
import utest.Assert;
import utest.Test;

/**
	`Measurer` exists so the solver never learns what a font is. These tests
	hold that seam: real metrics arrive through the interface, and the solver
	compiles and behaves identically on either side of it.
**/
class AtlasTest extends Test {
	final atlas = new FixedAtlas();

	function testAtlasMeasurerAgreesWithTheStubItReplaces() {
		final a = new AtlasMeasurer(atlas);
		final f = new FixedMeasurer();
		for (s in ["", "a", "hello world", "Ledger 2026"]) {
			for (size in [12.0, 14.0, 32.0]) {
				Assert.floatEquals(f.measure(s, size, 400).w, a.measure(s, size, 400).w);
				Assert.floatEquals(f.measure(s, size, 400).h, a.measure(s, size, 400).h);
			}
		}
	}

	/** Unmapped code points advance nothing rather than throwing. */
	function testUnmappedCodePointsAreSkipped() {
		Assert.floatEquals(0, new AtlasMeasurer(atlas).measure("→→", 20, 400).w);
		Assert.isNull(atlas.glyph("→".charCodeAt(0)));
	}

	// ── the real bake ─────────────────────────────────────────────────────

	static function inter():BmfAtlas {
		return BmfAtlas.parse(haxe.Resource.getString("atlas-inter"));
	}

	/**
		Golden metrics, derived by hand from the generator's own numbers
		(Inter-Regular baked at 42px: base 42.6875, lineHeight 50.8184, page
		512×256; glyph `A` is 31×35 at (64,124), xadvance 28.9775, xoffset -1,
		yoffset 11.6875). If the bake is ever regenerated these move, and they
		should — silently drifting metrics is the failure this guards.
	**/
	function testTheBakeNormalisesToEm() {
		final a = inter();
		Assert.equals(512, a.pageWidth);
		Assert.equals(256, a.pageHeight);
		Assert.floatEquals(4, a.distanceRange);
		Assert.floatEquals(42.6875 / 42, a.ascender());
		Assert.floatEquals(50.8184 / 42, a.lineHeight());

		final g = a.glyph("A".charCodeAt(0));
		Assert.notNull(g);
		Assert.floatEquals(28.9775 / 42, g.advance);
		Assert.floatEquals(-1 / 42, g.x);
		Assert.floatEquals((11.6875 - 42.6875) / 42, g.y);
		Assert.floatEquals(31 / 42, g.w);
		Assert.floatEquals(64 / 512, g.u);
		Assert.floatEquals(124 / 256, g.v);
		Assert.floatEquals(31 / 512, g.uw);
		Assert.floatEquals(35 / 256, g.vh);
	}

	/** Every printable ASCII character must draw; a hole would render as a gap. */
	function testEveryPrintableAsciiIsPresent() {
		final a = inter();
		for (code in 32...127)
			Assert.notNull(a.glyph(code), 'missing glyph $code');
		Assert.isNull(a.glyph(31));
	}

	/** Space advances and draws nothing — the invariant `Scene` relies on. */
	function testSpaceAdvancesWithoutABox() {
		final g = inter().glyph(32);
		Assert.isTrue(g.advance > 0);
		Assert.floatEquals(0, g.w);
		Assert.floatEquals(0, g.h);
	}

	/** A proportional face must not measure like the monospace stand-in. */
	function testRealMetricsAreProportional() {
		final m = new AtlasMeasurer(inter());
		Assert.isTrue(m.measure("i", 100, 400).w < m.measure("W", 100, 400).w);
		Assert.floatEquals(m.measure("ab", 100, 400).w, m.measure("a", 100, 400).w + m.measure("b", 100, 400).w);
	}

	/** Swapping the measurer must not move a single frame of a real document. */
	function testTheSolverIsUnchangedByTheSwap() {
		final doc = switch Parse.parse(haxe.Resource.getString("ledger")) {
			case POk(d): d;
			case PErr(path, reason): throw 'ledger must parse: $path — $reason';
		};
		final vp:kernel.layout.Types.Viewport = {w: 900.0, h: 640.0};
		final state = App.initial(doc);
		final withStub = App.frames(doc, state, vp, new FixedMeasurer());
		final withAtlas = App.frames(doc, state, vp, new AtlasMeasurer(atlas));
		Assert.equals(withStub.length, withAtlas.length);
		for (i in 0...withStub.length) {
			Assert.equals(withStub[i].id, withAtlas[i].id);
			Assert.floatEquals(withStub[i].x, withAtlas[i].x);
			Assert.floatEquals(withStub[i].y, withAtlas[i].y);
			Assert.floatEquals(withStub[i].w, withAtlas[i].w);
			Assert.floatEquals(withStub[i].h, withAtlas[i].h);
		}
	}
}
