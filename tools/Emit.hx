import kernel.App;
import kernel.author.Drag;
import kernel.author.Edits;
import kernel.emit.target.Html;
import kernel.emit.target.Svelte;
import kernel.ir.Parse;
import kernel.ir.Types.Doc;
import kernel.ir.Write;
import kernel.theme.Theme;
import platform.web.Atlas.AtlasMeasurer;
import platform.web.BmfAtlas;

/**
	Writes every fixture out as source. A build tool, not kernel code — it lives
	outside `src/` precisely because it touches the filesystem, which nothing
	under `src/kernel/` is allowed to do.

	Runs on the interp target only; the emitters themselves are proven on all
	three by the suite.
**/
class Emit {
	// `trello` is not hand-authored: it was generated from one English sentence
	// by `scripts/gen.mjs` and accepted by the kernel's own parser, round trip
	// and solver. It is in this list, undistinguished from the rest, because
	// that is the claim — a generated document is a document.
	static final APPS = ["ledger", "ledger-editorial", "todo", "instagram", "trello", "invoices"];

	/**
		The viewport the fidelity gate compares at. One number in one place: the
		emitted page and the solver dump must be talking about the same box or
		the comparison is meaningless.
	**/
	static final VIEWPORT:kernel.layout.Types.Viewport = {w: 1000.0, h: 700.0};

	static function main() {
		for (app in APPS)
			write(app, load(app));

		// M8: the author-time loop, checked by the same instrument as the rest.
		// One real drag — the ledger's title dropped into the form, past the add
		// button — applied, written back out as a document, and emitted as an app
		// in its own right. The fidelity gate then asks the browser whether the
		// *edited* document lays out the way the solver says it does, which is
		// the only way to know a canvas can be trusted with the second edit.
		write(DRAGGED, drag(load("ledger"), "header.title"));

		// The other half of author-time: not *where* a node sits but *what it is
		// like*. `Move` is the structural verb; `SetGap`, `SetPadding` and
		// `Resize` are the declared-property verbs, and they are the whole of
		// what an inspector panel can offer — there is nothing else in the
		// vocabulary, because everything else about a node's box is an output.
		// A properties panel is therefore a view of this, not a new capability:
		// the same closed vocabulary the drag writes through.
		write(TUNED, tune(load("trello")));

		// `app = document × theme`, published as three apps that are one
		// document. Nothing here is a variant of the board: `fixtures/board.ir.json`
		// is written once, in roles, and each of these is what it *is* against a
		// different second document. That is the whole demo, and it needed no
		// renderer — the themes resolve before the solver ever runs.
		for (t in THEMES)
			write('board-$t', themed("board", t));

		// The application's own chrome, emitted as apps. Nothing about the studio
		// is exempt from the instrument that gates the fixtures: if the tool were
		// not a document it could not appear in this list at all, and the fact
		// that it does is the whole of `docs/STUDIO.md` rule 5.
		for (p in POSES)
			write('studio-$p', themed('studio-$p', "studio"));
	}

	static final POSES = ["library", "demo", "editor"];

	static final THEMES = ["default", "editorial", "terminal"];

	static final DRAGGED = "ledger-dragged";
	static final TUNED = "trello-tuned";

	/**
		The generated board, adjusted the way a person adjusts one: give the
		board room to breathe, pad the columns, and pin the Done column to a
		fixed width so it stops sharing the row equally. Three edits from the
		closed vocabulary, applied to a document nobody hand-wrote.
	**/
	static function tune(doc:Doc):Doc {
		return fold(doc, [
			SetGap("boardRow", 24),
			SetPadding("colTodo", {top: 12, right: 12, bottom: 12, left: 12}),
			Resize("colDone", 220, null)
		]);
	}

	static function fold(doc:Doc, edits:Array<Edit>):Doc {
		var out = doc;
		for (e in edits)
			out = switch Edits.apply(out, e) {
				case EOk(next): next;
				case EErr(reason):
					Sys.stderr().writeString('the edit $e was refused: $reason\n');
					Sys.exit(1);
					null;
			}
		return out;
	}

