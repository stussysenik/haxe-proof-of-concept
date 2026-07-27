package platform.web;

import kernel.layout.Chrome;
import kernel.layout.Types;

/**
	One instanced quad. This typedef *is* the vertex attribute layout — there is
	no other draw path. A box is a rounded-rect SDF; a glyph is the same quad
	sampled through the MSDF atlas.
**/
typedef Instance = {
	final x:Float;
	final y:Float;
	final w:Float;
	final h:Float;
	final radius:Float;
	final border:Float;
	final fill:Int;
	final borderColor:Int;
	final alpha:Float;
	final u:Float;
	final v:Float;
	final uw:Float;
	final vh:Float;
	final kind:Int;
}

/**
	`Array<ResolvedFrame> → Array<Instance>`: the entire renderer, minus the GL
	calls. Pure, total and deterministic, so the interesting half of M3 is
	proven by unit tests on three targets and the browser only has to show that
	the buffer arrives.

	Colours here are this renderer's taste. The kernel has none — the IR carries
	no styling for interactive leaves, so the viewport supplies their chrome.
**/
class Scene {
	public static inline final KIND_BOX = 0;
	public static inline final KIND_GLYPH = 1;

	/** x y w h radius border | fill rgba | border rgba | u v uw vh | kind **/
	public static inline final STRIDE = 19;

	public static inline final BUTTON_FILL = 0x1F6FEB;
	public static inline final BUTTON_LABEL = 0xFFFFFF;
	public static inline final BUTTON_RADIUS = 6.0;

	public static inline final INPUT_FILL = 0xFFFFFF;
	public static inline final INPUT_BORDER = 0xC9D1D9;
	public static inline final INPUT_TEXT = 0x24292F;
	public static inline final INPUT_PLACEHOLDER = 0x8B949E;
	public static inline final INPUT_RADIUS = 6.0;
	public static inline final INPUT_BORDER_WIDTH = 1.0;
	public static inline final INPUT_PAD_X = 10.0;

	public static function build(frames:Array<ResolvedFrame>, atlas:Atlas):Array<Instance> {
		final out:Array<Instance> = [];
		for (f in frames) {
			switch f.paint {
				case PBox(style):
					final fill = style.fill;
					final bw = style.borderWidth == null ? 0.0 : style.borderWidth;
					if (fill == null && bw <= 0)
						continue; // an invisible container is not a draw call
					box(out, f, fill == null ? 0 : fill, num(style.cornerRadius), bw, style.borderColor == null ? 0 : style.borderColor);

				case PText(text, size, weight, color):
					line(out, atlas, text, f.x, f.y + atlas.ascender() * size, size, color, f.opacity);

				case PButton(label, _):
					box(out, f, BUTTON_FILL, BUTTON_RADIUS, 0, 0);
					final w = width(atlas, label) * Chrome.BUTTON_TEXT_SIZE;
					line(out, atlas, label, f.x + (f.w - w) / 2, baseline(atlas, f, Chrome.BUTTON_TEXT_SIZE), Chrome.BUTTON_TEXT_SIZE,
						BUTTON_LABEL, f.opacity);

				case PInput(value, placeholder, _):
					box(out, f, INPUT_FILL, INPUT_RADIUS, INPUT_BORDER_WIDTH, INPUT_BORDER);
					final shown = value == "" ? placeholder : value;
					line(out, atlas, shown, f.x + INPUT_PAD_X, baseline(atlas, f, Chrome.INPUT_TEXT_SIZE), Chrome.INPUT_TEXT_SIZE,
						value == "" ? INPUT_PLACEHOLDER : INPUT_TEXT, f.opacity);
			}
		}
		return out;
	}

	/** Flat float buffer, ready for `bufferData`. Colours unpack to RGBA. **/
	public static function pack(instances:Array<Instance>):Array<Float> {
		final out:Array<Float> = [];
		for (i in instances) {
			out.push(i.x);
			out.push(i.y);
			out.push(i.w);
			out.push(i.h);
			out.push(i.radius);
			out.push(i.border);
			rgba(out, i.fill, i.alpha);
			rgba(out, i.borderColor, i.alpha);
			out.push(i.u);
			out.push(i.v);
			out.push(i.uw);
			out.push(i.vh);
			out.push(i.kind);
		}
		return out;
	}

	// ── emission ──────────────────────────────────────────────────────────

	static inline function box(out:Array<Instance>, f:ResolvedFrame, fill:Int, radius:Float, border:Float, borderColor:Int):Void {
		out.push({
			x: f.x, y: f.y, w: f.w, h: f.h,
			radius: radius, border: border,
			fill: fill, borderColor: borderColor, alpha: f.opacity,
			u: 0, v: 0, uw: 0, vh: 0, kind: KIND_BOX
		});
	}

	/** Single line, left to right from `x`, sitting on `baseline`. **/
	static function line(out:Array<Instance>, atlas:Atlas, text:String, x:Float, baseline:Float, size:Float, color:Int, alpha:Float):Void {
		var pen = x;
		for (i in 0...text.length) {
			final g = atlas.glyph(text.charCodeAt(i));
			if (g == null)
				continue;
			if (g.w > 0 && g.h > 0)
				out.push({
					x: pen + g.x * size, y: baseline + g.y * size, w: g.w * size, h: g.h * size,
					radius: 0, border: 0,
					fill: color, borderColor: 0, alpha: alpha,
					u: g.u, v: g.v, uw: g.uw, vh: g.vh, kind: KIND_GLYPH
				});
			pen += g.advance * size;
		}
	}

	/** Baseline of a single line centred in the frame's box. **/
	static inline function baseline(atlas:Atlas, f:ResolvedFrame, size:Float):Float {
		return f.y + (f.h - atlas.lineHeight() * size) / 2 + atlas.ascender() * size;
	}

	static function width(atlas:Atlas, text:String):Float {
		var em = 0.0;
		for (i in 0...text.length) {
			final g = atlas.glyph(text.charCodeAt(i));
			if (g != null)
				em += g.advance;
		}
		return em;
	}

	static inline function rgba(out:Array<Float>, color:Int, alpha:Float):Void {
		out.push(((color >> 16) & 0xFF) / 255);
		out.push(((color >> 8) & 0xFF) / 255);
		out.push((color & 0xFF) / 255);
		out.push(alpha);
	}

	static inline function num(v:Null<Float>):Float {
		return v == null ? 0 : v;
	}
}
