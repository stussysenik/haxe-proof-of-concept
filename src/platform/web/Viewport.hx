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
import kernel.state.Paths;
import kernel.state.Store;
import kernel.studio.Compose;
import kernel.studio.Session;
import kernel.theme.Theme;
import kernel.author.Edits;

/**
	The browser's whole job: size a canvas, turn pointers and keys into the
	kernel's two events, and hand `Scene`'s buffer to `Gl`.

	It decides nothing. Every question of *what* happens on a tap was already
	answered by the document and the op vocabulary; this file only reports
	where the finger landed.

	There is one loop and it runs a `Session`. A plain app is a session with one
	pose, and the studio is a session with three — so the studio is not a second
	code path here, it is the same one holding more documents.
**/
class Viewport {
	static inline final BACKGROUND = 0x000000;

	/** The chrome's hole, and the prefix a document placed in it answers to. **/
	static inline final HOLE = "studio.stage.hole";
	static inline final INSIDE = "app";

	final canvas:CanvasElement;
	final gl:Gl;
	final atlas:BmfAtlas;
	final measurer:kernel.layout.Measurer;

	var session:Session;

	/** The document open *inside* the chrome, when there is one. **/
	var inside:Null<Store> = null;

	/** Which template `inside` was loaded from, so the state can ask for another. **/
	var openedId = "";

	var frames:Array<ResolvedFrame> = [];
	var focus:Null<String> = null;
	var queued = false;
	var clock = 0.0;

	/** The document the side panel is currently showing, so it is written once per change. **/
	var published:Null<Doc> = null;

	/** The author-time surface. Off until asked for: the canvas runs the app first. **/
	final author = new Author();

	/**
		`?app=<name>` picks a document off the demo ladder, and `?app=studio` picks
		the tool itself. Every one of them is a compiled-in fixture and none of them
		is known to the kernel — swapping apps is a different string, not a
		different build.
	**/
	static final LADDER = ["instagram", "ledger", "todo", "studio"];

	/** The templates the library can open. Names, not documents: a document is loaded when asked for. **/
	static final TEMPLATES = ["ledger", "ledger-editorial", "todo", "instagram", "trello", "invoices"];

