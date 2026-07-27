package kernel.input;

/**
	An `each` instance id carries its own coordinates: `rows[0]/row.delete`
	came from record 0. Reading them back off the id is what keeps
	`ResolvedFrame` the input layer's only input — no side table, no pointer
	into the IR.
**/
class Intents {
	/** Instance indices, outermost first. `[]` for a static node. **/
	public static function pathOf(instanceId:String):Array<Int> {
		final out = [];
		var i = 0;
		while (i < instanceId.length) {
			if (instanceId.charAt(i) == "[") {
				final close = instanceId.indexOf("]", i);
				if (close < 0)
					break;
				final n = Std.parseInt(instanceId.substring(i + 1, close));
				if (n != null)
					out.push(n);
				i = close + 1;
			} else {
				i++;
			}
		}
		return out;
	}
}
