package kernel.emit;

import kernel.emit.Element;
import kernel.ir.Types;
import kernel.layout.Chrome;

/**
	`Doc → El`. Everything that is identical for every source target happens
	here: container direction, spacing, sizing, colour, and the intrinsic
	metrics of the interactive leaves.

	Colours for `Button`/`Input` are a *renderer's* taste — the IR deliberately
	carries none (see `docs/DECISIONS.md`). This is a renderer, so it holds its
	own small block of them, exactly as `platform.web.Scene` holds its own.
**/
class Lower {
	// Chrome taste. Metrics live in `kernel.layout.Chrome` because the solver
	// must agree with them; these colours only need to please the eye.
	static inline final BUTTON_FILL = "#2E2E3A";
	static inline final BUTTON_TEXT = "#FFFFFF";
	static inline final BUTTON_RADIUS = "6px";
	static inline final INPUT_FILL = "#0E0E12";
	static inline final INPUT_TEXT = "#EDEDF2";
	static inline final INPUT_BORDER = "1px solid #2E2E3A";

	public static function lower(doc:Doc):El {
		return node(doc.root, Flow);
	}

	static function node(n:Node, ctx:Ctx):El {
		return switch n {
			case Frame(id, dir, gap, padding, sizing, style, children):
				final kidCtx = switch dir {
					case Stack: Layered;
					case Grid(_): Celled;
					case _: Flow;
				};
				Elem("div", id, [], frameDecls(dir, gap, padding, sizing, style, ctx),
					[for (c in children) node(c, kidCtx)]);

			case Rect(id, sizing, style):
				Elem("div", id, [], box(sizing, style, ctx, false), []);

			case Text(id, content, size, weight, color):
				Elem("span", id, [], textDecls(size, weight, color, ctx), [
					switch content {
						case Lit(t): Lit(t);
						case Bind(path): Interp(path);
					}
				]);

			case Button(id, label, action, sizing):
				Elem("button", id, [On("click", action)], buttonDecls(sizing, ctx), [Lit(label)]);

			case Input(id, bind, placeholder, sizing):
				Elem("input", id, [Model(bind, placeholder)], inputDecls(sizing, ctx), []);

			case Each(id, bind, template):
				// The loop survives lowering. Unrolling it here would silently
				// degrade every framework target to static markup.
				Repeat(id, bind, "item", node(template, ctx));
		}
	}

	// -- declarations ---------------------------------------------------------

	static function frameDecls(dir:Dir, gap:Float, pad:EdgeInsets, sizing:Sizing, style:Style, ctx:Ctx):Array<Decl> {
		final ds:Array<Decl> = switch dir {
			case Row: [d("display", "flex"), d("flex-direction", "row")];
			case Column: [d("display", "flex"), d("flex-direction", "column")];
			// A stack is a one-cell grid; children all claim that cell.
			case Stack: [d("display", "grid")];
			case Grid(columns): [d("display", "grid"), d("grid-template-columns", 'repeat($columns, 1fr)')];
		}
		if (gap != 0)
			ds.push(d("gap", px(gap)));
		if (pad.top != 0 || pad.right != 0 || pad.bottom != 0 || pad.left != 0)
			ds.push(d("padding", '${px(pad.top)} ${px(pad.right)} ${px(pad.bottom)} ${px(pad.left)}'));
		for (x in box(sizing, style, ctx, true))
			ds.push(x);
		return ds;
	}

	static function textDecls(size:Float, weight:Int, color:Int, ctx:Ctx):Array<Decl> {
		final ds = [d("font-size", px(size)), d("font-weight", Std.string(weight)), d("color", hex(color))];
		place(ds, ctx, false);
		return ds;
	}

	static function buttonDecls(sizing:Sizing, ctx:Ctx):Array<Decl> {
		final ds = [
			d("padding", '0 ${px(Chrome.BUTTON_PAD_X)}'),
			d("font-size", px(Chrome.BUTTON_TEXT_SIZE)),
			d("font-weight", Std.string(Chrome.BUTTON_TEXT_WEIGHT)),
			d("background", BUTTON_FILL),
			d("color", BUTTON_TEXT),
			d("border", "none"),
			d("border-radius", BUTTON_RADIUS)
		];
		if (sizing.height == null)
			ds.push(d("height", px(Chrome.BUTTON_HEIGHT)));
		for (x in sizingDecls(sizing))
			ds.push(x);
		place(ds, ctx, false);
		return ds;
	}

