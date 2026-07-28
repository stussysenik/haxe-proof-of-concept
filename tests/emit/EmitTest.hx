package emit;

import kernel.emit.Css;
import kernel.emit.Element;
import kernel.emit.Lower;
import kernel.emit.target.Html;
import kernel.emit.target.Svelte;
import kernel.ir.Parse;
import kernel.ir.Types;
import utest.Assert;
import utest.Test;

/**
	The emit seam. Golden strings on three targets, no browser: the emitters are
	pure functions of a document, so a string is the whole assertion.
**/
class EmitTest extends Test {
	static function doc(name:String):Doc {
		return switch Parse.parse(haxe.Resource.getString(name)) {
			case POk(d): d;
			case PErr(path, reason): throw 'fixture $name failed to parse at $path: $reason';
		}
	}

	// -- the seam ------------------------------------------------------------

	/**
		The load-bearing test of this milestone. `kernel.layout.Expand` unrolls
		`each`; lowering must not. If this ever goes green-by-expansion, every
		framework target silently degrades to unrolled markup and nothing else
		would notice.
	**/
	function testLoweringKeepsTheLoop() {
		Assert.isTrue(findRepeat(Lower.lower(doc("todo"))) != null, "todo lowers with its Repeat intact");
	}

	function testLoweringKeepsTheBind() {
		final r = findRepeat(Lower.lower(doc("todo")));
		Assert.isTrue(hasInterp(r), "a repeat body still interpolates rather than holding resolved text");
	}

	static function findRepeat(el:El):Null<El> {
		return switch el {
			case Repeat(_, _, _, _): el;
			case Elem(_, _, _, _, kids):
				for (k in kids) {
					final hit = findRepeat(k);
					if (hit != null)
						return hit;
				}
				null;
			case Lit(_) | Interp(_): null;
		}
	}

	static function hasInterp(el:Null<El>):Bool {
		return switch el {
			case null: false;
			case Interp(_): true;
			case Repeat(_, _, _, body): hasInterp(body);
			case Elem(_, _, _, _, kids): Lambda.exists(kids, hasInterp);
			case Lit(_): false;
		}
	}

	// -- lowering ------------------------------------------------------------

	function testContainersMapToCss() {
		final decls = declsOf(Lower.lower(doc("todo")), "root");
		Assert.equals("flex", find(decls, "display"));
		Assert.equals("column", find(decls, "flex-direction"));
		Assert.equals("12px", find(decls, "gap"));
		Assert.equals("20px 20px 20px 20px", find(decls, "padding"));
		Assert.equals("#101014", find(decls, "background"));
	}

	function testGridMapsToGridTemplate() {
		final el = Lower.lower(doc("instagram"));
		final grid = firstGrid(el);
		Assert.notNull(grid, "instagram has a grid container");
		Assert.isTrue(StringTools.startsWith(find(grid, "grid-template-columns"), "repeat("));
	}

	/**
		Overflow is visible by decision — the solver never shrinks a child that
		does not fit. CSS shrinks by default, so without this the page and the
		resolved layout disagree.
	**/
	function testFlexChildrenDoNotShrink() {
		Assert.equals("0", find(declsOf(Lower.lower(doc("todo")), "head.title"), "flex-shrink"));
	}

	static function declsOf(el:El, id:String):Array<Decl> {
		return switch el {
			case Elem(_, i, _, decls, kids):
				if (i == id)
					decls
				else {
					for (k in kids) {
						final hit = declsOf(k, id);
						if (hit != null)
							return hit;
					}
					null;
				}
			case Repeat(_, _, _, body): declsOf(body, id);
			case Lit(_) | Interp(_): null;
		}
	}

	static function firstGrid(el:El):Null<Array<Decl>> {
		return switch el {
			case Elem(_, _, _, decls, kids):
				if (find(decls, "grid-template-columns") != null)
					decls
				else {
					for (k in kids) {
						final hit = firstGrid(k);
						if (hit != null)
							return hit;
					}
					null;
				}
			case Repeat(_, _, _, body): firstGrid(body);
			case Lit(_) | Interp(_): null;
		}
	}

