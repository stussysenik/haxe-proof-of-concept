import kernel.App;
import kernel.emit.target.Html;
import kernel.emit.target.Svelte;
import kernel.ir.Parse;
import kernel.ir.Types.Doc;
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
		for (app in APPS) {
			final src = sys.io.File.getContent('fixtures/$app.ir.json');
			final doc = switch Parse.parse(src) {
				case POk(d): d;
				case PErr(path, reason):
					Sys.stderr().writeString('$app: parse failed at $path — $reason\n');
					Sys.exit(1);
					return;
			}

			final dir = 'dist/$app';
			sys.FileSystem.createDirectory(dir);
			sys.io.File.saveContent('$dir/index.html', Html.emit(doc));
			sys.io.File.saveContent('$dir/App.svelte', Svelte.emit(doc));
			sys.io.File.saveContent('$dir/frames.json', frames(doc));
			Sys.println('$app → $dir/index.html, $dir/App.svelte, $dir/frames.json');
		}
	}

	/**
		What the solver says the document resolves to. The fidelity gate diffs the
		browser's own boxes against this, by instance id — which only works
		because the emitters reproduce the kernel's `items[0]/…` namespacing.
	**/
	static function frames(doc:Doc):String {
		final measurer = new AtlasMeasurer(BmfAtlas.parse(sys.io.File.getContent("web/atlas/inter.json")));
		final out = [
			for (f in App.frames(doc, App.initial(doc), VIEWPORT, measurer))
				{id: f.id, x: f.x, y: f.y, w: f.w, h: f.h, kind: kind(f.paint)}
		];
		return haxe.Json.stringify({viewport: VIEWPORT, frames: out}, null, "\t");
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
