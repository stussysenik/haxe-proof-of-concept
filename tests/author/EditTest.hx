package author;

import kernel.author.Edits;
import kernel.ir.Parse;
import kernel.ir.Types;
import kernel.ir.Write;
import kernel.layout.Layout;
import kernel.layout.Measurer;
import utest.Assert;
import utest.Test;

/**
	The author-time edit vocabulary. It is closed for the same reason the state
	op vocabulary is closed: a canvas that could write arbitrary changes into a
	document would be a code generator, and the document would stop being the
	thing both the canvas and the hand edit agree on.

	Note what is *not* in it: nothing sets a position. The solver has no absolute
	positioning, so a drag can only ever mean a structural change — reorder,
	reparent, resize, respace. That refusal is the whole design.
**/
class EditTest extends Test {
	static final VIEWPORT:kernel.layout.Types.Viewport = {w: 900.0, h: 1400.0};

	static function doc(name:String):Doc {
		return switch Parse.parse(haxe.Resource.getString(name)) {
			case POk(d): d;
			case PErr(path, reason): throw 'fixture $name failed to parse at $path: $reason';
		}
	}

	static function ok(d:Doc, e:Edit):Doc {
		return switch Edits.apply(d, e) {
			case EOk(next): next;
			case EErr(reason): throw 'edit $e should have applied, refused with: $reason';
		}
	}

	static function refusal(d:Doc, e:Edit):String {
		return switch Edits.apply(d, e) {
			case EOk(_): null;
			case EErr(reason): reason;
		}
	}

	/** Child ids of a frame, which is what a reorder is actually about. **/
	static function kidsOf(d:Doc, id:String):Array<String> {
		final n = Edits.find(d.root, id);
		return switch n {
			case Frame(_, _, _, _, _, _, kids): [for (k in kids) Edits.idOf(k)];
			case _: null;
		};
	}

	static function frame(d:Doc, id:String):kernel.layout.Types.ResolvedFrame {
		for (f in Layout.solve(d, VIEWPORT, new FixedMeasurer()))
			if (f.id == id)
				return f;
		return null;
	}

	// -- move ----------------------------------------------------------------

	function testMoveReordersWithinAParent() {
		final before = kidsOf(doc("ledger"), "header");
		Assert.same(["header.title", "header.spacer", "header.total"], before);

		// Drop the title into the slot the total currently holds.
		final after = kidsOf(ok(doc("ledger"), Move("header.title", "header", 2)), "header");
		Assert.same(["header.spacer", "header.title", "header.total"], after);
	}

	function testAReorderActuallyMovesGeometry() {
		final before = frame(doc("ledger"), "header.title");
		final after = frame(ok(doc("ledger"), Move("header.title", "header", 2)), "header.title");
		Assert.isTrue(after.x > before.x, 'the title moved right: ${before.x} -> ${after.x}');
	}

	function testMoveReparentsIntoAnotherContainer() {
		final edited = ok(doc("ledger"), Move("header.total", "form", 0));
		Assert.same(["header.title", "header.spacer"], kidsOf(edited, "header"));
		Assert.same(["header.total", "form.title", "form.amount", "form.add"], kidsOf(edited, "form"));
	}

	/**
		`index` is a slot in the children as they stand, so dropping a node back
		into its own slot is a no-op — a drag that ends where it started must not
		churn the document.
	**/
	function testDroppingANodeIntoItsOwnSlotChangesNothing() {
		final original = Write.write(doc("ledger"));
		Assert.equals(original, Write.write(ok(doc("ledger"), Move("header.spacer", "header", 1))));
		Assert.equals(original, Write.write(ok(doc("ledger"), Move("header.spacer", "header", 2))));
	}

	function testMoveRefusesToNestAContainerInsideItself() {
		Assert.notNull(refusal(doc("ledger"), Move("header", "header", 0)));
		Assert.notNull(refusal(doc("ledger"), Move("header", "header.spacer", 0)));
	}