	static function find(decls:Null<Array<Decl>>, prop:String):Null<String> {
		if (decls == null)
			return null;
		for (d in decls)
			if (d.prop == prop)
				return d.value;
		return null;
	}

	// -- css -----------------------------------------------------------------

	function testClassNamesAreCssSafe() {
		Assert.equals("n-head_title", Css.className("head.title"));
		Assert.equals("n-rows_0__row_title", Css.className("rows[0]/row.title"));
	}

	function testOneRulePerNodeNotPerInstance() {
		final sheet = Css.sheet(Lower.lower(doc("todo")));
		Assert.equals(1, count(sheet, ".n-item_title {"), "a repeated node contributes exactly one rule");
	}

	// -- html ----------------------------------------------------------------

	function testHtmlIsAWholeDocument() {
		final out = Html.emit(doc("ledger"));
		Assert.isTrue(StringTools.startsWith(out, "<!doctype html>"));
		Assert.isTrue(out.indexOf("<style>") != -1);
		Assert.isTrue(StringTools.endsWith(out, "</html>\n"));
	}

	/** The static target resolves the loop: three todos, three rows. **/
	function testHtmlUnrollsEachAgainstState() {
		final d = doc("todo");
		final rows:Array<Dynamic> = kernel.state.Paths.get(d.state, "todos");
		// Namespaced per instance, exactly as the kernel names frames.
		final out = Html.emit(d);
		Assert.equals(rows.length, count(out, '/item"'), "one row container per item");
		Assert.isTrue(out.indexOf('data-id="items[0]/item.title"') != -1);
		Assert.isTrue(out.indexOf('data-id="items[1]/item.title"') != -1);
	}

	function testHtmlResolvesBinds() {
		final d = doc("todo");
		final first:Dynamic = (cast kernel.state.Paths.get(d.state, "todos") : Array<Dynamic>)[0];
		Assert.isTrue(Html.emit(d).indexOf(Std.string(Reflect.field(first, "title"))) != -1, "the first todo's title is in the markup");
	}

	function testHtmlCarriesIntentsDeclaratively() {
		final out = Html.emit(doc("todo"));
		Assert.isTrue(out.indexOf('data-intent="append"') != -1);
		Assert.isTrue(out.indexOf('data-p-target="todos"') != -1);
	}

	function testHtmlEscapes() {
		final out = Html.emit(hostile());
		Assert.isTrue(out.indexOf("<script>") == -1, "injected markup does not survive as markup");
		Assert.isTrue(out.indexOf("&lt;script&gt;") != -1);
	}

	static function hostile():Doc {
		return {
			version: 0,
			root: Text("t", Lit("<script>alert(1)</script>"), 14, 400, 0x111111),
			state: {},
			derived: []
		};
	}

	// -- svelte --------------------------------------------------------------

	/** The same document, the same seam, a different spelling of all four. **/
	function testSvelteKeepsTheLoop() {
		final out = Svelte.emit(doc("todo"));
		Assert.isTrue(out.indexOf("{#each state.todos as item") != -1);
		Assert.isTrue(out.indexOf("{/each}") != -1);
	}

	function testSvelteInterpolatesRatherThanResolving() {
		final out = Svelte.emit(doc("todo"));
		Assert.isTrue(out.indexOf("{item.title}") != -1, "the item path stays an expression");
		Assert.isTrue(out.indexOf("{state.open}") != -1, "a root path is scoped to state");
	}

	function testSvelteBindsInputsTwoWay() {
		Assert.isTrue(Svelte.emit(doc("todo")).indexOf("bind:value={state.draft.title}") != -1);
	}

	function testSvelteDispatchesIntents() {
		Assert.isTrue(Svelte.emit(doc("todo")).indexOf("dispatch(state, 'append'") != -1);
	}

