import kernel.emit.target.Html;
import kernel.emit.target.Svelte;
import kernel.ir.Parse;

/**
	Writes every fixture out as source. A build tool, not kernel code — it lives
	outside `src/` precisely because it touches the filesystem, which nothing
	under `src/kernel/` is allowed to do.

	Runs on the interp target only; the emitters themselves are proven on all
	three by the suite.
**/
class Emit {
	static final APPS = ["ledger", "ledger-editorial", "todo", "instagram"];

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
			Sys.println('$app → $dir/index.html, $dir/App.svelte');
		}
	}
}
