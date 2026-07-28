package author;

import kernel.author.Drag;
import kernel.author.Edits;
import kernel.ir.Parse;
import kernel.ir.Types;
import kernel.ir.Write;
import kernel.layout.Layout;
import kernel.layout.Measurer;
import kernel.layout.Types;
import utest.Assert;
import utest.Test;

/**
	Pixels back into the document. Every drop point here is derived from the
	solver's own output rather than hand-picked, so these are not coordinate
	goldens — they are statements about what a gesture over real geometry means.
**/
class DragTest extends Test {
	static final VIEWPORT:Viewport = {w: 900.0, h: 1400.0};

	static function doc(name:String):Doc {
		return switch Parse.parse(haxe.Resource.getString(name)) {
			case POk(d): d;
			case PErr(path, reason): throw 'fixture $name failed to parse at $path: $reason';
		}
	}

	static function frames(d:Doc):Array<ResolvedFrame> {
		return Layout.solve(d, VIEWPORT, new FixedMeasurer());
	}

	static function box(d:Doc, id:String):ResolvedFrame {
		for (f in frames(d))
			if (f.id == id)
				return f;
		throw 'no frame "$id" was solved';
	}

	// -- instances are not document nodes ------------------------------------

	function testAGrabbedRowInstanceEditsItsTemplate() {
		Assert.equals("row.title", Drag.nodeIdOf("rows[2]/row.title"));
		Assert.equals("row", Drag.nodeIdOf("rows[0]/row"));
		Assert.equals("header.title", Drag.nodeIdOf("header.title"), "an unrepeated node is its own instance");
	}

	// -- slots along a main axis ---------------------------------------------

	/**
		The level you point at is the level you edit: a point in `header`'s own
		band (its padding, below its children) reorders `header`'s children, and
		past the midpoint of the child ahead means after it.
	**/
	function testDroppingPastTheMidpointOfASiblingLandsAfterIt() {
		final d = doc("ledger");
		final header = box(d, "header");
		final spacer = box(d, "header.spacer");
		final drop = Drag.drop(d, frames(d), "header.title", spacer.x + spacer.w * 0.75, header.y + header.h - 2);
		Assert.same(Move("header.title", "header", 2), drop);
	}

	function testDroppingBeforeTheFirstSiblingPrepends() {
		final d = doc("ledger");
		final header = box(d, "header");
		final drop = Drag.drop(d, frames(d), "header.total", box(d, "header.title").x + 1, header.y + header.h - 2);
		Assert.same(Move("header.total", "header", 0), drop);
	}

	function testDroppingPastTheLastSiblingAppends() {
		final d = doc("ledger");
		final form = box(d, "form");
		final add = box(d, "form.add");
		final drop = Drag.drop(d, frames(d), "header.title", add.x + add.w - 1, form.y + form.h - 2);
		Assert.same(Move("header.title", "form", 3), drop);
	}

	/**
		Pointing *inside* a nested container edits that container instead — the
		same rule, one level down. This is the case a canvas has to render
		honestly (highlight the container that would receive the drop), because
		the point alone is what decides it.
	**/
	function testPointingInsideANestedContainerEditsThatContainer() {
		final d = doc("ledger");
		final spacer = box(d, "header.spacer");
		final drop = Drag.drop(d, frames(d), "header.title", spacer.x + spacer.w / 2, spacer.y + spacer.h / 2);
		Assert.same(Move("header.title", "header.spacer", 0), drop);
	}

	/** `root` is a column, so the axis it reads is y — here, its gap band. **/
	function testAColumnReadsTheOtherAxis() {
		final d = doc("ledger");
		final form = box(d, "form");
		final drop = Drag.drop(d, frames(d), "header", box(d, "root").x + 4, form.y + form.h + 4);
		Assert.same(Move("header", "root", 2), drop);
	}

	// -- the gesture that must not churn -------------------------------------

