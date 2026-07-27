import utest.UTest;

class TestMain {
	static function main() {
		UTest.run([
			new SmokeTest(),
			new ir.ParseTest(),
			new layout.ExpandTest(),
			new layout.LayoutTest(),
			new layout.LedgerLayoutTest(),
			new state.OpsTest(),
			new input.HitTestTest(),
			new AppTest(),
			new morph.MorphTest(),
			new TodoAppTest(),
			new platform.SceneTest(),
			new platform.AtlasTest()
		]);
	}
}
