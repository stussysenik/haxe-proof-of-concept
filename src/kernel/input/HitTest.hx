package kernel.input;

import kernel.layout.Types;

/**
	Point in, instance id out. The resolved frame array is the only input —
	the hit-tester never sees the IR, which is what will later let the same
	code invert a canvas click back into a constraint edit.
**/
class HitTest {
	/** Topmost frame containing the point, or null. **/
	public static function topmost(frames:Array<ResolvedFrame>, x:Float, y:Float):Null<ResolvedFrame> {
		return scan(frames, x, y, _ -> true);
	}

	/** Topmost *interactive* frame containing the point, or null. **/
	public static function interactive(frames:Array<ResolvedFrame>, x:Float, y:Float):Null<ResolvedFrame> {
		return scan(frames, x, y, f -> switch f.paint {
			case PButton(_, _), PInput(_, _, _): true;
			case _: false;
		});
	}

	/** Painter's order runs forward, so hit order runs backward. **/
	static function scan(frames:Array<ResolvedFrame>, x:Float, y:Float, keep:ResolvedFrame->Bool):Null<ResolvedFrame> {
		var i = frames.length;
		while (i-- > 0) {
			final f = frames[i];
			if (x >= f.x && x < f.x + f.w && y >= f.y && y < f.y + f.h && keep(f))
				return f;
		}
		return null;
	}
}
