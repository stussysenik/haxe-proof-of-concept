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
	A second app, authored as one JSON document with **zero kernel changes**.
	If this file ever needs a special case in `src/kernel/`, the protocol claim
	is false and the milestone has failed — that is what this test is for, not
	coverage of the todo app itself.
**/
class TodoAppTest extends Test {
	static final M = new FixedMeasurer();
	static final VP:Viewport = {w: 420, h: 900};

	static function todo():Doc {
		return switch Parse.parse(haxe.Resource.getString("todo")) {
			case POk(d): d;
			case PErr(path, reason): throw 'todo must parse: $path — $reason';
		}
	}

	static function items(s:Dynamic):Array<Dynamic> {
		return Paths.get(s, "todos");
	}

	static function titles(s:Dynamic):Array<String> {
		return [for (t in items(s)) Reflect.field(t, "title")];
	}

	/** Drive it the way a viewport would: hit-test a point, dispatch the hit. **/
	static function tapOn(store:Store, id:String):Store {
		final frames = App.frames(store.doc, store.state, VP, M);
		final target = Lambda.find(frames, f -> f.id == id);
		Assert.notNull(target, 'no frame "$id" on screen');
		final hit = HitTest.interactive(frames, target.x + target.w / 2, target.y + target.h / 2);
		Assert.equals(id, hit.id);
		return store.dispatch(Tap(hit.id));
	}

	function testADifferentAppRunsOnTheSameKernel() {
		var s = Store.of(todo());
		Assert.equals("2", Paths.get(s.state, "open"));

		s = s.dispatch(TextInput("new.title", "Buy oat milk"));
		s = tapOn(s, "new.add");
		Assert.same(["Ship the kernel gate", "Write the morph fixture", "Buy oat milk"], titles(s.state));
		Assert.equals("3", Paths.get(s.state, "open"));

		s = tapOn(s, "items[0]/item.done");
		Assert.equals("x", Reflect.field(items(s.state)[0], "done"));
		Assert.equals("Ship the kernel gate", Reflect.field(items(s.state)[0], "title"), "setAt touches one field only");

		s = tapOn(s, "items[1]/item.drop");
		Assert.same(["Ship the kernel gate", "Buy oat milk"], titles(s.state));

		Assert.same(["Ship the kernel gate", "Write the morph fixture", "Buy oat milk"], titles(s.undo().state));
	}

	function testItLaysOutAndHitTestsLikeAnyOtherDocument() {
		final s = Store.of(todo());
		final frames = App.frames(s.doc, s.state, VP, M);

		final root = frames[0];
		Assert.equals("root", root.id);
		Assert.equals(420.0, root.w);

		for (i in 0...2) {
			final b = Lambda.find(frames, f -> f.id == 'items[$i]/item.drop');
			Assert.notNull(b);
			Assert.equals('items[$i]/item.drop', HitTest.interactive(frames, b.x + 1, b.y + 1).id);
		}

		final rows = [for (f in frames) if (StringTools.endsWith(f.id, "/item")) f];
		Assert.equals(2, rows.length);
		Assert.isTrue(rows[1].y > rows[0].y);
	}
}
