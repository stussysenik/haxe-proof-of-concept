import utest.Assert;
import utest.Test;

class SmokeTest extends Test {
	function testCoreCompilesOnThisTarget() {
		Assert.equals("0.0.1", kernel.Kernel.VERSION);
	}
}
