import kernel.App;
import kernel.input.HitTest;
import kernel.ir.Parse;
import kernel.ir.Types;
import kernel.layout.Measurer;
import kernel.layout.Types;
import kernel.state.Paths;
import kernel.state.Store;
import utest.Assert;
import utest.Test;

/**
	The document every earlier fixture could not be: one collection whose records
	move through three states, with money that reacts. `ledger`, `todo`, `trello`
	and `instagram` are all `{list, draft}` — a record has one state and there is
	one total under it — because a derivation could only read a whole collection.
	A predicate is the whole difference, and it costs the op list nothing: the
	transition itself is `setAt`, which has existed since M4.

	Zero kernel changes beyond that one field. If this file ever needs a special
	case in `src/kernel/`, the protocol claim is false.
**/
class InvoicesAppTest extends Test {
	static final M = new FixedMeasurer();
	static final VP:Viewport = {w: 1000, h: 700};

	static function invoices():Doc {
		return switch Parse.parse(haxe.Resource.getString("invoices")) {
			case POk(d): d;
			case PErr(path, reason): throw 'invoices must parse: $path — $reason';
		}
	}

	static function tapOn(store:Store, id:String):Store {
		final frames = App.frames(store.doc, store.state, VP, M);
		final target = Lambda.find(frames, f -> f.id == id);
		Assert.notNull(target, 'no frame "$id" on screen');
		final hit = HitTest.interactive(frames, target.x + target.w / 2, target.y + target.h / 2);
		Assert.equals(id, hit.id);
		return store.dispatch(Tap(hit.id));
	}

	static function totals(s:Dynamic):Array<String> {
		return [Paths.get(s, "open"), Paths.get(s, "overdue"), Paths.get(s, "paid")];
	}

	/**
		The demo that needs no caption: one tap, and two of the three totals move
		in opposite directions by exactly the amount that changed partition.
	**/
	function testATapMovesMoneyBetweenTwoTotals() {
		var s = Store.of(invoices());
		Assert.same(["1615.00", "480.50", "2100.00"], totals(s.state));
		Assert.equals("4", Paths.get(s.state, "count"), "the unpartitioned count still reads the whole list");

		// Northwind (1240.00, open) is paid.
		s = tapOn(s, "rows[0]/row.paid");
		Assert.same(["375.00", "480.50", "3340.00"], totals(s.state));

		// Alder & Finch (480.50, overdue) is settled too.
		s = tapOn(s, "rows[1]/row.paid");
		Assert.same(["375.00", "0.00", "3820.50"], totals(s.state));

		// The status transition is a field write and nothing else.
		final row = Paths.get(s.state, "invoices")[1];
		Assert.equals("Alder & Finch", Reflect.field(row, "client"));
		Assert.equals("480.50", Reflect.field(row, "amount"));

		// Undo is still free: the derivations are recomputed, never stored.
		Assert.same(["1615.00", "480.50", "2100.00"], totals(s.undo().undo().state));
	}

	/**
		A record that belongs to no partition counts toward no total — which is
		what makes the sum of the partitions meaningful rather than a coincidence.
		A raised invoice starts `open`; the draft it was copied from is cleared,
		so the next one has to be filed before it counts.
	**/
	function testAnUnfiledRecordCountsTowardNothingUntilItIsFiled() {
		var s = Store.of(invoices());
		s = s.dispatch(TextInput("form.client", "Halloway"));
		s = s.dispatch(TextInput("form.amount", "100.00"));
		s = tapOn(s, "form.add");

		Assert.equals("5", Paths.get(s.state, "count"));
		Assert.same(["1715.00", "480.50", "2100.00"], totals(s.state), "a raised invoice is open");

		s = s.dispatch(TextInput("form.client", "Vestry"));
		s = s.dispatch(TextInput("form.amount", "50.00"));
		s = tapOn(s, "form.add");
		Assert.equals("6", Paths.get(s.state, "count"));
		Assert.same(["1715.00", "480.50", "2100.00"], totals(s.state), "an unfiled invoice is in no partition");

		s = tapOn(s, "rows[5]/row.overdue");
		Assert.same(["1715.00", "530.50", "2100.00"], totals(s.state), "filing it puts the money somewhere");
	}
}
