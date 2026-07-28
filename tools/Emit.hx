import kernel.App;
import kernel.author.Drag;
import kernel.author.Edits;
import kernel.emit.target.Html;
import kernel.emit.target.Svelte;
import kernel.ir.Parse;
import kernel.ir.Types.Doc;
import kernel.ir.Write;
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
	static final APPS = ["ledger", "ledger-editorial", "todo", "instagram"];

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
	}

	static final DRAGGED = "ledger-dragged";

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
