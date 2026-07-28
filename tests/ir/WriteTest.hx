package ir;

import kernel.emit.target.Html;
import kernel.ir.Parse;
import kernel.ir.Types;
import kernel.ir.Write;
import kernel.layout.Layout;
import kernel.layout.Measurer;
import utest.Assert;
import utest.Test;

/**
	The writer is the half of the protocol that makes a document a document
	rather than a session: an edited tree has to be able to go back to disk.

	It is checked by *behaviour equivalence*, not by string equality with the
	hand-authored fixture — the source may say `"padding": 24` where the writer
	says the object form, and demanding byte-identity would be inventing a
	formatting contract the protocol never claimed. What must survive is what
	the document does: identical geometry and identical emitted source.
**/
class WriteTest extends Test {
	static final APPS = ["ledger", "ledger-editorial", "todo", "instagram", "invoices"];

	static function doc(name:String):Doc {
		return switch Parse.parse(haxe.Resource.getString(name)) {
			case POk(d): d;
			case PErr(path, reason): throw 'fixture $name failed to parse at $path: $reason';
		}
	}

	static function reparse(d:Doc, name:String):Doc {
		return switch Parse.parse(Write.write(d)) {
			case POk(back): back;
			case PErr(path, reason): throw 'written $name failed to re-parse at $path: $reason';
		}
	}

	// -- the round trip ------------------------------------------------------

	/**
		Every fixture, written out and read back, solves to exactly the same
		geometry. This is the assertion that catches a dropped field: anything
		the writer forgets that layout reads moves a number here.
	**/
	function testEveryFixtureSolvesIdenticallyAfterARoundTrip() {
		final m = new FixedMeasurer();
		final viewport:kernel.layout.Types.Viewport = {w: 900.0, h: 1400.0};
		for (name in APPS) {
			final before = Layout.solve(doc(name), viewport, m);
			final after = Layout.solve(reparse(doc(name), name), viewport, m);
			Assert.equals(before.length, after.length, '$name: frame count survives the round trip');
			for (i in 0...before.length) {
				Assert.equals(before[i].id, after[i].id, '$name: frame $i keeps its id');
				Assert.same(before[i], after[i], '$name: frame ${before[i].id} is unchanged');
			}
		}
	}

	/**
		And every fixture emits byte-identical source afterwards — which covers
		the fields layout never reads (fills, radii, actions, binds, placeholders).
	**/
	function testEveryFixtureEmitsIdenticallyAfterARoundTrip() {
		for (name in APPS)
			Assert.equals(Html.emit(doc(name)), Html.emit(reparse(doc(name), name)), '$name emits identically');
	}

	/** Canonical form: writing an already-written document changes nothing. **/
	function testWritingIsIdempotent() {
		for (name in APPS) {
			final once = Write.write(doc(name));
			Assert.equals(once, Write.write(reparse(doc(name), name)), '$name has a stable canonical form');
		}
	}

	// -- shape --------------------------------------------------------------

	/** The written text is a document, not a dump: it re-enters through `Parse`. **/
	function testWrittenDocumentIsValidAgainstTheStrictParser() {
		for (name in APPS)
			switch Parse.parse(Write.write(doc(name))) {
				case POk(_): Assert.pass();
				case PErr(path, reason): Assert.fail('$name wrote an invalid document: $path: $reason');
			}
	}

	function testColorsAreWrittenBackAsHex() {
		Assert.isTrue(Write.write(doc("ledger")).indexOf('"fill": "#0E0E11"') >= 0, "a fill round-trips as #RRGGBB");
	}

	/** Defaults stay implicit — a canonical document is not a settings dump. **/
	function testUnsetOptionalFieldsAreOmitted() {
		final written = Write.write(doc("todo"));
		Assert.isTrue(written.indexOf('"gap": 0') < 0, "a zero gap is not written");
		Assert.isTrue(written.indexOf('"sizing": {}') < 0, "an empty sizing block is not written");
		Assert.isTrue(written.indexOf('"style": {}') < 0, "an empty style block is not written");
	}

	function testDerivationsSurviveInDeclarationOrder() {
		final back = reparse(doc("ledger"), "ledger");
		Assert.equals(doc("ledger").derived.length, back.derived.length);
		for (i in 0...back.derived.length) {
			Assert.equals(doc("ledger").derived[i].key, back.derived[i].key);
			Assert.same(doc("ledger").derived[i].derivation, back.derived[i].derivation);
		}
	}

	/**
		A dropped predicate is invisible to geometry — the boxes are identical
		and the money is wrong — so the partitions are asserted by name here
		rather than left to the round-trip tests above.
	**/
	function testPartitionsSurviveTheRoundTrip() {
		final back = reparse(doc("invoices"), "invoices");
		for (i in 0...back.derived.length) {
			final before = doc("invoices").derived[i].where;
			final after = back.derived[i].where;
			if (before == null) {
				Assert.isNull(after, 'derived[$i] stays unpartitioned');
			} else {
				Assert.equals(before.field, after.field, 'derived[$i] keeps its field');
				Assert.equals(before.value, after.value, 'derived[$i] keeps its value');
			}
		}
	}
}
