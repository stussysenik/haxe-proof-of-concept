package platform.web;

import kernel.layout.Measurer;

/**
	One glyph of a prebaked MSDF atlas. Every geometric field is in **em** so a
	glyph is size-independent: multiply by the text size to get pixels. Plane
	bounds are relative to the pen origin on the baseline, y growing downward
	like the rest of the kernel's coordinates.
**/
typedef Glyph = {
	final advance:Float;
	final x:Float;
	final y:Float;
	final w:Float;
	final h:Float;

	/** Atlas UV rect, 0..1, y-down to match the texture upload. **/
	final u:Float;
	final v:Float;
	final uw:Float;
	final vh:Float;
}

/**
	Font metrics as plain data. Kept behind an interface for the same reason
	`Measurer` is: the scene builder must stay pure and unit-testable on interp
	long before a real atlas PNG exists.
**/
interface Atlas {
	/** Baseline distance from the top of the line box, in em. **/
	function ascender():Float;

	/** Full line box height, in em. **/
	function lineHeight():Float;

	function glyph(code:Int):Null<Glyph>;
}

/**
	Monospace stand-in whose advance and line height are exactly
	`FixedMeasurer`'s, so swapping in a real atlas is the only thing that
	changes any golden geometry.
**/
class FixedAtlas implements Atlas {
	public static inline final ADVANCE = 0.6;
	public static inline final ASCENDER = 0.8;
	public static inline final LINE_HEIGHT = 1.2;

	/** Cap height: how far a drawn glyph rises above the baseline. **/
	public static inline final CAP = 0.7;

	static inline final GRID = 16;

	public function new() {}

	public function ascender():Float {
		return ASCENDER;
	}

	public function lineHeight():Float {
		return LINE_HEIGHT;
	}

	/** Space advances but draws nothing; everything else gets a grid cell. **/
	public function glyph(code:Int):Null<Glyph> {
		if (code < 32 || code > 126)
			return null;
		final cell = 1.0 / GRID;
		final drawn = code != 32;
		return {
			advance: ADVANCE,
			x: 0,
			y: drawn ? -CAP : 0,
			w: drawn ? ADVANCE : 0,
			h: drawn ? CAP : 0,
			u: (code % GRID) * cell,
			v: Math.floor(code / GRID) * cell,
			uw: cell,
			vh: cell
		};
	}
}

/** The atlas seen as the solver's `Measurer` — the whole point of that seam. **/
class AtlasMeasurer implements Measurer {
	final atlas:Atlas;

	public function new(atlas:Atlas) {
		this.atlas = atlas;
	}

	public function measure(text:String, size:Float, weight:Int):TextSize {
		var em = 0.0;
		for (i in 0...text.length) {
			final g = atlas.glyph(text.charCodeAt(i));
			if (g != null)
				em += g.advance;
		}
		return {w: em * size, h: atlas.lineHeight() * size};
	}
}
