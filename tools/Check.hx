import kernel.App;
import kernel.ir.Parse;
import kernel.ir.Write;
import platform.web.Atlas.AtlasMeasurer;
import platform.web.BmfAtlas;

/**
	The kernel's mouth for anything that generates a document — an agent, a
	stream, a paste. A build tool, not kernel code: it lives outside `src/`
	because it touches the filesystem and argv.

	It answers one question in the only terms a generator can act on: is this a
	real app, and if not, *where*. Three things have to be true, and they are
	each a different kind of wrong:

	  PARSE — it is a document at all. Failure is a `(path, reason)` pair, which
	  is exactly what a repair turn needs; "invalid" alone is not actionable.

	  ROUND TRIP — it survives going back to disk and coming back unchanged. A
	  document that cannot do that is a session, not a format, and an agent that
	  emits one has produced something you cannot keep editing.

	  SOLVE — it resolves to geometry. A document can be well-formed and still
	  not be an app; the solver is the first thing that finds out.

	With `--write` the canonical form is what lands on disk, so a generated
	document is byte-identical to a hand-authored one from the moment it exists.
	Nothing downstream can tell which is which — which is the whole claim.
**/
class Check {
	static function main() {
		// Via the environment rather than argv: this runs on the interp target,
		// where `haxe build/check.hxml` owns the command line and there is no
		// separator to hand arguments past it. `haxe --interp` is also the only
		// target that has both a filesystem and a sub-second start.
		final input = Sys.getEnv("CHECK_IN");
		if (input == null)
			fail("usage: CHECK_IN=<file.ir.json> [CHECK_OUT=<out.ir.json>] haxe build/check.hxml", 2);

		final doc = switch Parse.parse(sys.io.File.getContent(input)) {
			case POk(d): d;
			// Not stderr: this is the answer, not a crash. The generator reads it.
			case PErr(path, reason):
				Sys.println('$path — $reason');
				Sys.exit(1);
				return;
		}

		final canonical = Write.write(doc);
		switch Parse.parse(canonical) {
			case POk(again):
				if (Write.write(again) != canonical)
					fail("$ — writing the document twice did not agree with itself", 1);
			case PErr(path, reason):
				fail('$path — the written document no longer parses: $reason', 1);
		}

		final frames = try App.frames(doc, App.initial(doc), VIEWPORT, measurer()) catch (e:Dynamic)
			fail('$.root — the document does not solve: $e', 1);
		if (frames.length == 0)
			fail("$.root — the document solves to nothing", 1);

		final out = Sys.getEnv("CHECK_OUT");
		if (out != null)
			sys.io.File.saveContent(out, canonical);

		Sys.println('ok — ${frames.length} frames');
	}

	/** The box the whole pipeline agrees on. See tools/Emit.hx. **/
	static final VIEWPORT:kernel.layout.Types.Viewport = {w: 1000.0, h: 700.0};

	static function fail(message:String, code:Int):Dynamic {
		Sys.println(message);
		Sys.exit(code);
		return null;
	}

	static function measurer():AtlasMeasurer {
		return new AtlasMeasurer(BmfAtlas.parse(sys.io.File.getContent("web/atlas/inter.json")));
	}
}
