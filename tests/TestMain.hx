import utest.UTest;

class TestMain {
	static function main() {
		UTest.run([
			new SmokeTest(),
			new ir.ParseTest(),
			new layout.ExpandTest(),
			new layout.LayoutTest(),
			new layout.LedgerLayoutTest()
		]);
	}
}
