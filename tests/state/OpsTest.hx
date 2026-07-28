package state;

import kernel.ir.Types;
import kernel.state.Derive;
import kernel.state.Ops;
import kernel.state.Paths;
import utest.Assert;
import utest.Test;

/** Every op, plus the no-ops. Old state in, new state out, input untouched. **/
class OpsTest extends Test {
	static function intent(name:String, params:Map<String, String>, ?path:Array<Int>):Intent {
		return {name: name, params: params, path: path == null ? [] : path, source: "test"};
	}

	static function base():Dynamic {
		return {
			draft: {title: "New", amount: "5.00"},
			records: [{title: "a", amount: "1.00"}, {title: "b", amount: "2.00"}]
		};
	}

	static function records(s:Dynamic):Array<Dynamic> {
		return Paths.get(s, "records");
	}

	function testAppendCopiesTheDraftAndClearsIt() {
		final s = base();
		final out = Ops.apply(s, intent("append", ["target" => "records", "from" => "draft"]));

		Assert.equals(3, records(out).length);
		Assert.equals("New", Reflect.field(records(out)[2], "title"));
		Assert.equals("", Paths.get(out, "draft.title"));
		Assert.equals("", Paths.get(out, "draft.amount"));

		// purity: the state we passed in is exactly as it was
		Assert.equals(2, records(s).length);
		Assert.equals("New", Paths.get(s, "draft.title"));
	}

	function testAppendedRecordIsACopyNotAnAlias() {
		final s = base();
		final out = Ops.apply(s, intent("append", ["target" => "records", "from" => "draft"]));
		final after = Ops.apply(out, intent("set", ["target" => "draft.title", "value" => "changed"]));
		Assert.equals("New", Reflect.field(records(after)[2], "title"));
	}

	function testRemoveAtUsesTheIntentPath() {
		final out = Ops.apply(base(), intent("removeAt", ["target" => "records"], [0]));
		Assert.equals(1, records(out).length);
		Assert.equals("b", Reflect.field(records(out)[0], "title"));
	}

	function testReplaceAtOverwritesTheIndexedRecord() {
		final out = Ops.apply(base(), intent("replaceAt", ["target" => "records", "from" => "draft"], [1]));
		Assert.equals(2, records(out).length);
		Assert.equals("New", Reflect.field(records(out)[1], "title"));
		Assert.equals("", Paths.get(out, "draft.title"));
	}

	function testLoadAtCopiesARecordIntoTheDraft() {
		final out = Ops.apply(base(), intent("loadAt", ["target" => "records", "into" => "draft"], [1]));
		Assert.equals("b", Paths.get(out, "draft.title"));
		Assert.equals("2.00", Paths.get(out, "draft.amount"));
	}

	function testSetWritesALiteralAndCreatesMissingParents() {
		final out = Ops.apply(base(), intent("set", ["target" => "ui.mode", "value" => "edit"]));
		Assert.equals("edit", Paths.get(out, "ui.mode"));
	}

	function testClearBlanksEveryScalarField() {
		final out = Ops.apply(base(), intent("clear", ["target" => "draft"]));
		Assert.equals("", Paths.get(out, "draft.title"));
		Assert.equals("", Paths.get(out, "draft.amount"));
	}

	function testOutOfRangeAndMissingTargetsAreInertNotFatal() {
		final s = base();
		Assert.equals(s, Ops.apply(s, intent("removeAt", ["target" => "records"], [9])));
		Assert.equals(s, Ops.apply(s, intent("removeAt", ["target" => "records"])));
		Assert.equals(s, Ops.apply(s, intent("append", ["target" => "nope", "from" => "draft"])));
		Assert.equals(s, Ops.apply(s, intent("loadAt", ["target" => "draft", "into" => "x"], [0])));
		Assert.equals(s, Ops.apply(s, intent("launchMissiles", new Map())));
	}

	// ── derivations ───────────────────────────────────────────────────────

	static final TOTAL:Array<DerivedEntry> = [
		{key: "total", derivation: Sum("records", "amount"), where: null},
		{key: "n", derivation: Count("records"), where: null}
	];

	function testSumAndCount() {
		final out = Derive.apply(TOTAL, base());
		Assert.equals("3.00", Paths.get(out, "total"));
		Assert.equals("2", Paths.get(out, "n"));
	}

	function testSumIgnoresUnparseableValuesAndMissingCollections() {
		final s:Dynamic = {records: [{amount: "1.50"}, {amount: "oops"}, {}]};
		Assert.equals("1.50", Paths.get(Derive.apply(TOTAL, s), "total"));
		Assert.equals("0.00", Paths.get(Derive.apply(TOTAL, {}), "total"));
		Assert.equals("0", Paths.get(Derive.apply(TOTAL, {}), "n"));
	}

	// ── partitions ────────────────────────────────────────────────────────

	/**
		A business document is one list partitioned by status, summed per
		partition. Without a predicate the only expressible document is a list
		with one total under it, which is why every fixture came out a todo app.
	**/
	static final PARTITIONED:Array<DerivedEntry> = [
		{key: "open", derivation: Sum("invoices", "amount"), where: {field: "status", value: "open"}},
		{key: "paid", derivation: Sum("invoices", "amount"), where: {field: "status", value: "paid"}},
		{key: "openCount", derivation: Count("invoices"), where: {field: "status", value: "open"}}
	];

	static function invoices():Dynamic {
		return {
			invoices: [
				{title: "a", amount: "10.00", status: "open"},
				{title: "b", amount: "2.50", status: "open"},
				{title: "c", amount: "7.00", status: "paid"}
			]
		};
	}

	function testWherePartitionsOneListIntoOpposingTotals() {
		final out = Derive.apply(PARTITIONED, invoices());
		Assert.equals("12.50", Paths.get(out, "open"));
		Assert.equals("7.00", Paths.get(out, "paid"));
		Assert.equals("2", Paths.get(out, "openCount"));
	}

	/**
		The demo that needs no caption: one record changes status, and the two
		totals move in opposite directions by the same amount. `setAt` already
		existed — a transition is a field write, not a new op.
	**/
	function testATransitionMovesBothTotalsByTheSameAmount() {
		final s = Ops.apply(invoices(), intent("setAt", ["target" => "invoices", "field" => "status", "value" => "paid"], [0]));
		final out = Derive.apply(PARTITIONED, s);
		Assert.equals("2.50", Paths.get(out, "open"));
		Assert.equals("17.00", Paths.get(out, "paid"));
		Assert.equals("1", Paths.get(out, "openCount"));
	}

	function testWhereSkipsItemsMissingTheFieldAndSurvivesAnEmptyPartition() {
		final s:Dynamic = {invoices: [{amount: "1.00"}, {amount: "2.00", status: "void"}]};
		final out = Derive.apply(PARTITIONED, s);
		Assert.equals("0.00", Paths.get(out, "open"));
		Assert.equals("0.00", Paths.get(out, "paid"));
		Assert.equals("0", Paths.get(out, "openCount"));
	}

	function testSumFormatsConsistentlyAcrossTargets() {
		final s:Dynamic = {records: [{amount: "0.1"}, {amount: "0.2"}]};
		Assert.equals("0.30", Paths.get(Derive.apply(TOTAL, s), "total"));

		final neg:Dynamic = {records: [{amount: "-12.05"}]};
		Assert.equals("-12.05", Paths.get(Derive.apply(TOTAL, neg), "total"));
	}
}
