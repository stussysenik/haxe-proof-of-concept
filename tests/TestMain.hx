import utest.UTest;

class TestMain {
	static function main() {
		UTest.run([
			new SmokeTest(),
			new ir.ParseTest(),
			new ir.WriteTest(),
			new ir.SpecTest(),
			new theme.ThemeTest(),
			new layout.ExpandTest(),
			new layout.LayoutTest(),
			new layout.LedgerLayoutTest(),
			new layout.GridTest(),
			new state.OpsTest(),
			new state.StoreTest(),
			new input.HitTestTest(),
			new AppTest(),
			new morph.MorphTest(),
			new TodoAppTest(),
			new InstagramAppTest(),
			new InvoicesAppTest(),
			new platform.SceneTest(),
			new platform.AtlasTest(),
			new emit.EmitTest(),
			new author.EditTest(),
			new author.DragTest(),
			new author.CanvasTest(),
			new studio.StudioTest()
		]);
	}
}
