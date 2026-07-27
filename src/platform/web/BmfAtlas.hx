package platform.web;

import platform.web.Atlas.Glyph;

/**
	The prebaked MSDF atlas, read straight from the generator's BMFont JSON.

	The file is committed verbatim rather than transformed offline, so the only
	code that can drift is this class — and it is pure, so it is unit-tested on
	interp alongside the solver. Everything it exposes is normalised to **em**,
	which is what makes `Atlas` a font-agnostic interface instead of a leak of
	one particular bake.
**/
class BmfAtlas implements Atlas {
	/** Texture page dimensions, in pixels — the GL upload needs them. **/
	public final pageWidth:Int;

	public final pageHeight:Int;

	/** SDF spread in texels at bake size; the shader needs it to pick a slope. **/
	public final distanceRange:Float;

	/** Pixels per em at bake time. **/
	public final size:Float;

	final asc:Float;
	final line:Float;
	final glyphs:Map<Int, Glyph>;

	public static function parse(json:String):BmfAtlas {
		final d:Dynamic = haxe.Json.parse(json);
		final size:Float = d.info.size;
		final sw:Float = d.common.scaleW;
		final sh:Float = d.common.scaleH;
		final base:Float = d.common.base;

		final glyphs = new Map<Int, Glyph>();
		final chars:Array<Dynamic> = d.chars;
		for (c in chars)
			glyphs.set(c.id, {
				advance: c.xadvance / size,
				x: c.xoffset / size,
				// yoffset is the quad top below the line top; the baseline is `base`
				// below it, so the two subtract into a baseline-relative offset.
				y: (c.yoffset - base) / size,
				w: c.width / size,
				h: c.height / size,
				u: c.x / sw,
				v: c.y / sh,
				uw: c.width / sw,
				vh: c.height / sh
			});

		return new BmfAtlas(base / size, d.common.lineHeight / size, glyphs, Std.int(sw), Std.int(sh),
			d.distanceField == null ? 4 : d.distanceField.distanceRange, size);
	}

	function new(asc:Float, line:Float, glyphs:Map<Int, Glyph>, pw:Int, ph:Int, range:Float, size:Float) {
		this.asc = asc;
		this.line = line;
		this.glyphs = glyphs;
		this.pageWidth = pw;
		this.pageHeight = ph;
		this.distanceRange = range;
		this.size = size;
	}

	public function ascender():Float {
		return asc;
	}

	public function lineHeight():Float {
		return line;
	}

	public function glyph(code:Int):Null<Glyph> {
		return glyphs.get(code);
	}
}