	/** The same loader, given the theme it is to be read against. **/
	static function themed(app:String, name:String):Doc {
		final theme = switch Themes.parse(sys.io.File.getContent('themes/$name.json')) {
			case TOk(t): t;
			case TErr(path, reason):
				Sys.stderr().writeString('theme $name: parse failed at $path — $reason\n');
				Sys.exit(1);
				null;
		}
		return switch Parse.parse(sys.io.File.getContent('fixtures/$app.ir.json'), theme) {
			case POk(d): d;
			case PErr(path, reason):
				Sys.stderr().writeString('$app × $name: parse failed at $path — $reason\n');
				Sys.exit(1);
				null;
		}
	}

	static function load(app:String):Doc {
		return switch Parse.parse(sys.io.File.getContent('fixtures/$app.ir.json')) {
			case POk(d): d;
			case PErr(path, reason):
				Sys.stderr().writeString('$app: parse failed at $path — $reason\n');
				Sys.exit(1);
				null;
		}
	}

	static function write(name:String, doc:Doc):Void {
		final dir = 'dist/$name';
		sys.FileSystem.createDirectory(dir);
		sys.io.File.saveContent('$dir/index.html', Html.emit(doc, FONT));
		sys.io.File.saveContent('$dir/App.svelte', Svelte.emit(doc));
		// The document ships beside its outputs: the format is the asset, and an
		// app you cannot re-open is a screenshot of one.
		sys.io.File.saveContent('$dir/app.ir.json', Write.write(doc));
		sys.io.File.saveContent('$dir/frames.json', frames(doc));
		Sys.println('$name → $dir/index.html, $dir/App.svelte, $dir/app.ir.json, $dir/frames.json');
	}

	/**
		The drop point is derived from the solver's own output rather than typed
		in, so this stays a real gesture over real geometry instead of a golden
		coordinate that quietly stops meaning anything when the layout changes.
	**/
	static function drag(doc:Doc, grabbed:String):Doc {
		final solved = App.frames(doc, App.initial(doc), VIEWPORT, measurer());
		final box = (id:String) -> {
			for (f in solved)
				if (f.id == id)
					return f;
			throw 'no frame "$id" was solved';
		};
		final form = box("form");
		final add = box("form.add");

		final edit = Drag.drop(doc, solved, grabbed, add.x + add.w - 1, form.y + form.h - 2);
		if (edit == null) {
			Sys.stderr().writeString('the drag on "$grabbed" resolved to nothing\n');
			Sys.exit(1);
		}
		return switch Edits.apply(doc, edit) {
			case EOk(next): next;
			case EErr(reason):
				Sys.stderr().writeString('the drag on "$grabbed" was refused: $reason\n');
				Sys.exit(1);
				null;
		}
	}

	/**
		What the solver says the document resolves to. The fidelity gate diffs the
		browser's own boxes against this, by instance id — which only works
		because the emitters reproduce the kernel's `items[0]/…` namespacing.
	**/
	static function frames(doc:Doc):String {
		final out = [
			for (f in App.frames(doc, App.initial(doc), VIEWPORT, measurer()))
				{id: f.id, x: f.x, y: f.y, w: f.w, h: f.h, kind: kind(f.paint)}
		];
		return haxe.Json.stringify({viewport: VIEWPORT, frames: out}, null, "\t");
	}

	/**
		The face the atlas was baked from, inlined so the page stays one file.
		Same font on both sides of the fidelity gate is the whole point: the
		solver measures Inter from `inter.json`, the browser must not be left
		measuring whatever the machine has instead.
	**/
	static final FONT:kernel.emit.Face = {
		uri: "data:font/woff2;base64," + haxe.crypto.Base64.encode(sys.io.File.getBytes("web/atlas/inter-ascii.woff2")),
		lineHeight: BmfAtlas.parse(sys.io.File.getContent("web/atlas/inter.json")).lineHeight()
	};

	static function measurer():AtlasMeasurer {
		return new AtlasMeasurer(BmfAtlas.parse(sys.io.File.getContent("web/atlas/inter.json")));
	}

	static function kind(p:kernel.layout.Types.Paint):String {
		return switch p {
			case PBox(_): "box";
			case PText(_, _, _, _): "text";
			case PButton(_, _): "button";
			case PInput(_, _, _): "input";
		}
	}
}
