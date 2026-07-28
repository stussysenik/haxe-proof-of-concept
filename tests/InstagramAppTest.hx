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
	The third app on the ladder, and the first one that is not a list. It cost
	the protocol exactly one container direction (`grid`) and no code that knows
	what a photo is. If this file ever needs a special case in `src/kernel/`,
	the claim is false.
**/
class InstagramAppTest extends Test {
	static final M = new FixedMeasurer();
	static final VP:Viewport = {w: 420, h: 900};

	static function insta():Doc {
		return switch Parse.parse(haxe.Resource.getString("instagram")) {
			case POk(d): d;
			case PErr(path, reason): throw 'instagram must parse: $path — $reason';
		}
	}

	static function photos(s:Dynamic):Array<Dynamic> {
		return Paths.get(s, "photos");
	}

	static function captions(s:Dynamic):Array<String> {
		return [for (p in photos(s)) Reflect.field(p, "caption")];
	}

	static function tapOn(store:Store, id:String):Store {
		final frames = App.frames(store.doc, store.state, VP, M);
		final target = Lambda.find(frames, f -> f.id == id);
		Assert.notNull(target, 'no frame "$id" on screen');
		final hit = HitTest.interactive(frames, target.x + target.w / 2, target.y + target.h / 2);
		Assert.equals(id, hit.id);
		return store.dispatch(Tap(hit.id));
	}

	function testPostLikeAndDeleteRunOnTheSameKernel() {
		var s = Store.of(insta());
		Assert.equals("4", Paths.get(s.state, "posts"));

		s = s.dispatch(TextInput("compose.caption", "harbour"));
		s = tapOn(s, "compose.post");
		Assert.same(["dawn", "grain", "static", "noon", "harbour"], captions(s.state));
		Assert.equals("5", Paths.get(s.state, "posts"));

		// The fifth tile is the second one on line two — a grid position that
		// only exists because the layout wrapped.
		s = tapOn(s, "tiles[4]/tile.like");
		Assert.equals("loved", Reflect.field(photos(s.state)[4], "liked"));
		Assert.equals("harbour", Reflect.field(photos(s.state)[4], "caption"), "setAt touches one field only");

		s = tapOn(s, "tiles[0]/tile.drop");
		Assert.same(["grain", "static", "noon", "harbour"], captions(s.state));
		Assert.equals("4", Paths.get(s.state, "posts"));

		Assert.same(["dawn", "grain", "static", "noon", "harbour"], captions(s.undo().state));
	}

	function testTilesAreSquareAndWrapAtThreeAcross() {
		final frames = App.frames(Store.of(insta()).doc, App.initial(insta()), VP, M);
		final tiles = [for (i in 0...4) Lambda.find(frames, f -> f.id == 'tiles[$i]/tile')];

		for (t in tiles) {
			Assert.notNull(t);
			Assert.floatEquals(t.w, t.h, "a tile is square whatever the viewport");
		}
		Assert.floatEquals(tiles[0].y, tiles[2].y, "the first three share a line");
		Assert.isTrue(tiles[3].y > tiles[0].y, "the fourth wrapped");
		Assert.floatEquals(tiles[0].x, tiles[3].x, "and it wrapped to the first column");
	}

	function testEveryTileButtonHitTestsToItsOwnRow() {
		final frames = App.frames(Store.of(insta()).doc, App.initial(insta()), VP, M);
		for (i in 0...4) {
			final b = Lambda.find(frames, f -> f.id == 'tiles[$i]/tile.drop');
			Assert.notNull(b, 'tile $i has a delete button');
			Assert.equals('tiles[$i]/tile.drop', HitTest.interactive(frames, b.x + 1, b.y + 1).id);
		}
	}
}
