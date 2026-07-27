import utest.UTest;

class TestMain {
	static function main() {
		UTest.run([
			new SmokeTest(),
			new ir.ParseTest()
		]);
	}
}
