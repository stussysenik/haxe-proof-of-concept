package kernel.morph;

import kernel.ir.Types;
import kernel.layout.Types;

/**
	Two layouts of the same state, blended. This is the milestone that costs
	almost nothing to write — which is the point: because layout resolves to
	plain numbers keyed by stable ids, morphing is arithmetic, not a feature.

	Frames in both documents interpolate. Frames only in the source fade out;
	frames only in the target fade in. Nothing here knows what an app is.
**/
class Morph {
	public static function at(a:Array<ResolvedFrame>, b:Array<ResolvedFrame>, t:Float):Array<ResolvedFrame> {
		if (t <= 0)
			return a;
		if (t >= 1)
			return b;

		final k = Ease.spring(t);
		final from = index(a);
		final to = index(b);
		final out:Array<ResolvedFrame> = [];

		// Leaving frames paint underneath what is arriving.
		for (f in a)
			if (!to.exists(f.id))
				out.push(with(f, f.x, f.y, f.w, f.h, f.paint, (1 - k) * f.opacity, out.length));

		for (f in b) {
			final prev = from.get(f.id);
			if (prev == null)
				out.push(with(f, f.x, f.y, f.w, f.h, f.paint, k * f.opacity, out.length));
			else
				out.push(with(f, lerp(prev.x, f.x, k), lerp(prev.y, f.y, k), lerp(prev.w, f.w, k), lerp(prev.h, f.h, k),
					paint(prev.paint, f.paint, k), lerp(prev.opacity, f.opacity, k), out.length));
		}
		return out;
	}

	/** Colour and radius interpolate; text and actions snap to the target. **/
	static function paint(a:Paint, b:Paint, k:Float):Paint {
		return switch [a, b] {
			case [PBox(sa), PBox(sb)]:
				final out:Dynamic = {};
				if (sa.fill != null && sb.fill != null)
					Reflect.setField(out, "fill", color(sa.fill, sb.fill, k));
				else if (sb.fill != null)
					Reflect.setField(out, "fill", sb.fill);
				if (sa.borderColor != null && sb.borderColor != null)
					Reflect.setField(out, "borderColor", color(sa.borderColor, sb.borderColor, k));
				else if (sb.borderColor != null)
					Reflect.setField(out, "borderColor", sb.borderColor);
				if (sb.cornerRadius != null)
					Reflect.setField(out, "cornerRadius", lerp(sa.cornerRadius == null ? 0 : sa.cornerRadius, sb.cornerRadius, k));
				if (sb.borderWidth != null)
					Reflect.setField(out, "borderWidth", lerp(sa.borderWidth == null ? 0 : sa.borderWidth, sb.borderWidth, k));
				PBox(cast out);

			case [PText(_, sa, _, ca), PText(text, sb, weight, cb)]:
				PText(text, lerp(sa, sb, k), weight, color(ca, cb, k));

			case [_, target]:
				target;
		}
	}

	public static function color(a:Int, b:Int, k:Float):Int {
		final r = Math.round(lerp((a >> 16) & 0xFF, (b >> 16) & 0xFF, k));
		final g = Math.round(lerp((a >> 8) & 0xFF, (b >> 8) & 0xFF, k));
		final bl = Math.round(lerp(a & 0xFF, b & 0xFF, k));
		return (r << 16) | (g << 8) | bl;
	}

	static inline function lerp(a:Float, b:Float, k:Float):Float {
		return a + (b - a) * k;
	}

	static inline function with(f:ResolvedFrame, x:Float, y:Float, w:Float, h:Float, paint:Paint, opacity:Float, z:Int):ResolvedFrame {
		return {id: f.id, x: x, y: y, w: w, h: h, z: z, paint: paint, opacity: opacity};
	}

	static function index(fs:Array<ResolvedFrame>):Map<String, ResolvedFrame> {
		final m = new Map<String, ResolvedFrame>();
		for (f in fs)
			m.set(f.id, f);
		return m;
	}
}
