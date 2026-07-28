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
import kernel.author.Edits;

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

	/** The author-time surface. Off until asked for: the canvas runs the app first. **/
	final author = new Author();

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

	/**
		The running canvas, and the one way in. A shell — the macOS window, a
		template list, a generator — hands it a document as a string and gets the
		parser's own verdict back; there is no second entry point and no build
		step between a template and a running app. `POk` means the canvas is now
		that app; `PErr` comes back as the same `(path, reason)` a fixture would
		fail with, because it is the same parser.
	**/
	static var live:Viewport;

	static function open(json:String):String {
		return switch Parse.parse(json) {
			case POk(doc):
				live.store = Store.of(doc);
				live.invalidate();
				live.publish();
				"ok";
			case PErr(path, reason): '$path — $reason';
		}
	}

	static function main() {
		final canvas:CanvasElement = cast Browser.document.getElementById("canvas");
		final doc = switch Parse.parse(haxe.Resource.getString(requested())) {
			case POk(d): d;
			case PErr(path, reason): throw 'document rejected at $path: $reason';
		};
		final atlas = BmfAtlas.parse(haxe.Resource.getString("atlas-inter"));

		final image = Browser.document.createImageElement();
		image.addEventListener("load", () -> {
			live = new Viewport(canvas, doc, atlas, image);
			untyped Browser.window.kernel = {open: open};
		});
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
		canvas.addEventListener("pointermove", (e:PointerEvent) -> hover(e));
		canvas.addEventListener("pointerup", (e:PointerEvent) -> drop(e));
		Browser.window.addEventListener("keydown", (e:KeyboardEvent) -> key(e));

		resize();
		publish();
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
		final instances = Scene.build(frames, atlas);
		for (i in author.overlay(store.doc, frames))
			instances.push(i);
		gl.draw(Scene.pack(instances), vp.w, vp.h, BACKGROUND);

		// The third artefact: what the document resolves to at this size. It is
		// published for the same reason `dist/` ships `frames.json` beside the
		// page — geometry is an output of the document, and showing it is how you
		// see that the drag moved a node rather than a rectangle.
		if (author.editing)
			show("frames", haxe.Json.stringify({
				viewport: vp,
				frames: [for (f in frames) {id: f.id, x: f.x, y: f.y, w: f.w, h: f.h}]
			}, null, "\t"));
	}

	// ── events are intents ────────────────────────────────────────────────

	function pointer(e:PointerEvent):Void {
		final box = canvas.getBoundingClientRect();
		final px = e.clientX - box.left;
		final py = e.clientY - box.top;

		// In author mode a press grabs geometry rather than firing an intent.
		// The two never overlap: you are either using the app or editing it, and
		// a canvas that guessed between them would misfire on every other click.
		if (author.editing) {
			canvas.setPointerCapture(e.pointerId);
			author.press(store.doc, frames, px, py);
			invalidate();
			return;
		}

		final hit = HitTest.interactive(frames, px, py);

		focus = hit == null ? null : switch hit.paint {
			case PInput(_, _, _): hit.id;
			case _: null;
		};

		if (hit != null)
			dispatch(Tap(hit.id));
		else
			invalidate();
	}

	function hover(e:PointerEvent):Void {
		if (!author.editing)
			return;
		final box = canvas.getBoundingClientRect();
		author.move(frames, e.clientX - box.left, e.clientY - box.top);
		invalidate();
	}

	/**
		Where the loop closes: pixels became an edit, the edit becomes a document,
		and the document is re-solved and re-drawn. The state rides through
		untouched — the app you were using is the app you just rearranged.
	**/
	function drop(e:PointerEvent):Void {
		if (!author.editing || !author.holding)
			return;
		final edit = author.release(store.doc, frames);
		if (edit == null) {
			invalidate();
			return;
		}
		switch Edits.apply(store.doc, edit) {
			case EOk(next):
				store = store.withDoc(next);
				publish();
			case EErr(reason):
				Browser.console.warn('edit refused: $reason');
		}
		invalidate();
	}

	/**
		The document, and what it emits, beside the canvas. This is the claim the
		demo has to make visible: the drag did not produce a picture of an app, it
		produced a document — one that re-opens, re-solves and re-emits. The page
		is emitted without a face here; the panel is for reading, and the inlined
		font that makes `dist/` self-measuring would be several screens of base64.
	**/
	function publish():Void {
		show("ir", kernel.ir.Write.write(store.doc));
		show("html", kernel.emit.target.Html.emit(store.doc));
	}

	static function show(id:String, text:String):Void {
		final el = Browser.document.getElementById(id);
		if (el != null)
			el.textContent = text;
	}

	/**
		An input has no cursor and no selection in v0, so typing is append and
		backspace is truncate. Both go through the same event the kernel
		already understands — the viewport never edits state itself.
	**/
	function key(e:KeyboardEvent):Void {
		if (e.key == "e" && (e.metaKey || e.ctrlKey)) {
			e.preventDefault();
			author.toggle();
			final body = Browser.document.body;
			if (author.editing)
				body.classList.add("editing");
			else
				body.classList.remove("editing");
			// The panel takes width from the canvas, so the document re-solves at
			// the smaller viewport — resize, not just redraw.
			resize();
			return;
		}
		if ((e.key == "z") && (e.metaKey || e.ctrlKey)) {
			e.preventDefault();
			store = store.undo();
			publish();
			invalidate();
			return;
		}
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
