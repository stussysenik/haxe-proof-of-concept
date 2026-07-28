package author;

import kernel.App;
import kernel.author.Drag;
import kernel.author.Edits;
import kernel.emit.target.Html;
import kernel.emit.target.Svelte;
import kernel.ir.Parse;
import kernel.ir.Types;
import kernel.ir.Write;
import kernel.layout.Layout;
import kernel.layout.Measurer;
import kernel.layout.Types;
import utest.Assert;
import utest.Test;

/**
	M8, stated once, end to end: **drag a frame → IR edit → re-solve → re-emit**,
	and the document that comes out the far side is the same kind of thing that
	went in.

	That last clause is the whole moat. Everything shipping today can generate an
	app; what nothing does is survive the *second* edit, because the thing it
	generated was code rather than a document. Here the canvas, the hand edit and
	(later) the generator all write the same JSON, so the order they happen in
	does not matter.
**/
class CanvasTest extends Test {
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

	static function box(fs:Array<ResolvedFrame>, id:String):ResolvedFrame {
		for (f in fs)
			if (f.id == id)
				return f;
		return null;
	}

	/** One gesture, all the way through the loop. **/
	static function dragged(d:Doc, grabbed:String, x:Float, y:Float):Doc {
		final edit = Drag.drop(d, frames(d), grabbed, x, y);
		Assert.notNull(edit, 'the drop on "$grabbed" should have meant something');
		return switch Edits.apply(d, edit) {
			case EOk(next): next;
			case EErr(reason): throw 'the drop was refused: $reason';
		}
	}

	// -- the loop ------------------------------------------------------------

	function testDragMovesRealGeometryAndTheDocumentStaysADocument() {
		final before = doc("ledger");
		final header = box(frames(before), "header");
		final add = box(frames(before), "form.add");

		// Drag the title out of the header and into the form, past the button.
		final after = dragged(before, "header.title", add.x + add.w - 1, box(frames(before), "form").y + box(frames(before), "form").h - 2);

		Assert.notNull(box(frames(after), "header.title"), "the node still solves after the move");
		Assert.isTrue(box(frames(after), "header.title").y > header.y, "the title has moved down into the form");
		Assert.equals("form", Edits.parentOf(after.root, "header.title").id);

		// …and what came out is still a document: it writes, re-parses, and the
		// re-parsed copy is byte-identical.
		final written = Write.write(after);
		switch Parse.parse(written) {
			case POk(back): Assert.equals(written, Write.write(back));
			case PErr(path, reason): Assert.fail('the edited document did not re-parse: $path: $reason');
		}
	}

	/** Re-emit: the edited document produces real source on every backend. **/
	function testAnEditedDocumentStillEmits() {
		final before = doc("todo");
		final row = box(frames(before), "items[1]/item");
		final title = box(frames(before), "items[1]/item.title");

		// Drag the checkbox mark past the title — one gesture inside a repeated
		// row, which edits the template every row is drawn from.
		final edited = dragged(before, "items[1]/item.mark", title.x + title.w * 0.75, row.y + row.h - 2);

		final html = Html.emit(edited);
		Assert.isTrue(html.length > 0 && html.indexOf("<!doctype html>") >= 0, "the edited app is still a page");
		Assert.isTrue(Svelte.emit(edited).indexOf("{#each") >= 0, "and still a component with its loop intact");
		Assert.notEquals(Html.emit(doc("todo")), html, "and it is genuinely a different page than before the drag");
	}

	/**
		The app keeps working. An edit rearranges the document, not the state or
		the op wiring, so a button dragged somewhere else still does its job —
		which is the difference between editing an app and editing a picture of one.
	**/
	function testTheAppStillRunsAfterBeingRearranged() {
		final before = doc("ledger");
		final form = box(frames(before), "form");
		final after = dragged(before, "form.add", box(frames(before), "header").x + 1,
			box(frames(before), "header").y + box(frames(before), "header").h - 2);

		Assert.equals("header", Edits.parentOf(after.root, "form.add").id, "the add button now lives in the header");

		var state = App.initial(after);
		state = App.step(after, state, TextInput("form.title", "Coffee"));
		state = App.step(after, state, TextInput("form.amount", "4"));
		state = App.step(after, state, Tap("form.add"));

		final records:Array<Dynamic> = Reflect.field(state, "records");
		Assert.equals(3, records.length, "the moved button still appends");
		Assert.equals("Coffee", Reflect.field(records[2], "title"));
	}

	/**
		Order-independence, which is the property the whole protocol exists for:
		a hand edit and a drag edit compose in either order and land in the same
		place. If this ever fails, the document has stopped being the source of
		truth and one of the two editors is really writing code.
	**/
	function testAHandEditAndADragEditCommute() {
		final base = doc("ledger");

		final byHand = (d:Doc) -> switch Edits.apply(d, SetGap("header", 40)) {
			case EOk(next): next;
			case EErr(reason): throw reason;
		};
		final byDrag = (d:Doc) -> {
			final header = box(frames(d), "header");
			final spacer = box(frames(d), "header.spacer");
			return dragged(d, "header.title", spacer.x + spacer.w * 0.75, header.y + header.h - 2);
		};

		Assert.equals(Write.write(byDrag(byHand(base))), Write.write(byHand(byDrag(base))));
	}

	/** Undo is free: an edit is a value, so the previous document still exists. **/
	function testEveryEditIsAValueSoUndoCostsNothing() {
		final before = doc("ledger");
		final snapshot = Write.write(before);
		final after = dragged(before, "header.title", box(frames(before), "form").x + 4,
			box(frames(before), "form").y + box(frames(before), "form").h - 2);

		Assert.notEquals(snapshot, Write.write(after));
		Assert.equals(snapshot, Write.write(before), "the document before the drag is untouched and still usable");
	}
}
