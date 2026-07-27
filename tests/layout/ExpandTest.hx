package layout;

import kernel.ir.Types;
import kernel.layout.Expand;
import utest.Assert;
import utest.Test;

/**
	Expansion turns a document into a bind-free, each-free tree. After it runs,
	layout is a pure geometry problem with no knowledge of state.
**/
class ExpandTest extends Test {
	static function doc(root:Node, state:Dynamic):Doc {
		return {version: 0, root: root, state: state, derived: []};
	}

	static function frame(id:String, kids:Array<Node>):Node {
		return Frame(id, Column, 0, {top: 0, right: 0, bottom: 0, left: 0}, cast {}, cast {}, kids);
	}

	static function text(id:String, src:TextSource):Node {
		return Text(id, src, 14, 400, 0x111111);
	}

	static function textOf(n:Node):String {
		return switch n {
			case Text(_, Lit(s), _, _, _): s;
			case other: 'not literal text: $other';
		};
	}

	static function idOf(n:Node):String {
		return switch n {
			case Frame(id, _, _, _, _, _, _), Rect(id, _, _), Text(id, _, _, _, _), Button(id, _, _, _), Input(id, _, _, _),
				Each(id, _, _): id;
		};
	}

	static function kidsOf(n:Node):Array<Node> {
		return switch n {
			case Frame(_, _, _, _, _, _, kids): kids;
			case other: throw 'not a frame: $other';
		};
	}

	function testBindResolvesFromState() {
		final out = Expand.expand(doc(frame("r", [text("t", Bind("draft.title"))]), {draft: {title: "Coffee"}})).root;
		Assert.equals("Coffee", textOf(kidsOf(out)[0]));
	}

	function testUnresolvedBindBecomesEmptyString() {
		final out = Expand.expand(doc(frame("r", [text("t", Bind("nope.here"))]), {})).root;
		Assert.equals("", textOf(kidsOf(out)[0]));
	}

	function testNumbersStringify() {
		final out = Expand.expand(doc(frame("r", [text("t", Bind("n"))]), {n: 42})).root;
		Assert.equals("42", textOf(kidsOf(out)[0]));
	}

	function testEachExpandsWithNamespacedIds() {
		final tpl = frame("row", [text("row.title", Bind("item.title"))]);
		final out = Expand.expand(doc(frame("r", [Each("rows", "records", tpl)]), {records: [{title: "a"}, {title: "b"}]})).root;

		final kids = kidsOf(out);
		Assert.equals(2, kids.length);
		Assert.equals("rows[0]/row", idOf(kids[0]));
		Assert.equals("rows[1]/row", idOf(kids[1]));
		Assert.equals("rows[0]/row.title", idOf(kidsOf(kids[0])[0]));
		Assert.equals("a", textOf(kidsOf(kids[0])[0]));
		Assert.equals("b", textOf(kidsOf(kids[1])[0]));
	}

	function testEachExposesIndex() {
		final tpl = text("row.n", Bind("index"));
		final out = Expand.expand(doc(frame("r", [Each("rows", "xs", tpl)]), {xs: [{}, {}, {}]})).root;
		Assert.equals("2", textOf(kidsOf(out)[2]));
	}

	function testEachOverMissingOrNonArrayBindingExpandsToNothing() {
		final tpl = text("row", Lit("x"));
		Assert.equals(0, kidsOf(Expand.expand(doc(frame("r", [Each("rows", "gone", tpl)]), {})).root).length);
		Assert.equals(0, kidsOf(Expand.expand(doc(frame("r", [Each("rows", "s", tpl)]), {s: "nope"})).root).length);
	}

	function testEachAtRootWrapsInSyntheticFrame() {
		final out = Expand.expand(doc(Each("rows", "xs", text("row", Lit("x"))), {xs: [{}, {}]})).root;
		Assert.equals("#root", idOf(out));
		Assert.equals(2, kidsOf(out).length);
	}

	function testInputValueComesFromItsBind() {
		final out = Expand.expand(doc(frame("r", [Input("i", "draft.title", "Title", cast {})]), {draft: {title: "typed"}})).root;
		switch kidsOf(out)[0] {
			case Input(_, bind, placeholder, _):
				// The bind path survives expansion — reducers (M4) need it.
				Assert.equals("draft.title", bind);
				Assert.equals("Title", placeholder);
			case other:
				Assert.fail('expected Input, got $other');
		}
	}

	function testExpansionIsIdempotentOnBindFreeTrees() {
		final tree = frame("r", [text("t", Lit("plain"))]);
		final once = Expand.expand(doc(tree, {})).root;
		Assert.same(once, Expand.expand({version: 0, root: once, state: {}, derived: []}).root);
	}

	function testInputValuesAreCollectedByInstanceId() {
		final tpl = Input("row.edit", "item.title", "Title", cast {});
		final values = Expand.expand(doc(frame("r", [Input("i", "draft.title", "T", cast {}), Each("rows", "xs", tpl)]), {
			draft: {title: "typed"},
			xs: [{title: "a"}, {title: "b"}]
		})).inputs;

		Assert.equals("typed", values.get("i"));
		Assert.equals("a", values.get("rows[0]/row.edit"));
		Assert.equals("b", values.get("rows[1]/row.edit"));
	}
}