	/**
		A component has no frame instance ids, so the loop must carry the index
		the kernel would otherwise read off `rows[0]/…`. Without it every row's
		intent silently targets row zero.
	**/
	function testSvelteCarriesTheRowIndexIntoIntents() {
		final out = Svelte.emit(doc("todo"));
		Assert.isTrue(out.indexOf("{#each state.todos as item, i}") != -1);
		Assert.isTrue(out.indexOf("dispatch(state, 'removeAt', { target: 'todos', index: i })") != -1);
	}

	/**
		Row identity must survive into either output or the canvas cannot tell
		row 2 from row 0 — the same reason the loop carries its index.
	**/
	function testSvelteNamespacesRowIdsAtRunTime() {
		Assert.isTrue(Svelte.emit(doc("todo")).indexOf("data-id={`items[${i}]/item.title`}") != -1);
	}

	function testSvelteShipsItsStateAndStyles() {
		final out = Svelte.emit(doc("todo"));
		Assert.isTrue(out.indexOf("let state = $state({") != -1);
		Assert.isTrue(out.indexOf("<style>") != -1);
	}

	// -- the page carries its own metrics -------------------------------------

	/**
		The three lines that make the geometry gate assertable. Without the face
		the page measures whatever font the machine has; without the stated line
		height the browser rounds a font's ascent to whole pixels and every line
		below drifts; without `font-synthesis: none` a 600-weight heading is
		smeared bold and every glyph in it widens past what the solver measured.
	**/
	function testHtmlShipsTheFaceItWasMeasuredWith() {
		final out = Html.emit(doc("ledger"), {uri: "data:font/woff2;base64,AAA=", lineHeight: 1.21});
		Assert.isTrue(out.indexOf("@font-face") != -1, "the page carries the face");
		Assert.isTrue(out.indexOf("data:font/woff2;base64,AAA=") != -1, "inlined, so the page stays one file");
		Assert.isTrue(out.indexOf("span { line-height: 1.21; }") != -1, "the line box is stated, not re-derived");
		Assert.isTrue(out.indexOf("font-synthesis: none") != -1, "no faked weights to widen the text");
	}

	/** No face, no claim: a page that cannot guarantee metrics does not pretend to. **/
	function testHtmlWithoutAFaceMakesNoFontClaim() {
		final out = Html.emit(doc("ledger"));
		Assert.isTrue(out.indexOf("@font-face") == -1);
		Assert.isTrue(out.indexOf("line-height") == -1);
	}

	/**
		Derived state is state the document computes rather than stores. The
		solver resolves against `App.initial`, so a target that renders `doc.state`
		raw prints an empty box where the ledger's total goes — and then disagrees
		with its own layout by the height of one line.
	**/
	function testHtmlRendersDerivedState() {
		final d = doc("ledger");
		final total = kernel.state.Paths.get(kernel.App.initial(d), "total");
		Assert.notNull(total, "the ledger derives a total");
		Assert.isTrue(Html.emit(d).indexOf(Std.string(total)) != -1, "and the page prints it");
	}

	function testSvelteShipsDerivedStateInItsInitialValue() {
		final d = doc("ledger");
		final total = kernel.state.Paths.get(kernel.App.initial(d), "total");
		Assert.isTrue(Svelte.emit(d).indexOf(Std.string(total)) != -1);
	}

	// -- every fixture, both targets -----------------------------------------

	function testEveryFixtureEmitsOnBothTargets() {
		for (name in ["ledger", "ledger-editorial", "todo", "instagram", "invoices"]) {
			final d = doc(name);
			Assert.isTrue(Html.emit(d).length > 200, '$name emits html');
			Assert.isTrue(Svelte.emit(d).length > 200, '$name emits svelte');
		}
	}

	static function count(haystack:String, needle:String):Int {
		var n = 0;
		var i = haystack.indexOf(needle);
		while (i != -1) {
			n++;
			i = haystack.indexOf(needle, i + needle.length);
		}
		return n;
	}
}
