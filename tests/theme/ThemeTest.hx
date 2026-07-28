package theme;

import kernel.ir.Parse;
import kernel.ir.Types;
import kernel.ir.Write;
import kernel.layout.Layout;
import kernel.layout.Measurer;
import kernel.layout.Types.ResolvedFrame;
import kernel.theme.Theme;
import utest.Assert;
import utest.Test;

/**
	`app = document × theme`. Every assertion here is a string or a number on
	three targets — role resolution is a pure function of two documents, so it
	needs no renderer to be proven, and the fidelity gate never learns it happened.
**/
class ThemeTest extends Test {
	static final M = new FixedMeasurer();

	static function theme(name:String):Theme {
		return switch Themes.parse(haxe.Resource.getString('theme-$name')) {
			case TOk(t): t;
			case TErr(path, reason): throw 'theme $name failed to parse at $path: $reason';
		}
	}

	static function doc(name:String, ?t:Theme):Doc {
		return switch Parse.parse(haxe.Resource.getString(name), t) {
			case POk(d): d;
			case PErr(path, reason): throw 'fixture $name failed to parse at $path: $reason';
		}
	}

	static function solve(d:Doc):Array<ResolvedFrame> {
		return Layout.solve(d, {w: 1000, h: 700}, M);
	}

	// -- the load-bearing one ------------------------------------------------

	/**
		`board.ir.json` is `trello.ir.json` with every literal style replaced by
		the role that stands for it. Resolved against the default theme it must
		come back *byte-identical* to the hand-authored board — which is the whole
		claim of `app = document × theme` stated as a string comparison. If a role
		ever resolves to anything other than what it replaced, this is the test
		that says so, and it says it without a browser.
	**/
	function testThemedBoardIsTheLiteralBoard() {
		Assert.equals(Write.write(doc("trello")), Write.write(doc("board", theme("default"))));
	}

	function testEveryShippedThemeResolvesTheBoard() {
		for (name in ["default", "editorial", "terminal"])
			Assert.isTrue(solve(doc("board", theme(name))).length > 0, 'the board solves under the $name theme');
	}

	/** Same document × same theme → the same output, every time, every target. **/
	function testResolutionIsDeterministic() {
		Assert.equals(Write.write(doc("board", theme("editorial"))), Write.write(doc("board", theme("editorial"))));
	}

	/** A document with no roles is untouched: passing a theme changes nothing. **/
	function testARolelessDocumentIsUnchanged() {
		for (name in ["ledger", "todo", "instagram", "trello"])
			Assert.equals(Write.write(doc(name)), Write.write(doc(name, theme("terminal"))), '$name ignores a theme it does not use');
	}

	// -- the four rules ------------------------------------------------------

	/** Themes are defaults, never overrides: a document keeps the last word. **/
	function testALiteralStyleBeatsItsRole() {
		final json = '{"version":0,"root":{"type":"frame","id":"r","role":"surface.page","dir":"column",'
			+ '"style":{"fill":"#123456"},"children":[]}}';
		switch Parse.parse(json, theme("default")) {
			case POk(d): switch d.root {
					case Frame(_, _, _, _, _, style, _): Assert.equals(0x123456, style.fill);
					case other: Assert.fail('expected a frame, got $other');
				}
			case PErr(path, reason): Assert.fail('$path — $reason');
		}
	}

	/** Paint may restyle a box; it may never move one. **/
	function testPaintDoesNotMoveABox() {
		final before = solve(doc("board", theme("default")));
		final after = solve(doc("board", theme("repaint")));
		Assert.equals(before.length, after.length);
		for (i in 0...before.length) {
			Assert.equals(before[i].id, after[i].id);
			Assert.floatEquals(before[i].x, after[i].x);
			Assert.floatEquals(before[i].y, after[i].y);
			Assert.floatEquals(before[i].w, after[i].w);
			Assert.floatEquals(before[i].h, after[i].h);
		}
	}

	/**
		A role that changes text `size` *is* allowed to re-solve — size has always
		come from content and sizing. The pair above and this one are the whole of
		rule 3: paint is inert, type is not.
	**/
	function testTypeLegitimatelyReSolves() {
		final a = solve(doc("board", theme("default")));
		final b = solve(doc("board", theme("editorial")));
		var moved = false;
		for (i in 0...a.length)
			if (a[i].h != b[i].h || a[i].y != b[i].y)
				moved = true;
		Assert.isTrue(moved, "a theme that sets larger type re-solves the document");
	}

	function testAnUnknownRoleIsAPathedError() {
		final json = '{"version":0,"root":{"type":"rect","id":"r","role":"surface.nope"}}';
		switch Parse.parse(json, theme("default")) {
			case POk(_): Assert.fail("an unknown role must be refused");
			case PErr(path, reason):
				Assert.equals("$.root.role", path);
				Assert.stringContains("unknown role", reason);
		}
	}