	static function inputDecls(sizing:Sizing, ctx:Ctx):Array<Decl> {
		final ds = [
			d("padding", '0 ${px(Chrome.BUTTON_PAD_X)}'),
			d("font-size", px(Chrome.INPUT_TEXT_SIZE)),
			d("font-weight", Std.string(Chrome.INPUT_TEXT_WEIGHT)),
			d("background", INPUT_FILL),
			d("color", INPUT_TEXT),
			d("border", INPUT_BORDER),
			d("border-radius", BUTTON_RADIUS)
		];
		if (sizing.width == null)
			ds.push(d("width", px(Chrome.INPUT_WIDTH)));
		if (sizing.height == null)
			ds.push(d("height", px(Chrome.INPUT_HEIGHT)));
		for (x in sizingDecls(sizing))
			ds.push(x);
		place(ds, ctx, false);
		return ds;
	}

	static function box(sizing:Sizing, style:Style, ctx:Ctx, stretches:Bool):Array<Decl> {
		final ds = sizingDecls(sizing);
		if (style.fill != null)
			ds.push(d("background", hex(style.fill)));
		if (style.cornerRadius != null)
			ds.push(d("border-radius", px(style.cornerRadius)));
		// An inset shadow, not `border`. The spec files `borderWidth` under Style
		// alongside `fill`, not under Sizing — a border is paint, and paint does
		// not move geometry. The solver agrees: it never measures one. A real
		// `border` would disagree with it by exactly twice the width on every
		// content-sized box, which is what the fidelity gate caught the first
		// time a document arrived using one. `box-sizing: border-box` does not
		// save this: it only binds when a width is declared, and a card that
		// grows to its content has none. Inset shadows also clip to the corner
		// radius, so the rounded case stays right for free.
		if (style.borderWidth != null)
			ds.push(d("box-shadow", 'inset 0 0 0 ${px(style.borderWidth)} ${hex(style.borderColor == null ? 0 : style.borderColor)}'));
		place(ds, ctx, stretches);
		return ds;
	}

	static function sizingDecls(s:Sizing):Array<Decl> {
		final ds:Array<Decl> = [];
		if (s.width != null)
			ds.push(d("width", px(s.width)));
		if (s.height != null)
			ds.push(d("height", px(s.height)));
		if (s.minWidth != null)
			ds.push(d("min-width", px(s.minWidth)));
		if (s.maxWidth != null)
			ds.push(d("max-width", px(s.maxWidth)));
		if (s.minHeight != null)
			ds.push(d("min-height", px(s.minHeight)));
		if (s.maxHeight != null)
			ds.push(d("max-height", px(s.maxHeight)));
		if (s.flexGrow != null)
			ds.push(d("flex-grow", num(s.flexGrow)));
		if (s.aspectRatio != null)
			ds.push(d("aspect-ratio", num(s.aspectRatio)));
		return ds;
	}

	/**
		The child-side declarations — where the solver's rules about *other*
		people's boxes get written down.

		`flex-shrink:0`: the solver never shrinks a child that does not fit
		(overflow is visible, by decision), and CSS shrinks by default.

		`align-self:start`: the solver's cross-axis rule is that a **container
		stretches** and a **leaf keeps its own size** (`Layout.crossSize`), while
		CSS stretches every flex item alike. Without this a one-word label
		measured at 28px wide is 888px wide in the page — the same pixels drawn,
		but not the same box, and a canvas puts its handles on the box.
	**/
	static function place(ds:Array<Decl>, ctx:Ctx, stretches:Bool):Void {
		switch ctx {
			case Flow:
				ds.push(d("flex-shrink", "0"));
				if (!stretches)
					ds.push(d("align-self", "start"));
			case Celled:
			case Layered:
				ds.push(d("grid-area", "1 / 1"));
		}
	}

	// -- scalars -------------------------------------------------------------

	static inline function d(prop:String, value:String):Decl {
		return {prop: prop, value: value};
	}

	public static function px(v:Float):String {
		return num(v) + "px";
	}

	/** Whole numbers lose their `.0` so the output reads like handwriting. **/
	public static function num(v:Float):String {
		return v == Std.int(v) ? Std.string(Std.int(v)) : Std.string(v);
	}

	public static function hex(color:Int):String {
		final s = StringTools.hex(color, 6);
		return "#" + s.toUpperCase();
	}
}

/** How a node's parent arranges it — decides the child-side declarations. **/
private enum Ctx {
	Flow;
	Celled;
	Layered;
}
