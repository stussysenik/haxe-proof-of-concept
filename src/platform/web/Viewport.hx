package platform.web;

import js.Browser;
import platform.web.Atlas.AtlasMeasurer;
import js.html.CanvasElement;
import js.html.KeyboardEvent;
import js.html.PointerEvent;
import kernel.App;
import kernel.input.HitTest;
import kernel.ir.Parse;
import kernel.ir.Types;
import kernel.layout.Types.Paint;
import kernel.layout.Types.ResolvedFrame;
import kernel.state.Store;

/**
	The browser's whole job: size a canvas, turn pointers and keys into the
	kernel's two events, and hand `Scene`'s buffer to `Gl`.

	It decides nothing. Every question of *what* happens on a tap was already
	answered by the document and the op vocabulary; this file only reports
	where the finger landed.
**/
class Viewport {
	static inline final BACKGROUND = 0x000000;

	final canvas:CanvasElement;
	final gl:Gl;
	final atlas:BmfAtlas;
	final measurer:kernel.layout.Measurer;

	var store:Store;
	var frames:Array<ResolvedFrame> = [];
	var focus:Null<String> = null;
	var queued = false;

	/**
		`?app=<name>` picks a document off the demo ladder. Every one of them is
		a compiled-in fixture and none of them is known to the kernel — swapping
		apps is a different string, not a different build.
	**/
	static final LADDER = ["instagram", "ledger", "todo"];

	static function requested():String {
		final q = Browser.location.search;
		for (name in LADDER)
			if (q.indexOf('app=$name') >= 0)
				return name;
		return LADDER[0];
	}

	static function main() {
		final canvas:CanvasElement = cast Browser.document.getElementById("canvas");
		final doc = switch Parse.parse(haxe.Resource.getString(requested())) {
			case POk(d): d;
			case PErr(path, reason): throw 'document rejected at $path: $reason';
		};
		final atlas = BmfAtlas.parse(haxe.Resource.getString("atlas-inter"));

		final image = Browser.document.createImageElement();
		image.addEventListener("load", () -> new Viewport(canvas, doc, atlas, image));
		image.addEventListener("error", () -> throw "atlas texture failed to load");
		image.src = "atlas/inter.png";
	}

	function new(canvas:CanvasElement, doc:Doc, atlas:BmfAtlas, image:js.html.ImageElement) {
		this.canvas = canvas;
		this.atlas = atlas;
		this.measurer = new AtlasMeasurer(atlas);
		this.store = Store.of(doc);

		gl = Gl.attach(canvas);
		gl.texture(image);

		Browser.window.addEventListener("resize", () -> resize());
		canvas.addEventListener("pointerdown", (e:PointerEvent) -> pointer(e));
		Browser.window.addEventListener("keydown", (e:KeyboardEvent) -> key(e));

		resize();
	}

	// ── the loop ──────────────────────────────────────────────────────────

	function viewport():kernel.layout.Types.Viewport {
		return {w: canvas.clientWidth, h: canvas.clientHeight};
	}

	function resize():Void {
		final dpr = Browser.window.devicePixelRatio;
		canvas.width = Math.round(canvas.clientWidth * dpr);
		canvas.height = Math.round(canvas.clientHeight * dpr);
		invalidate();
	}

	/** Coalesce every cause of a redraw into one frame. **/
	function invalidate():Void {
		if (queued)
			return;
		queued = true;
		Browser.window.requestAnimationFrame(_ -> {
			queued = false;
			render();
		});
	}

	function render():Void {
		final vp = viewport();
		frames = App.frames(store.doc, store.state, vp, measurer);
		gl.draw(Scene.pack(Scene.build(frames, atlas)), vp.w, vp.h, BACKGROUND);
	}

	// ── events are intents ────────────────────────────────────────────────

	function pointer(e:PointerEvent):Void {
		final box = canvas.getBoundingClientRect();
		final hit = HitTest.interactive(frames, e.clientX - box.left, e.clientY - box.top);

		focus = hit == null ? null : switch hit.paint {
			case PInput(_, _, _): hit.id;
			case _: null;
		};

		if (hit != null)
			dispatch(Tap(hit.id));
		else
			invalidate();
	}

	/**
		An input has no cursor and no selection in v0, so typing is append and
		backspace is truncate. Both go through the same event the kernel
		already understands — the viewport never edits state itself.
	**/
	function key(e:KeyboardEvent):Void {
		if (focus == null)
			return;
		final current = value(focus);
		final next = switch e.key {
			case "Backspace": current.substr(0, current.length - 1);
			case "Escape": null;
			case k if (k.length == 1 && !e.ctrlKey && !e.metaKey): current + k;
			case _: null;
		};
		if (next == null)
			return;
		e.preventDefault();
		dispatch(TextInput(focus, next));
	}

	function dispatch(event:Event):Void {
		store = store.dispatch(event);
		invalidate();
	}

	function value(id:String):String {
		for (f in frames)
			if (f.id == id)
				return switch f.paint {
					case PInput(v, _, _): v;
					case _: "";
				};
		return "";
	}
}
