package kernel.layout;

typedef TextSize = {
	final w:Float;
	final h:Float;
}

/**
	The one thing the solver cannot compute from the IR alone. Kept behind an
	interface so layout stays pure and testable: tests use `FixedMeasurer`, the
	web viewport (M3) supplies real atlas metrics, and the solver never changes.
**/
interface Measurer {
	function measure(text:String, size:Float, weight:Int):TextSize;
}

/** Monospace-ish stand-in: every glyph advances `0.6 * size`. **/
class FixedMeasurer implements Measurer {
	public function new() {}

	public function measure(text:String, size:Float, weight:Int):TextSize {
		return {w: text.length * size * 0.6, h: size * 1.2};
	}
}