	function testMoveRefusesTheRoot() {
		Assert.notNull(refusal(doc("ledger"), Move("root", "header", 0)));
	}

	function testMoveRefusesANonContainerAsParent() {
		Assert.notNull(refusal(doc("ledger"), Move("header.title", "header.total", 0)));
	}

	function testMoveRefusesAnUnknownNode() {
		Assert.notNull(refusal(doc("ledger"), Move("nope", "header", 0)));
		Assert.notNull(refusal(doc("ledger"), Move("header.title", "nope", 0)));
	}

	function testMoveRefusesASlotThatDoesNotExist() {
		Assert.notNull(refusal(doc("ledger"), Move("header.title", "form", -1)));
		Assert.notNull(refusal(doc("ledger"), Move("header.title", "form", 4)));
		Assert.isNull(refusal(doc("ledger"), Move("header.title", "form", 3)), "the slot past the last child is the end");
	}

	/**
		An `each` renders one template many times, so an edit inside it lands on
		the template and every row changes. There is no per-row structure to edit
		— that is a state op, and M4 already owns it.
	**/
	function testAnEditReachesIntoAnEachTemplate() {
		final edited = ok(doc("todo"), Move("item.mark", "item", 2));
		Assert.same(["item.title", "item.mark", "item.spacer", "item.done", "item.drop"], kidsOf(edited, "item"));

		final marks = [for (f in Layout.solve(edited, VIEWPORT, new FixedMeasurer())) if (StringTools.endsWith(f.id, "/item.mark")) f];
		Assert.isTrue(marks.length > 1, "every row instantiates the edited template");
	}

	function testAnEachTemplateItselfCannotBeMovedAway() {
		Assert.notNull(refusal(doc("todo"), Move("item", "head", 0)));
	}

	// -- resize --------------------------------------------------------------

	function testResizeWritesADeclaredConstraintTheSolverHonours() {
		final edited = ok(doc("ledger"), Resize("form.add", 140, null));
		Assert.equals(140.0, frame(edited, "form.add").w);
	}

	function testResizeClearsAnAxisWhenGivenNull() {
		final sized = ok(doc("ledger"), Resize("form.add", 140, 50));
		final cleared = ok(sized, Resize("form.add", null, 50));
		Assert.isTrue(frame(cleared, "form.add").w != 140.0, "the width constraint is gone, not zeroed");
		Assert.equals(50.0, frame(cleared, "form.add").h);
	}

	/**
		A resize is a *base* size, not a final one: `form.title` also declares
		`flexGrow`, and the solver still gets to distribute free space over it.
		An author edit adds a constraint to the system; it does not overrule it.
	**/
	function testResizeDoesNotOverruleTheRestOfTheSystem() {
		final edited = ok(doc("ledger"), Resize("form.title", 10, 36));
		Assert.isTrue(frame(edited, "form.title").w > 10, "flexGrow still expands the resized input");
	}

	function testResizeRefusesNegativeSizes() {
		Assert.notNull(refusal(doc("ledger"), Resize("form.add", -1, null)));
	}

	/** Text has no sizing in the IR: its box is its content. Resize the frame. **/
	function testResizeRefusesATextNode() {
		Assert.notNull(refusal(doc("ledger"), Resize("header.title", 100, null)));
	}

	// -- spacing -------------------------------------------------------------

	/**
		The gap grows, so the child after the title starts later — and the
		right-aligned total does not move at all, because `header.spacer` grows
		to absorb the difference. Respacing feeds the constraint system rather
		than overriding it, which is exactly what a canvas needs to be true.
	**/
	function testSetGapRespacesAContainerWithoutBreakingItsAlignment() {
		final before = doc("ledger");
		final after = ok(before, SetGap("header", 40));
		Assert.isTrue(frame(after, "header.spacer").x > frame(before, "header.spacer").x, "the spacer starts later");
		Assert.equals(frame(before, "header.total").x, frame(after, "header.total").x, "the total stays right-aligned");
	}

