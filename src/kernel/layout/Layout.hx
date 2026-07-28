package kernel.layout;

import kernel.ir.Types;
import kernel.layout.Measurer;
import kernel.layout.Types;

/**
	IR → absolute geometry. Pure, total, deterministic: the same document and
	viewport produce the same array on every target, every run. Everything
	downstream (render, hit-test, morph) consumes that array and nothing else.
**/
class Layout {
	public static function solve(doc:Doc, viewport:Viewport, measurer:Measurer):Array<ResolvedFrame> {
		final e = Expand.expand(doc);
		final out:Array<ResolvedFrame> = [];
		arrange(e.root, viewport.w >= 0 ? viewport.w : 0, viewport.h >= 0 ? viewport.h : 0, 0, 0, out, e.inputs, measurer);
		return out;
	}

	// ── arrangement ───────────────────────────────────────────────────────

	static function arrange(n:Node, w:Float, h:Float, x:Float, y:Float, out:Array<ResolvedFrame>, inputs:Map<String, String>,
			m:Measurer):Void {
		switch n {
			case Frame(id, dir, gap, pad, _, style, kids):
				emit(out, id, x, y, w, h, PBox(style));

				final ix = x + pad.left;
				final iy = y + pad.top;
				final iw = Math.max(0, w - pad.left - pad.right);
				final ih = Math.max(0, h - pad.top - pad.bottom);

				switch dir {
					case Stack:
						for (k in kids)
							arrange(k, iw, ih, ix, iy, out, inputs, m);
						return;
					case Grid(cols):
						grid(kids, cols, gap, ix, iy, iw, out, inputs, m);
						return;
					case _:
				}

				final row = dir == Row;
				// A column's children are as wide as the column — the one fact a
				// nested grid needs before it can know its own height.
				final sizes = [for (k in kids) size(k, m, row ? null : iw)];

				var used = gap * (kids.length > 1 ? kids.length - 1 : 0);
				var totalGrow = 0.0;
				for (i in 0...kids.length) {
					used += row ? sizes[i].w : sizes[i].h;
					totalGrow += num(sizingOf(kids[i]).flexGrow, 0);
				}
				final free = (row ? iw : ih) - used;
				final share = (free > 0 && totalGrow > 0) ? free / totalGrow : 0;

				var cursor = row ? ix : iy;
				for (i in 0...kids.length) {
					final main = (row ? sizes[i].w : sizes[i].h) + share * num(sizingOf(kids[i]).flexGrow, 0);
					final cross = Math.min(crossSize(kids[i], sizes[i], row, row ? ih : iw), row ? ih : iw);
					if (row)
						arrange(kids[i], main, cross, cursor, iy, out, inputs, m);
					else
						arrange(kids[i], cross, main, ix, cursor, out, inputs, m);
					cursor += main + gap;
				}

			case Rect(id, _, style):
				emit(out, id, x, y, w, h, PBox(style));

			case Text(id, content, size, weight, color):
				emit(out, id, x, y, w, h, PText(switch content {
					case Lit(s): s;
					case Bind(_): "";
				}, size, weight, color));

			case Button(id, label, action, _):
				emit(out, id, x, y, w, h, PButton(label, action));

			case Input(id, bind, placeholder, _):
				final v = inputs.get(id);
				emit(out, id, x, y, w, h, PInput(v == null ? "" : v, placeholder, bind));

			case Each(_, _, _):
			// Unreachable: expansion removed every `each` before arrangement.
		}
	}

	/**
		Row-major flow into equal columns. The cell width is arithmetic, not a
		search, which is what finally gives `aspectRatio` a definite side to
		resolve against — a square tile is `{"aspectRatio": 1}` and nothing else.
	**/
	static function grid(kids:Array<Node>, cols:Int, gap:Float, ix:Float, iy:Float, iw:Float, out:Array<ResolvedFrame>,
			inputs:Map<String, String>, m:Measurer):Void {
		final cellW = Math.max(0, (iw - gap * (cols - 1)) / cols);
		var y = iy;
		var i = 0;
		while (i < kids.length) {
			final line = kids.slice(i, i + cols);
			final heights = [for (k in line) cellHeight(k, m, cellW)];
			var lineH = 0.0;
			for (h in heights)
				if (h > lineH)
					lineH = h;
			for (c in 0...line.length)
				arrange(line[c], cellW, heights[c], ix + c * (cellW + gap), y, out, inputs, m);
			y += lineH + gap;
			i += cols;
		}
	}

	/** A cell's width is imposed; its height is still its own business. **/
	static function cellHeight(n:Node, m:Measurer, cellW:Float):Float {
		final s = sizingOf(n);
		final h = if (s.height != null) s.height else if (s.aspectRatio != null && s.aspectRatio > 0) cellW / s.aspectRatio else
			contentSize(n, m, cellW).h;
		return clamp(h, s.minHeight, s.maxHeight);
	}

	/**
		Cross-axis rule: a **container stretches** to fill its parent's cross
		axis unless it says otherwise, a **leaf keeps its content size**. That
		is what makes `flexGrow` work at any nesting depth (a row nested in a
		column is as wide as the column) while keeping text and buttons tight
		enough to hit-test.
	**/
	static function crossSize(n:Node, own:TextSize, parentIsRow:Bool, available:Float):Float {
		final s = sizingOf(n);
		final crossIsWidth = !parentIsRow;
		final definite = (crossIsWidth ? s.width : s.height) != null
			|| (s.aspectRatio != null && (crossIsWidth ? s.height : s.width) != null);

		if (definite)
			return crossIsWidth ? own.w : own.h;

		final stretched = switch n {
			case Frame(_, _, _, _, _, _, _): available;
			case _: crossIsWidth ? own.w : own.h;
		};
		return crossIsWidth ? clamp(stretched, s.minWidth, s.maxWidth) : clamp(stretched, s.minHeight, s.maxHeight);
	}

