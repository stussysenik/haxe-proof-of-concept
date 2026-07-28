package layout;

import kernel.ir.Types;
import kernel.layout.Layout;
import kernel.layout.Measurer;
import kernel.layout.Types;
import utest.Assert;
import utest.Test;

/**
	Exact geometry, one rule per test, on hand-built trees. The measurer is
	fixed (`0.6*size` advance, `1.2*size` line height) so every number here is
	derivable by hand — a golden that changes is a contract change.
**/
class LayoutTest extends Test {
	static final M = new FixedMeasurer();
	static final NO_PAD:EdgeInsets = {top: 0, right: 0, bottom: 0, left: 0};

	static function frame(id:String, dir:Dir, gap:Float, pad:EdgeInsets, sizing:Sizing, kids:Array<Node>):Node {
		return Frame(id, dir, gap, pad, sizing, cast {}, kids);
	}

	static function rect(id:String, sizing:Sizing):Node {
		return Rect(id, sizing, cast {});
	}

	static function solve(root:Node, w:Float, h:Float):Array<ResolvedFrame> {
		return Layout.solve({version: 0, root: root, state: {}, derived: []}, {w: w, h: h}, M);
	}

	static function byId(fs:Array<ResolvedFrame>, id:String):ResolvedFrame {
		for (f in fs)
			if (f.id == id)
				return f;
		throw 'no frame with id "$id"';
	}

	static function box(f:ResolvedFrame):String {
		return '${f.x},${f.y},${f.w},${f.h}';
	}

	// ── text ──────────────────────────────────────────────────────────────

	/**
		A binding that resolves to nothing must not reserve a line. This is a
		fidelity rule as much as a layout one: CSS generates no line box for empty
		inline content, so a solver that reserved one put every later sibling a
		line height out of true — which is exactly what the browser caught in the
		todo list's blank checkmark and instagram's unlit heart.
	**/
	function testEmptyTextHasNoBox() {
		final fs = solve(frame("r", Column, 0, NO_PAD, cast {}, [Text("t", Lit(""), 15, 400, 0)]), 800, 600);
		Assert.equals("0,0,0,0", box(byId(fs, "t")));
	}

	function testEmptyTextDoesNotDisplaceItsSiblings() {
		final fs = solve(frame("r", Column, 0, NO_PAD, cast {}, [
			Text("blank", Lit(""), 15, 400, 0),
			rect("after", cast {height: 10.0})
		]), 800, 600);
		Assert.equals(0.0, byId(fs, "after").y, "the row below a blank label starts at the top");
	}

	// ── flow ──────────────────────────────────────────────────────────────

	function testRootFillsTheViewport() {
		final fs = solve(frame("r", Column, 0, NO_PAD, cast {}, []), 800, 600);
		Assert.equals("0,0,800,600", box(byId(fs, "r")));
	}

	function testRowFlowsChildrenWithGap() {
		final fs = solve(frame("r", Row, 10, NO_PAD, cast {}, [
			rect("a", cast {width: 100, height: 20}),
			rect("b", cast {width: 50, height: 30})
		]), 800, 600);

		Assert.equals("0,0,100,20", box(byId(fs, "a")));
		Assert.equals("110,0,50,30", box(byId(fs, "b")));
	}

	function testColumnFlowsChildrenWithGap() {
		final fs = solve(frame("r", Column, 8, NO_PAD, cast {}, [
			rect("a", cast {width: 100, height: 20}),
			rect("b", cast {width: 50, height: 30})
		]), 800, 600);

		Assert.equals("0,0,100,20", box(byId(fs, "a")));
		Assert.equals("0,28,50,30", box(byId(fs, "b")));
	}

	function testPaddingInsetsChildren() {
		final fs = solve(frame("r", Row, 0, {top: 4, right: 8, bottom: 12, left: 16}, cast {}, [
			rect("a", cast {flexGrow: 1, height: 10})
		]), 200, 100);

		// inner = (16, 4, 200-16-8, 100-4-12) = (16, 4, 176, 84)
		Assert.equals("16,4,176,10", box(byId(fs, "a")));
	}

	function testFlexGrowSplitsFreeSpaceProportionally() {
		final fs = solve(frame("r", Row, 0, NO_PAD, cast {}, [
			rect("a", cast {width: 100, height: 10, flexGrow: 1}),
			rect("b", cast {width: 100, height: 10, flexGrow: 3})
		]), 400, 100);

		// free = 400 - 200 = 200; a gets 50, b gets 150.
		Assert.equals("0,0,150,10", box(byId(fs, "a")));
		Assert.equals("150,0,250,10", box(byId(fs, "b")));
	}

	function testWithoutGrowChildrenKeepTheirBaseAndOverflowIsVisible() {
		final fs = solve(frame("r", Row, 0, NO_PAD, cast {}, [
			rect("a", cast {width: 300, height: 10}),
			rect("b", cast {width: 300, height: 10})
		]), 400, 100);

		Assert.equals("0,0,300,10", box(byId(fs, "a")));
		Assert.equals("300,0,300,10", box(byId(fs, "b")));
	}

	// ── sizing ────────────────────────────────────────────────────────────

	function testMinMaxClampBaseSizes() {
		final fs = solve(frame("r", Row, 0, NO_PAD, cast {}, [
			rect("a", cast {width: 10, minWidth: 40, height: 10}),
			rect("b", cast {width: 900, maxWidth: 60, height: 10})
		]), 800, 100);

		Assert.equals(40.0, byId(fs, "a").w);
		Assert.equals(60.0, byId(fs, "b").w);
	}