	/** An unresolved role is a broken pair, and silence there is how one ships. **/
	function testARoleWithoutAThemeIsAnError() {
		switch Parse.parse('{"version":0,"root":{"type":"rect","id":"r","role":"accent"}}') {
			case POk(_): Assert.fail("a role with no theme must be refused");
			case PErr(path, reason):
				Assert.equals("$.root.role", path);
				Assert.stringContains("needs a theme", reason);
		}
	}

	function testRolesResolveInsideAnEachTemplate() {
		// The board's cards live inside `each`; if the walk missed templates the
		// byte-identity above would still pass for everything outside the loop.
		Assert.stringContains('"fill": "#FFFFFF"', Write.write(doc("board", theme("default"))));
	}

	// -- the theme morph -----------------------------------------------------

	/**
		Step 3 of `docs/STUDIO.md`, and it costs nothing: a theme morph is the M5
		morph pointed at paint. Because both sides are the *same document*, every
		id pairs — so unlike a layout morph there is nothing to fade, and "same
		board, three themes, interpolating" is arithmetic we already own.
	**/
	function testAThemeMorphPairsEveryFrame() {
		final a = solve(doc("board", theme("default")));
		final b = solve(doc("board", theme("terminal")));
		final mid = kernel.morph.Morph.at(a, b, 0.5);
		Assert.equals(a.length, mid.length);
		for (i in 0...mid.length) {
			Assert.equals(b[i].id, mid[i].id);
			Assert.floatEquals(1.0, mid[i].opacity, 'no frame fades in a theme morph (${mid[i].id})');
		}
	}

	function testAThemeMorphInterpolatesPaintAndKeepsItsEndpointsExact() {
		final a = solve(doc("board", theme("default")));
		final b = solve(doc("board", theme("terminal")));
		Assert.equals(fill(a, "root"), fill(kernel.morph.Morph.at(a, b, 0), "root"));
		Assert.equals(fill(b, "root"), fill(kernel.morph.Morph.at(a, b, 1), "root"));

		// default page #F1F2F4 → terminal page #0B0F0C: halfway is neither.
		final mid = fill(kernel.morph.Morph.at(a, b, 0.5), "root");
		Assert.isTrue(mid != fill(a, "root") && mid != fill(b, "root"), "the page fill is between the two themes");
		final r = (c:Int) -> (c >> 16) & 0xFF;
		Assert.isTrue(r(mid) < r(fill(a, "root")) && r(mid) > r(fill(b, "root")), "each channel moves monotonically");
	}

	static function fill(fs:Array<ResolvedFrame>, id:String):Int {
		for (f in fs)
			if (f.id == id)
				switch f.paint {
					case PBox(s) if (s.fill != null): return s.fill;
					case _:
				}
		throw 'no filled frame "$id"';
	}

	// -- the theme document itself -------------------------------------------

	function testThemeRejectsAnUnknownProperty() {
		switch Themes.parse('{"version":0,"roles":{"a":{"fill":"#FFFFFF","letterSpacing":2}}}') {
			case TOk(_): Assert.fail("an unknown role property must be refused");
			case TErr(path, reason):
				Assert.equals("$.roles.a.letterSpacing", path);
				Assert.stringContains("unknown role property", reason);
		}
	}

	function testThemeRejectsAnEmptyRole() {
		switch Themes.parse('{"version":0,"roles":{"a":{}}}') {
			case TOk(_): Assert.fail("an empty role must be refused");
			case TErr(path, _): Assert.equals("$.roles.a", path);
		}
	}

	function testThemeRejectsTheWrongVersion() {
		switch Themes.parse('{"version":1,"roles":{}}') {
			case TOk(_): Assert.fail("a future theme version must be refused");
			case TErr(path, _): Assert.equals("$.version", path);
		}
	}

	function testThemeRejectsGarbage() {
		switch Themes.parse("{ not json") {
			case TOk(_): Assert.fail("invalid JSON must be refused");
			case TErr(path, _): Assert.equals("$", path);
		}
	}

	/** A bad colour in a theme fails where every other bad colour fails. **/
	function testABadColourInAThemeFailsAtTheNode() {
		final t = switch Themes.parse('{"version":0,"roles":{"accent":{"fill":"red"}}}') {
			case TOk(x): x;
			case TErr(path, reason): throw '$path — $reason';
		}
		switch Parse.parse('{"version":0,"root":{"type":"rect","id":"r","role":"accent"}}', t) {
			case POk(_): Assert.fail("a role carrying a bad colour must be refused");
			case PErr(path, reason):
				Assert.equals("$.root.style.fill", path);
				Assert.stringContains("#RRGGBB", reason);
		}
	}
}