	static final POSES = ["library", "demo", "editor"];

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
				live.session = Session.single(doc);
				live.inside = null;
				live.openedId = "";
				live.invalidate();
				live.publish();
				"ok";
			case PErr(path, reason): '$path — $reason';
		}
	}

	/**
		What the canvas currently resolves to, by id. The same artefact `dist/`
		ships as `frames.json`, read live: geometry is an *output* of the document,
		so publishing it costs nothing and it is the only way a scripted gate can
		ask "did those ids survive the transition?" without looking at pixels.
	**/
	static function probe():Dynamic {
		return {
			pose: live.session.pose,
			morphing: live.session.morphing,
			frames: [for (f in live.frames) {id: f.id, x: f.x, y: f.y, w: f.w, h: f.h}]
		};
	}

	static function parsed(resource:String, ?theme:Theme):Doc {
		return switch Parse.parse(haxe.Resource.getString(resource), theme) {
			case POk(d): d;
			case PErr(path, reason): throw 'document $resource rejected at $path: $reason';
		}
	}

	/** The studio: three poses against one theme, entered at the library. **/
	static function studio():Session {
		final theme = switch Themes.parse(haxe.Resource.getString("theme-studio")) {
			case TOk(t): t;
			case TErr(path, reason): throw 'the studio theme was rejected at $path: $reason';
		};
		final poses = new Map<String, Doc>();
		for (p in POSES)
			poses.set(p, parsed('studio-$p', theme));
		return Session.of(poses, "library");
	}

	static function main() {
		final canvas:CanvasElement = cast Browser.document.getElementById("canvas");
		final want = requested();
		final session = want == "studio" ? studio() : Session.single(parsed(want));
		final atlas = BmfAtlas.parse(haxe.Resource.getString("atlas-inter"));

		final image = Browser.document.createImageElement();
		image.addEventListener("load", () -> {
			live = new Viewport(canvas, session, atlas, image);
			untyped Browser.window.kernel = {open: open, frames: probe};
		});
		image.addEventListener("error", () -> throw "atlas texture failed to load");
		image.src = "atlas/inter.png";
	}

	function new(canvas:CanvasElement, session:Session, atlas:BmfAtlas, image:js.html.ImageElement) {
		this.canvas = canvas;
		this.atlas = atlas;
		this.measurer = new AtlasMeasurer(atlas);
		this.session = session;

		gl = Gl.attach(canvas);
		gl.texture(image);

		Browser.window.addEventListener("resize", () -> resize());
		canvas.addEventListener("pointerdown", (e:PointerEvent) -> pointer(e));
		canvas.addEventListener("pointermove", (e:PointerEvent) -> hover(e));
		canvas.addEventListener("pointerup", (e:PointerEvent) -> drop(e));
		Browser.window.addEventListener("keydown", (e:KeyboardEvent) -> key(e));

		follow();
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
		Browser.window.requestAnimationFrame(now -> {
			queued = false;
			tick(now);
			render();
		});
	}

	/**
		A transition is the only thing on this canvas that owns time. Advancing it
		by the real elapsed interval — rather than a fixed step per frame — is what
		makes `Session.DURATION` a duration in seconds instead of a frame count.
	**/
	function tick(now:Float):Void {
		if (!session.morphing) {
			clock = now;
			return;
		}
		final dt = clock == 0 ? 0 : (now - clock) / 1000;
		clock = now;
		session = session.advance(dt);
		invalidate();
	}

	function render():Void {
		final vp = viewport();
		frames = session.frames(vp, measurer);

		// Two documents, one frame. The chrome leaves a hole; the document being
		// worked on is solved at the size of that hole and moved into it. Nothing
		// floats over anything — there is one array, one buffer, one draw.
		final box = inside == null ? null : Compose.hole(frames, HOLE);
		if (box != null)
			frames = Compose.into(frames, HOLE, App.frames(inside.doc, inside.state, Compose.within(box), measurer), INSIDE);

		// Which document the panel is showing follows from what is on screen, and
		// that is only known once the frames are solved. Writing it here — on
		// change, not per frame — is what keeps the panel honest during a
		// transition without emitting source sixty times a second.
		if (edited() != published)
			publish();

		final instances = Scene.build(frames, atlas);
		for (i in author.overlay(edited(), authored()))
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

	/**
		The document an author-time gesture writes to: the one open inside the
		chrome when there is one, otherwise the live document itself. A drag has to
		mean *one* document or the edit vocabulary has nothing to address.
	**/
	function edited():Doc {
		return placed() ? inside.doc : session.store.doc;
	}

	/**
		Is the opened document actually on screen? The library pose leaves no hole,
		so a template can be *chosen* without being placed — and until it is placed,
		the document under the cursor is the chrome's. Asking the frames rather than
		tracking a flag keeps that answer true by construction.
	**/
	function placed():Bool {
		return inside != null && Compose.hole(frames, HOLE) != null;
	}

	/** That document's own frames, in its own coordinates. **/
	function authored():Array<ResolvedFrame> {
		if (!placed())
			return frames;
		final out = [];
		for (f in frames) {
			final id = Compose.inner(INSIDE, f.id);
			if (id != null)
				out.push({id: id, x: f.x - origin().x, y: f.y - origin().y, w: f.w, h: f.h, z: f.z, paint: f.paint, opacity: f.opacity});
		}
		return out;
	}

	/** Where the hole starts, so a pointer can be handed to the document inside it. **/
	function origin():{x:Float, y:Float} {
		final box = Compose.hole(frames, HOLE);
		return box == null ? {x: 0.0, y: 0.0} : {x: box.x, y: box.y};
	}

	/**
		The state names a template; the canvas loads it. This is the library's
		`loadAt` reaching the hole, and it goes through the same parser the shell
		does — a template that would not load as an app is a broken template.
	**/
	function follow():Void {
		final want = Paths.get(session.store.state, "opened.id");
		final id = Std.isOfType(want, String) ? (want : String) : "";
		if (id == openedId || TEMPLATES.indexOf(id) < 0)
			return;
		openedId = id;
		inside = Store.of(parsed(id));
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
			final o = placed() ? origin() : {x: 0.0, y: 0.0};
			author.press(edited(), authored(), px - o.x, py - o.y);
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
		final o = placed() ? origin() : {x: 0.0, y: 0.0};
		author.move(authored(), e.clientX - box.left - o.x, e.clientY - box.top - o.y);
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
		final edit = author.release(edited(), authored());
		if (edit == null) {
			invalidate();
			return;
		}
		switch Edits.apply(edited(), edit) {
			case EOk(next):
				if (placed())
					inside = inside.withDoc(next);
				else
					session = session.withDoc(next);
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
		published = edited();
		show("ir", kernel.ir.Write.write(edited()));
		show("html", kernel.emit.target.Html.emit(edited()));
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
			if (placed())
				inside = inside.undo();
			else
				session = session.undo();
			follow();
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

	/**
		One event, routed by the id it landed on. A tap inside the hole belongs to
		the document in the hole; everything else is the chrome's. The prefix is the
		whole of the routing rule, which is what composing by id buys.
	**/
	function dispatch(event:Event):Void {
		final target = switch event {
			case Tap(id), TextInput(id, _): Compose.inner(INSIDE, id);
		};
		if (target != null && inside != null) {
			inside = inside.dispatch(switch event {
				case Tap(_): Tap(target);
				case TextInput(_, text): TextInput(target, text);
			});
			invalidate();
			return;
		}
		session = session.dispatch(event);
		follow();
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
