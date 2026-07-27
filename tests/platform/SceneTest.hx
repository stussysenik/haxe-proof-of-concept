package platform;

import kernel.ir.Types;
import kernel.layout.Chrome;
import kernel.layout.Types;
import platform.web.Atlas;
import platform.web.Scene;
import utest.Assert;
import utest.Test;

/**
	The command buffer is the renderer's whole contract: frames in, instances
	out, no GL anywhere. Every assertion here runs on interp, node and hxcpp —
	the browser only ever has to prove that the buffer reaches the GPU.
**/
class SceneTest extends Test {
	final atlas = new FixedAtlas();

	static function frame(id:String, x:Float, y:Float, w:Float, h:Float, paint:Paint, opacity = 1.0):ResolvedFrame {
		return {id: id, x: x, y: y, w: w, h: h, z: 0, paint: paint, opacity: opacity};
	}

	// ── boxes ─────────────────────────────────────────────────────────────

	function testFilledBoxBecomesOneInstance() {
		final out = Scene.build([frame("r", 10, 20, 100, 40, PBox({fill: 0x336699, cornerRadius: 6}))], atlas);
		Assert.equals(1, out.length);
		final i = out[0];
		Assert.equals(Scene.KIND_BOX, i.kind);
		Assert.floatEquals(10, i.x);
		Assert.floatEquals(20, i.y);
		Assert.floatEquals(100, i.w);
		Assert.floatEquals(40, i.h);
		Assert.floatEquals(6, i.radius);
		Assert.equals(0x336699, i.fill);
		Assert.floatEquals(0, i.border);
	}

	/** Containers are mostly invisible; drawing them would be thousands of no-op quads. */
	function testInvisibleBoxIsDropped() {
		Assert.equals(0, Scene.build([frame("r", 0, 0, 10, 10, PBox({}))], atlas).length);
	}

	function testBorderOnlyBoxSurvives() {
		final out = Scene.build([frame("r", 0, 0, 10, 10, PBox({borderWidth: 2, borderColor: 0xFF0000}))], atlas);
		Assert.equals(1, out.length);
		Assert.floatEquals(2, out[0].border);
		Assert.equals(0xFF0000, out[0].borderColor);
	}

	/** Enter/exit is the one thing that moves opacity, and it must reach the buffer. */
	function testOpacityCarriesThrough() {
		final out = Scene.build([frame("r", 0, 0, 10, 10, PBox({fill: 0x000000}), 0.25)], atlas);
		Assert.floatEquals(0.25, out[0].alpha);
	}

	// ── text ──────────────────────────────────────────────────────────────

	function testTextEmitsOneGlyphPerCharacter() {
		final out = Scene.build([frame("t", 0, 0, 200, 20, PText("abc", 20, 400, 0x111111))], atlas);
		Assert.equals(3, out.length);
		for (i in out) {
			Assert.equals(Scene.KIND_GLYPH, i.kind);
			Assert.equals(0x111111, i.fill);
		}
	}

	function testGlyphsAdvanceAlongTheBaseline() {
		final out = Scene.build([frame("t", 100, 50, 200, 24, PText("ab", 20, 400, 0))], atlas);
		Assert.floatEquals(100, out[0].x);
		Assert.floatEquals(100 + 0.6 * 20, out[1].x);
		// Baseline sits an ascender below the box top; the quad hangs above it.
		Assert.floatEquals(50 + (FixedAtlas.ASCENDER - FixedAtlas.CAP) * 20, out[0].y);
		Assert.floatEquals(out[0].y, out[1].y);
	}

	function testSpaceAdvancesWithoutDrawing() {
		final out = Scene.build([frame("t", 0, 0, 200, 20, PText("a b", 10, 400, 0))], atlas);
		Assert.equals(2, out.length);
		Assert.floatEquals(2 * 0.6 * 10, out[1].x);
	}

	function testEmptyTextDrawsNothing() {
		Assert.equals(0, Scene.build([frame("t", 0, 0, 10, 10, PText("", 12, 400, 0))], atlas).length);
	}

	// ── interactive leaves ────────────────────────────────────────────────

	function testButtonIsChromePlusCenteredLabel() {
		final out = Scene.build([frame("b", 0, 0, 100, Chrome.BUTTON_HEIGHT, PButton("hi", {intent: "clear", params: new Map()}))], atlas);
		Assert.equals(3, out.length);
		Assert.equals(Scene.KIND_BOX, out[0].kind);
		Assert.equals(Scene.BUTTON_FILL, out[0].fill);
		final labelW = 2 * 0.6 * Chrome.BUTTON_TEXT_SIZE;
		Assert.floatEquals((100 - labelW) / 2, out[1].x);
	}

	function testInputShowsValueWhenPresent() {
		final out = Scene.build([frame("i", 0, 0, 160, Chrome.INPUT_HEIGHT, PInput("ab", "type…", "draft"))], atlas);
		Assert.equals(3, out.length);
		Assert.equals(Scene.INPUT_TEXT, out[1].fill);
		Assert.floatEquals(Scene.INPUT_PAD_X, out[1].x);
	}

	function testInputFallsBackToPlaceholderInMutedInk() {
		final out = Scene.build([frame("i", 0, 0, 160, Chrome.INPUT_HEIGHT, PInput("", "ab", "draft"))], atlas);
		Assert.equals(3, out.length);
		Assert.equals(Scene.INPUT_PLACEHOLDER, out[1].fill);
	}

	// ── the buffer itself ─────────────────────────────────────────────────

	function testPackIsStrideExact() {
		final out = Scene.build([frame("r", 1, 2, 3, 4, PBox({fill: 0xFF8000}))], atlas);
		final buf = Scene.pack(out);
		Assert.equals(Scene.STRIDE, buf.length);
		Assert.floatEquals(1, buf[0]);
		Assert.floatEquals(4, buf[3]);
		// Colour unpacks to normalised RGBA.
		Assert.floatEquals(1.0, buf[6]);
		Assert.floatEquals(0x80 / 255, buf[7]);
		Assert.floatEquals(0.0, buf[8]);
		Assert.floatEquals(1.0, buf[9]);
	}

	function testBuildIsDeterministic() {
		final fs = [
			frame("b", 0, 0, 80, Chrome.BUTTON_HEIGHT, PButton("go", {intent: "clear", params: new Map()})),
			frame("t", 0, 40, 80, 20, PText("hey", 16, 400, 0x222222))
		];
		Assert.same(Scene.pack(Scene.build(fs, atlas)), Scene.pack(Scene.build(fs, atlas)));
	}

	/** Painter's order is the frame order; the renderer must not sort. */
	function testInstanceOrderFollowsFrameOrder() {
		final out = Scene.build([
			frame("a", 0, 0, 10, 10, PBox({fill: 0x111111})),
			frame("b", 0, 0, 10, 10, PBox({fill: 0x222222}))
		], atlas);
		Assert.equals(0x111111, out[0].fill);
		Assert.equals(0x222222, out[1].fill);
	}
}
