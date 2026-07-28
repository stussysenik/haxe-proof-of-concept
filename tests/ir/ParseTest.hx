package ir;

import kernel.ir.Parse;
import kernel.ir.Types;
import utest.Assert;
import utest.Test;

/**
	The parser is total: any string in, exactly one `ParseResult` out. The
	ledger fixture is a real app document, so these asserts double as a
	protocol-expressiveness check.
**/
class ParseTest extends Test {
	static function ledger():Doc {
		return switch Parse.parse(haxe.Resource.getString("ledger")) {
			case POk(doc): doc;
			case PErr(path, reason): throw 'ledger must parse, got $path: $reason';
		}
	}

	function testLedgerRoundTripsToTypedTree() {
		final doc = ledger();
		Assert.equals(0, doc.version);

		switch doc.root {
			case Frame(id, dir, gap, padding, _, style, children):
				Assert.equals("root", id);
				Assert.equals(Column, dir);
				Assert.equals(16.0, gap);
				Assert.equals(24.0, padding.left);
				Assert.equals(0x0E0E11, style.fill);
				Assert.equals(3, children.length);
			case other:
				Assert.fail('root must be a Frame, got $other');
		}
	}

	function testHeaderBindsTotal() {
		final header = switch ledger().root {
			case Frame(_, _, _, _, _, _, children): children[0];
			case _: null;
		};
		switch header {
			case Frame(_, dir, _, _, _, _, kids):
				Assert.equals(Row, dir);
				switch kids[0] {
					case Text(id, content, size, weight, _):
						Assert.equals("header.title", id);
						Assert.same(Lit("Ledger"), content);
						Assert.equals(28.0, size);
						Assert.equals(700, weight);
					case other: Assert.fail('expected Text, got $other');
				}
				switch kids[2] {
					case Text(_, content, _, _, _): Assert.same(Bind("total"), content);
					case other: Assert.fail('expected bound Text, got $other');
				}
			case other:
				Assert.fail('expected header Frame, got $other');
		}
	}

	function testFormCarriesInputsAndClosedAction() {
		final form = switch ledger().root {
			case Frame(_, _, _, _, _, _, children): children[1];
			case _: null;
		};
		switch form {
			case Frame(_, _, _, _, _, _, kids):
				switch kids[0] {
					case Input(id, bind, placeholder, sizing):
						Assert.equals("form.title", id);
						Assert.equals("draft.title", bind);
						Assert.equals("Title", placeholder);
						Assert.equals(2.0, sizing.flexGrow);
					case other: Assert.fail('expected Input, got $other');
				}
				switch kids[2] {
					case Button(_, label, action, sizing):
						Assert.equals("Add", label);
						Assert.equals("append", action.intent);
						Assert.equals("records", action.params.get("target"));
						Assert.equals("draft", action.params.get("from"));
						Assert.equals(88.0, sizing.width);
					case other: Assert.fail('expected Button, got $other');
				}
			case other:
				Assert.fail('expected form Frame, got $other');
		}
	}

	function testDerivedBlockParsesInDeclarationOrder() {
		final d = ledger().derived;
		Assert.equals(2, d.length);
		Assert.equals("total", d[0].key);
		Assert.same(Sum("records", "amount"), d[0].derivation);
		Assert.same(Count("records"), d[1].derivation);
		Assert.isNull(d[0].where, "no `where` is the whole collection, not an empty partition");
	}

	/** The partition is a predicate on the collection, not a change of op. **/
	function testWherePartitionsADerivationWithoutGrowingTheOpList() {
		final d = switch Parse.parse(haxe.Resource.getString("invoices")) {
			case POk(doc): doc.derived;
			case PErr(path, reason): throw 'invoices must parse: $path — $reason';
		};
		Assert.same(Sum("invoices", "amount"), d[0].derivation);
		Assert.equals("status", d[0].where.field);
		Assert.equals("open", d[0].where.value);
		Assert.isNull(d[3].where, "the unpartitioned count is untouched");
	}

	function testEachCarriesTemplateWithDeleteIntent() {
		final rows = switch ledger().root {
			case Frame(_, _, _, _, _, _, children): children[2];
			case _: null;
		};
		switch rows {
			case Each(id, bind, template):
				Assert.equals("rows", id);
				Assert.equals("records", bind);
				switch template {
					case Frame(_, _, _, _, _, _, kids):
						Assert.equals(7, kids.length);
						switch kids[6] {
							case Button(_, _, action, _):
								Assert.equals("removeAt", action.intent);
								Assert.equals("records", action.params.get("target"));
							case other: Assert.fail('expected delete Button, got $other');
						}
					case other: Assert.fail('expected template Frame, got $other');
				}
			case other:
				Assert.fail('expected Each, got $other');
		}
	}

	function testInitialStateSurvivesAsRawData() {
		final state = ledger().state;
		final records:Array<Dynamic> = Reflect.field(state, "records");
		Assert.equals(2, records.length);
		Assert.equals("Coffee beans", Reflect.field(records[0], "title"));
	}

	function testDefaultsApplyWhenOptionalFieldsAbsent() {
		switch Parse.parse('{"version":0,"root":{"type":"text","id":"t","content":"hi"}}') {
			case POk(doc):
				switch doc.root {
					case Text(_, _, size, weight, color):
						Assert.equals(14.0, size);
						Assert.equals(400, weight);
						Assert.equals(0x111111, color);
					case other: Assert.fail('expected Text, got $other');
				}
			case PErr(path, reason):
				Assert.fail('expected POk, got $path: $reason');
		}
	}

	/** Every invalid fixture: rejected, and the path points at the violation. **/
	function testInvalidFixturesRejectedWithPrecisePaths() {
		final cases = [
			"missing-id" => "$.root.children[0]",
			"unknown-type" => "$.root.children[0].type",
			"bad-dir" => "$.root.dir",
			"gap-not-number" => "$.root.gap",
			"negative-size" => "$.root.children[0].sizing.width",
			"button-missing-action" => "$.root.children[0]",
			"each-bind-not-string" => "$.root.children[0].bind",
			"duplicate-id" => "$.root.children[1].id",
			"unknown-intent" => "$.root.children[0].action.intent",
			"missing-action-param" => "$.root.children[0].action",
			"where-missing-is" => "$.derived[0].where"
		];
		for (name => expectedPath in cases) {
			switch Parse.parse(haxe.Resource.getString('invalid/$name')) {
				case POk(_): Assert.fail('$name must be rejected');
				case PErr(path, _): Assert.equals(expectedPath, path, '$name error path');
			}
		}
	}

	function testMalformedJsonIsRejectedNotThrown() {
		switch Parse.parse("{ not json") {
			case POk(_): Assert.fail("malformed JSON must be rejected");
			case PErr(path, reason):
				Assert.equals("$", path);
				Assert.stringContains("invalid JSON", reason);
		}
	}

	function testWrongVersionRejected() {
		switch Parse.parse('{"version":1,"root":{"type":"rect","id":"r"}}') {
			case POk(_): Assert.fail("version 1 must be rejected");
			case PErr(path, _): Assert.equals("$.version", path);
		}
	}
}