	function testADragThatEndsWhereItStartedChangesNothing() {
		final d = doc("ledger");
		final title = box(d, "header.title");
		final drop = Drag.drop(d, frames(d), "header.title", title.x + title.w / 2, title.y + title.h / 2);
		switch Edits.apply(d, drop) {
			case EOk(next): Assert.equals(Write.write(d), Write.write(next));
			case EErr(reason): Assert.fail('the drop should have applied: $reason');
		}
	}

	// -- reparenting and its limits ------------------------------------------

	function testDroppingIntoAnotherContainerReparents() {
		final d = doc("ledger");
		final form = box(d, "form");
		final amount = box(d, "form.amount");
		final drop = Drag.drop(d, frames(d), "header.title", amount.x + amount.w * 0.75, form.y + form.h - 2);
		Assert.same(Move("header.title", "form", 2), drop);
	}

	/**
		A container cannot be dropped inside itself, so the point resolves to the
		nearest container that is not part of the dragged subtree — its own
		parent. The gesture stays legal instead of being thrown away.
	**/
	function testADropInsideTheDraggedSubtreeFallsOutToAnAncestor() {
		final d = doc("ledger");
		final spacer = box(d, "header.spacer");
		final drop = Drag.drop(d, frames(d), "header", spacer.x + spacer.w / 2, spacer.y + spacer.h / 2);
		switch drop {
			case Move(id, parentId, _):
				Assert.equals("header", id);
				Assert.equals("root", parentId);
			case other:
				Assert.fail('expected a Move, got $other');
		}
	}

	function testAnUnknownGrabIsNotADrag() {
		final d = doc("ledger");
		Assert.isNull(Drag.drop(d, frames(d), "nope", 10, 10));
	}

	function testTheRootIsNotDraggable() {
		final d = doc("ledger");
		Assert.isNull(Drag.drop(d, frames(d), "root", 10, 10));
	}

	function testADropOutsideEveryContainerIsNotADrag() {
		final d = doc("ledger");
		Assert.isNull(Drag.drop(d, frames(d), "header.title", -50, -50));
	}

	// -- the grid ------------------------------------------------------------

	/**
		An `each` is one child of the document however many tiles it draws, so a
		drop anywhere past the tiles' span is slot 1 of `grid` and not slot 7.
	**/
	function testAnEachCollapsesToOneSlot() {
		final d = doc("instagram");
		final kids = Edits.childrenOf(d.root, "grid");
		Assert.equals(1, kids.length, "the grid holds one each, not many tiles");

		// The last grid line is short, so the space beside it belongs to the grid
		// itself — past the tiles in reading order, which is slot 1 of one child.
		final grid = box(d, "grid");
		final last = box(d, "tiles[3]/tile");
		final after = Drag.drop(d, frames(d), "head.title", grid.x + grid.w - 4, last.y + 4);
		Assert.same(Move("head.title", "grid", 1), after);

		// The column gap between the first two tiles is the grid's own space too,
		// and it sits before the tiles' midpoint.
		final first = box(d, "tiles[0]/tile");
		final before = Drag.drop(d, frames(d), "head.title", first.x + first.w + 2, first.y + 4);
		Assert.same(Move("head.title", "grid", 0), before);
	}

	/** Inside a tile the reading-order rule applies to the tile's own column. **/
	function testAGridCellIsStillAnOrdinaryContainer() {
		final d = doc("instagram");
		final tile = box(d, "tiles[1]/tile");
		final drop = Drag.drop(d, frames(d), "tile.heart", tile.x + 8, tile.y + tile.h - 2);
		switch drop {
			case Move(id, parentId, index):
				Assert.equals("tile.heart", id);
				Assert.equals("tile", parentId, "the drop lands on the template, not on tile 1");
				Assert.equals(4, index, "after tile.foot, the last of four children");
			case other:
				Assert.fail('expected a Move, got $other');
		}
	}
}