	function testAspectRatioFillsTheMissingDimension() {
		final fs = solve(frame("r", Row, 0, NO_PAD, cast {}, [
			rect("wide", cast {height: 50, aspectRatio: 2}),
			rect("tall", cast {width: 30, aspectRatio: 0.5})
		]), 800, 600);

		Assert.equals("0,0,100,50", box(byId(fs, "wide")));
		Assert.equals("100,0,30,60", box(byId(fs, "tall")));
	}

	function testFrameSizesItselfFromItsChildren() {
		final inner = frame("inner", Row, 4, {top: 2, right: 3, bottom: 2, left: 3}, cast {}, [
			rect("a", cast {width: 20, height: 10}),
			rect("b", cast {width: 30, height: 14})
		]);
		// A frame's *main* axis is always its content size; its cross axis
		// stretches. So measure width in a row and height in a column.
		// w = 3 + 20 + 4 + 30 + 3 = 60; h = 2 + max(10,14) + 2 = 18
		Assert.equals(60.0, byId(solve(frame("outer", Row, 0, NO_PAD, cast {}, [inner]), 800, 600), "inner").w);
		Assert.equals(18.0, byId(solve(frame("outer", Column, 0, NO_PAD, cast {}, [inner]), 800, 600), "inner").h);
	}

	function testContainersStretchOnTheCrossAxisButLeavesDoNot() {
		final fs = solve(frame("r", Column, 0, NO_PAD, cast {}, [
			frame("box", Row, 0, NO_PAD, cast {}, [rect("a", cast {width: 10, height: 10})]),
			Text("t", Lit("abcd"), 20, 400, 0x111111)
		]), 800, 600);

		Assert.equals(800.0, byId(fs, "box").w, "a nested container fills its parent's width");
		Assert.equals(48.0, byId(fs, "t").w, "a text leaf stays the width of its glyphs");
	}

	function testStretchIsWhatLetsNestedGrowSeeFreeSpace() {
		final fs = solve(frame("r", Column, 0, NO_PAD, cast {}, [
			frame("bar", Row, 0, NO_PAD, cast {}, [
				rect("left", cast {width: 20, height: 10}),
				rect("spacer", cast {flexGrow: 1, height: 10}),
				rect("right", cast {width: 30, height: 10})
			])
		]), 500, 200);

		Assert.equals("0,0,500,10", box(byId(fs, "bar")));
		Assert.equals(20.0, byId(fs, "spacer").x);
		Assert.equals(450.0, byId(fs, "spacer").w);
		Assert.equals(470.0, byId(fs, "right").x);
	}

	// ── leaves ────────────────────────────────────────────────────────────

	function testTextIsMeasured() {
		final fs = solve(frame("r", Column, 0, NO_PAD, cast {}, [Text("t", Lit("abcd"), 20, 400, 0x111111)]), 800, 600);

		// w = 4 * 20 * 0.6 = 48; h = 20 * 1.2 = 24
		Assert.equals("0,0,48,24", box(byId(fs, "t")));
	}

	function testButtonSizesFromItsLabel() {
		final fs = solve(frame("r", Column, 0, NO_PAD, cast {}, [Button("b", "Add", {intent: "set", params: ["target" => "a", "value" => "b"]}, cast {})]), 800, 600);

		// label 3 chars at size 14 -> 25.2, + 2*12 padding = 49.2; height 32
		Assert.equals(49.2, byId(fs, "b").w);
		Assert.equals(32.0, byId(fs, "b").h);
	}

	function testStackGivesEveryChildTheWholeInnerBox() {
		final fs = solve(frame("r", Stack, 0, {top: 5, right: 5, bottom: 5, left: 5}, cast {}, [
			rect("under", cast {}),
			rect("over", cast {})
		]), 100, 80);

		Assert.equals("5,5,90,70", box(byId(fs, "under")));
		Assert.equals("5,5,90,70", box(byId(fs, "over")));
		Assert.isTrue(byId(fs, "over").z > byId(fs, "under").z);
	}

	// ── paint & order ─────────────────────────────────────────────────────

	function testPaintCarriesWhatTheRendererNeeds() {
		final fs = solve(frame("r", Column, 0, NO_PAD, cast {}, [
			Text("t", Lit("hi"), 16, 700, 0xFF0000),
			Button("b", "Go", {intent: "set", params: ["target" => "a", "value" => "b"]}, cast {}),
			Input("i", "draft.q", "Search", cast {})
		]), 800, 600);

		Assert.same(PText("hi", 16, 700, 0xFF0000), byId(fs, "t").paint);
		Assert.same(PButton("Go", {intent: "set", params: ["target" => "a", "value" => "b"]}), byId(fs, "b").paint);
		Assert.same(PInput("", "Search", "draft.q"), byId(fs, "i").paint);
	}

	function testParentsPaintBeforeChildren() {
		final fs = solve(frame("r", Column, 0, NO_PAD, cast {}, [rect("a", cast {width: 1, height: 1})]), 100, 100);
		Assert.isTrue(byId(fs, "r").z < byId(fs, "a").z);
		Assert.equals(0, fs[0].z);
		Assert.equals(fs.length - 1, fs[fs.length - 1].z);
	}

	function testZeroSizedViewportStillSolves() {
		final fs = solve(frame("r", Row, 10, {top: 50, right: 50, bottom: 50, left: 50}, cast {}, [
			rect("a", cast {flexGrow: 1, height: 10})
		]), 0, 0);
		Assert.equals(0.0, byId(fs, "r").w);
		Assert.isTrue(byId(fs, "a").w >= 0);
	}
}