	static inline function emit(out:Array<ResolvedFrame>, id:String, x:Float, y:Float, w:Float, h:Float, paint:Paint):Void {
		out.push({id: id, x: x, y: y, w: w, h: h, z: out.length, paint: paint, opacity: 1});
	}

	// ── sizing ────────────────────────────────────────────────────────────

	/**
		The node's own size: content, overridden by `sizing`, then clamped.

		`avail` is the width the node would be given if it stretched. Exactly
		one branch reads it — a grid, whose height cannot be known without it —
		so no other geometry moves.
	**/
	static function size(n:Node, m:Measurer, ?avail:Null<Float>):TextSize {
		final c = contentSize(n, m, avail);
		final s = sizingOf(n);

		var w = num(s.width, c.w);
		var h = num(s.height, c.h);

		final ratio = s.aspectRatio;
		if (ratio != null && ratio > 0) {
			if (s.width == null && s.height != null)
				w = h * ratio;
			else if (s.height == null && s.width != null)
				h = w / ratio;
		}

		return {w: clamp(w, s.minWidth, s.maxWidth), h: clamp(h, s.minHeight, s.maxHeight)};
	}

	static function contentSize(n:Node, m:Measurer, ?avail:Null<Float>):TextSize {
		return switch n {
			case Text(_, Lit(s), size, weight, _):
				// No text is no box. A binding that resolves to "" must not
				// reserve a line the page will never draw — CSS generates no line
				// box for empty inline content, and a solver that disagrees puts
				// every sibling below it out of true by one line height.
				s == "" ? {w: 0.0, h: 0.0} : m.measure(s, size, weight);

			case Text(_, Bind(_), size, _, _):
				{w: 0, h: size * 1.2};

			case Button(_, label, _, _):
				{w: m.measure(label, Chrome.BUTTON_TEXT_SIZE, Chrome.BUTTON_TEXT_WEIGHT).w + 2 * Chrome.BUTTON_PAD_X, h: Chrome.BUTTON_HEIGHT};

			case Input(_, _, _, _):
				{w: Chrome.INPUT_WIDTH, h: Chrome.INPUT_HEIGHT};

			case Rect(_, _, _), Each(_, _, _):
				{w: 0, h: 0};

			case Frame(_, Grid(cols), gap, pad, _, _, kids):
				final inner = avail == null ? null : Math.max(0, avail - pad.left - pad.right);
				final g = gridSize(kids, cols, gap, inner, m);
				{w: g.w + pad.left + pad.right, h: g.h + pad.top + pad.bottom};

			case Frame(_, dir, gap, pad, _, _, kids):
				final childAvail = (dir == Column && avail != null) ? Math.max(0, avail - pad.left - pad.right) : null;
				var main = 0.0;
				var cross = 0.0;
				for (k in kids) {
					final s = size(k, m, childAvail);
					final km = dir == Row ? s.w : s.h;
					final kc = dir == Row ? s.h : s.w;
					if (dir == Stack) {
						main = Math.max(main, s.w);
						cross = Math.max(cross, s.h);
					} else {
						main += km;
						cross = Math.max(cross, kc);
					}
				}
				if (dir != Stack && kids.length > 1)
					main += gap * (kids.length - 1);

				final w = (dir == Row || dir == Stack) ? main : cross;
				final h = (dir == Row || dir == Stack) ? cross : main;
				{w: w + pad.left + pad.right, h: h + pad.top + pad.bottom};
		}
	}

	/**
		A grid's intrinsic size. Without a definite width there are no columns
		to speak of, so it measures as a single line — the honest degenerate
		answer for a grid placed directly inside a `row`.
	**/
	static function gridSize(kids:Array<Node>, cols:Int, gap:Float, inner:Null<Float>, m:Measurer):TextSize {
		if (inner == null) {
			var w = 0.0;
			var h = 0.0;
			for (k in kids) {
				final s = size(k, m);
				w += s.w;
				h = Math.max(h, s.h);
			}
			return {w: w + gap * (kids.length > 1 ? kids.length - 1 : 0), h: h};
		}

		final cellW = Math.max(0, (inner - gap * (cols - 1)) / cols);
		var h = 0.0;
		var i = 0;
		while (i < kids.length) {
			var lineH = 0.0;
			for (k in kids.slice(i, i + cols))
				lineH = Math.max(lineH, cellHeight(k, m, cellW));
			h += lineH;
			i += cols;
			if (i < kids.length)
				h += gap;
		}
		return {w: inner, h: h};
	}

	static function sizingOf(n:Node):Sizing {
		return switch n {
			case Frame(_, _, _, _, s, _, _), Rect(_, s, _), Button(_, _, _, s), Input(_, _, _, s): s;
			case Text(_, _, _, _, _), Each(_, _, _): cast {};
		};
	}

	/** Min wins over max when they conflict. **/
	static function clamp(v:Float, min:Null<Float>, max:Null<Float>):Float {
		var out = v;
		if (max != null && out > max)
			out = max;
		if (min != null && out < min)
			out = min;
		return out;
	}

	static inline function num(v:Null<Float>, def:Float):Float {
		return v == null ? def : v;
	}
}
