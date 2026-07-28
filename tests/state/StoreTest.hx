package state;

import kernel.App;
import kernel.author.Edits;
import kernel.ir.Parse;
import kernel.ir.Types;
import kernel.state.Paths;
import kernel.state.Store;
import utest.Assert;
import utest.Test;

/**
	One history over two kinds of change. At author time both the data and the
	layout move — typing edits the state, dragging edits the document — and the
	claim these tests hold is that the store treats them as the same kind of
	event: the state survives a layout edit, and undo walks back through both
	without caring which it is.
**/
class StoreTest extends Test {
	static function ledger():Doc {
		return switch Parse.parse(haxe.Resource.getString("ledger")) {
			case POk(d): d;
			case PErr(path, reason): throw 'ledger failed to parse at $path: $reason';
		}
	}

	/** Moving `header.title` into the form — the same edit M8's drag produces. **/
	static function moved(doc:Doc):Doc {
		return switch Edits.apply(doc, Move("header.title", "form", 0)) {
			case EOk(next): next;
			case EErr(reason): throw 'the edit was refused: $reason';
		}
	}

	function testWithDocKeepsTheStateTheAppWasIn() {
		final s = Store.of(ledger()).dispatch(TextInput("form.title", "rent"));
		final typed = Paths.get(s.state, "draft.title");
		Assert.equals("rent", typed, "the app is mid-edit");

		final after = s.withDoc(moved(s.doc));
		Assert.equals(typed, Paths.get(after.state, "draft.title"),
			"rearranging the layout did not reload the app");
	}

	function testWithDocRecordsTheDocumentSoUndoWalksBackThroughBoth() {
		final s = Store.of(ledger());
		final edited = s.withDoc(moved(s.doc)).dispatch(TextInput("form.title", "rent"));
		Assert.equals(2, edited.depth, "a layout edit and a data edit are both history");

		final backToLayoutEdit = edited.undo();
		Assert.equals("", Paths.get(backToLayoutEdit.state, "draft.title"), "the typing is undone");
		Assert.isTrue(backToLayoutEdit.doc != s.doc, "the layout edit is not");

		final backToStart = backToLayoutEdit.undo();
		Assert.equals(Edits.idOf(s.doc.root), Edits.idOf(backToStart.doc.root));
		Assert.isTrue(childrenOf(backToStart.doc, "header").indexOf("header.title") >= 0,
			"undoing the layout edit put the title back in the header");
	}

	function testANoOpSwapRecordsNothing() {
		final s = Store.of(ledger());
		Assert.equals(0, s.withDoc(s.doc).depth, "swapping in the same document is not an edit");
	}

	static function childrenOf(doc:Doc, id:String):Array<String> {
		final kids = Edits.childrenOf(doc.root, id);
		return kids == null ? [] : [for (k in kids) Edits.idOf(k)];
	}
}
