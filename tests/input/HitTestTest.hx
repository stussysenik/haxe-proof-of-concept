package input;

import kernel.input.HitTest;
import kernel.input.Intents;
import kernel.layout.Types;
import utest.Assert;
import utest.Test;

class HitTestTest extends Test {
	static function f(id:String, x:Float, y:Float, w:Float, h:Float, z:Int, paint:Paint):ResolvedFrame {
		return {id: id, x: x, y: y, w: w, h: h, z: z, paint: paint, opacity: 1};
	}

	static final SCENE:Array<ResolvedFrame> = [
		f("bg", 0, 0, 100, 100, 0, PBox(cast {})),
		f("card", 10, 10, 50, 50, 1, PBox(cast {})),
		f("button", 20, 20, 20, 10, 2, PButton("Go", {intent: "clear", params: ["target" => "draft"]})),
		f("field", 20, 40, 20, 10, 3, PInput("", "Type", "draft.title"))
	];

	function testTopmostWins() {
		Assert.equals("button", HitTest.topmost(SCENE, 25, 25).id);
		Assert.equals("card", HitTest.topmost(SCENE, 15, 15).id);
		Assert.equals("bg", HitTest.topmost(SCENE, 90, 90).id);
	}

	function testInteractiveSkipsDecoration() {
		Assert.equals("button", HitTest.interactive(SCENE, 25, 25).id);
		Assert.equals("field", HitTest.interactive(SCENE, 25, 45).id);
		Assert.isNull(HitTest.interactive(SCENE, 15, 15));
	}

	function testMissesReturnNull() {
		Assert.isNull(HitTest.topmost(SCENE, -1, 50));
		Assert.isNull(HitTest.topmost(SCENE, 50, 200));
		Assert.isNull(HitTest.topmost([], 0, 0));
	}

	function testEdgesAreHalfOpen() {
		// A point on the left/top edge hits; the right/bottom edge belongs to
		// the next frame, so adjacent frames never both claim a pixel.
		Assert.equals("button", HitTest.topmost(SCENE, 20, 20).id);
		Assert.equals("card", HitTest.topmost(SCENE, 40, 20).id);
	}

	function testIntentPathIsReadOffTheInstanceId() {
		Assert.same([], Intents.pathOf("form.add"));
		Assert.same([0], Intents.pathOf("rows[0]/row.delete"));
		Assert.same([12], Intents.pathOf("rows[12]/row.delete"));
		Assert.same([2, 5], Intents.pathOf("groups[2]/rows[5]/cell"));
		Assert.same([], Intents.pathOf("weird[/broken"));
	}
}