	function testSetPaddingMovesTheFirstChild() {
		final edited = ok(doc("ledger"), SetPadding("header", {top: 30, right: 0, bottom: 0, left: 50}));
		Assert.equals(50.0 + frame(doc("ledger"), "header").x, frame(edited, "header.title").x);
	}

	function testSpacingRefusesNegativesAndNonContainers() {
		Assert.notNull(refusal(doc("ledger"), SetGap("header", -2)));
		Assert.notNull(refusal(doc("ledger"), SetGap("header.title", 10)));
		Assert.notNull(refusal(doc("ledger"), SetPadding("header", {top: -1, right: 0, bottom: 0, left: 0})));
	}

	// -- insert and delete ---------------------------------------------------

	function testInsertPlacesANewNodeThatSolves() {
		final tag = Rect("header.badge", cast {width: 24.0, height: 24.0}, cast {fill: 0xFF0055});
		final edited = ok(doc("ledger"), Insert(tag, "header", 0));
		Assert.same(["header.badge", "header.title", "header.spacer", "header.total"], kidsOf(edited, "header"));
		Assert.equals(24.0, frame(edited, "header.badge").w);
	}

	/** Ids are the document's identity — the parser rejects duplicates, so must this. **/
	function testInsertRefusesADuplicateId() {
		Assert.notNull(refusal(doc("ledger"), Insert(Rect("header.title", cast {}, cast {}), "header", 0)));
	}

	function testInsertRefusesASubtreeThatCollidesWithItself() {
		final twins = Frame("wrap", Row, 0, {top: 0, right: 0, bottom: 0, left: 0}, cast {}, cast {},
			[Rect("twin", cast {}, cast {}), Rect("twin", cast {}, cast {})]);
		Assert.notNull(refusal(doc("ledger"), Insert(twins, "header", 0)));
	}

	function testDeleteRemovesTheWholeSubtree() {
		final edited = ok(doc("ledger"), Delete("header"));
		Assert.same(["form", "rows"], kidsOf(edited, "root"));
		Assert.isNull(frame(edited, "header.title"), "the subtree is gone from the solved output too");
	}

	function testDeleteRefusesTheRoot() {
		Assert.notNull(refusal(doc("ledger"), Delete("root")));
	}

	// -- the properties that make it a protocol edit -------------------------

	/** Immutability: an edit returns a new document and never touches the old. **/
	function testTheOriginalDocumentIsNeverTouched() {
		final original = doc("ledger");
		final snapshot = Write.write(original);
		ok(original, Move("header.title", "form", 0));
		ok(original, Delete("header"));
		ok(original, SetGap("header", 99));
		Assert.equals(snapshot, Write.write(original));
	}

	/**
		The milestone's actual claim: an edited document is still a document.
		Every edit has to survive being written out and read back, or the canvas
		is producing something only the canvas can open.
	**/
	function testEveryEditProducesADocumentThatSurvivesTheRoundTrip() {
		final edits:Array<Edit> = [
			Move("header.title", "form", 1),
			Move("item.mark", "item", 3),
			Resize("header.spacer", 80, 20),
			SetGap("header", 33),
			SetPadding("header", {top: 4, right: 8, bottom: 4, left: 8}),
			Insert(Rect("header.badge", cast {width: 10.0}, cast {}), "header", 0),
			Delete("header.spacer")
		];
		for (e in edits) {
			final source = switch e {
				case Move("item.mark", _, _): "todo";
				case _: "ledger";
			};
			final edited = ok(doc(source), e);
			final written = Write.write(edited);
			switch Parse.parse(written) {
				case POk(back): Assert.equals(written, Write.write(back), '$e round-trips');
				case PErr(path, reason): Assert.fail('$e wrote an invalid document: $path: $reason');
			}
		}
	}
}
