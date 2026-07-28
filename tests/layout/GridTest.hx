package layout;

import kernel.ir.Parse;
import kernel.layout.Layout;
import kernel.layout.Measurer;
import kernel.layout.Types;
import utest.Assert;
import utest.Test;

/**
	Grid geometry, in exact numbers. A grid's cell width is arithmetic, so its
	whole layout is predictable on paper — which is the point of declaring the
	column count instead of measuring a wrap.
**/
class GridTest extends Test {
	static final M = new FixedMeasurer();

	/** Five square tiles in a 3-column grid, nested so the grid sizes itself. **/
	static function doc(cols:Int, gap:Float, tiles:Int):String {
		final kids = [
			for (i in 0...tiles)
				'{"type":"rect","id":"t$i","sizing":{"aspectRatio":1}}'
		];
		return '{"version":0,"root":{"type":"frame","id":"root","dir":"column","children":['
			+ '{"type":"frame","id":"g","dir":"grid","columns":$cols,"gap":$gap,"children":[${kids.join(",")}]}'
			+ ']}}';
	}

	static function solve(json:String, w:Float, h:Float):Array<ResolvedFrame> {
		return switch Parse.parse(json) {
			case POk(d): Layout.solve(d, {w: w, h: h}, M);
			case PErr(path, reason): throw 'fixture must parse: $path — $reason';
		}
	}

	static function byId(fs:Array<ResolvedFrame>, id:String):ResolvedFrame {
		final f = Lambda.find(fs, f -> f.id == id);
		Assert.notNull(f, 'no frame "$id"');
		return f;
	}

	function testCellsFlowRowMajorIntoEqualColumns() {
		// inner 200, 3 columns, gap 10 → cell 60; second line starts at y = 70.
		final fs = solve(doc(3, 10, 5), 200, 400);

		for (i in 0...5) {
			final t = byId(fs, 't$i');
			Assert.floatEquals(60.0, t.w, 'tile $i width');
			Assert.floatEquals(60.0, t.h, 'tile $i height from aspectRatio');
			Assert.floatEquals(70.0 * (i % 3), t.x, 'tile $i x');
			Assert.floatEquals(70.0 * Std.int(i / 3), t.y, 'tile $i y');
		}
	}

	function testTheGridIsAsTallAsItsLines() {
		final g = byId(solve(doc(3, 10, 5), 200, 400), "g");
		Assert.floatEquals(200.0, g.w);
		Assert.floatEquals(130.0, g.h, "two lines of 60 plus one gap");
	}

	function testAspectRatioTracksTheViewport() {
		final g = byId(solve(doc(3, 10, 5), 320, 400), "g");
		Assert.floatEquals(210.0, g.h, "cells are 100 wide at 320, so two lines are 210");
		Assert.floatEquals(100.0, byId(solve(doc(3, 10, 5), 320, 400), "t4").h);
	}

	function testOneColumnIsAStackOfFullWidthCells() {
		final fs = solve(doc(1, 8, 3), 120, 400);
		for (i in 0...3) {
			Assert.floatEquals(120.0, byId(fs, 't$i').w);
			Assert.floatEquals(128.0 * i, byId(fs, 't$i').y);
		}
	}

	function testGridIsDeterministic() {
		final a = solve(doc(3, 10, 7), 250, 400);
		final b = solve(doc(3, 10, 7), 250, 400);
		Assert.same(a, b);
	}

	function testGridRejectsAMissingOrNonsenseColumnCount() {
		switch Parse.parse(haxe.Resource.getString("invalid/grid-missing-columns")) {
			case POk(_): Assert.fail("a grid without columns must be rejected");
			case PErr(path, _): Assert.equals("$.root", path);
		}
		switch Parse.parse(haxe.Resource.getString("invalid/grid-bad-columns")) {
			case POk(_): Assert.fail("columns: 0 must be rejected");
			case PErr(path, _): Assert.equals("$.root.columns", path);
		}
	}
}
