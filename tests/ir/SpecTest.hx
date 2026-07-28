package ir;

import kernel.ir.Parse;
import utest.Assert;
import utest.Test;

/**
	`docs/IR.md` is the published format, and a spec that drifts from the parser
	is worse than no spec at all. So every JSON block in it is run through the
	real parser here, on all three targets:

	    json ir:doc          — a document that must parse
	    json ir:node         — a node, wrapped in a minimal document
	    json ir:reject $.p   — a document the parser must reject at `$.p`

	An untagged JSON block fails the suite: nothing in the spec is allowed to be
	merely plausible.
**/
class SpecTest extends Test {
	static final FENCE = "```";
	static final OPEN = "```json";

	static function blocks():Array<SpecBlock> {
		final out = [];
		final lines = haxe.Resource.getString("ir-spec").split("\n");
		var i = 0;
		while (i < lines.length) {
			final open = StringTools.rtrim(lines[i++]);
			if (!StringTools.startsWith(open, OPEN))
				continue;

			final body = [];
			while (i < lines.length && StringTools.rtrim(lines[i]) != FENCE)
				body.push(lines[i++]);
			i++;

			final tag = StringTools.trim(open.substr(OPEN.length));
			final space = tag.indexOf(" ");
			out.push({
				kind: space < 0 ? tag : tag.substr(0, space),
				arg: space < 0 ? "" : StringTools.trim(tag.substr(space + 1)),
				json: body.join("\n")
			});
		}
		return out;
	}

	function testEveryExampleInTheSpecIsReal() {
		final all = blocks();
		Assert.isTrue(all.length >= 12, 'the spec should carry its examples, found ${all.length}');

		for (b in all) {
			if (b.kind == "ir:node") {
				expectOk(Parse.parse('{"version": 0, "root": ${b.json}}'), b);
			} else if (b.kind == "ir:doc") {
				expectOk(Parse.parse(b.json), b);
			} else if (b.kind == "ir:reject") {
				switch Parse.parse(b.json) {
					case PErr(path, _): Assert.equals(b.arg, path);
					case POk(_): Assert.fail('the spec says this must be rejected, it parsed: ${b.json}');
				}
			} else {
				Assert.fail('untagged spec example: "${b.kind}${b.json}"');
			}
		}
	}

	function expectOk(result:ParseResult, b:SpecBlock) {
		switch result {
			case POk(_): Assert.pass();
			case PErr(path, reason): Assert.fail('spec example failed to parse at $path — $reason');
		}
	}
}

typedef SpecBlock = {
	final kind:String;
	final arg:String;
	final json:String;
};
