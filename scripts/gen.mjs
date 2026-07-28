// Describe an app → get a document. The third of the frozen sentence that the
// kernel did not have.
//
// The design is one idea: **the spec is the prompt.** `docs/IR.md` is already
// executable — every JSON block in it is run through the real parser by
// `tests/ir/SpecTest.hx` on all three targets — and it is handed to the model
// verbatim as its system prompt. So the thing the agent is told and the thing
// the kernel enforces cannot drift apart: they are the same file, and the suite
// fails if it stops being true.
//
// The model is not trusted, and does not need to be. `tools/Check.hx` is the
// referee: the real parser, the real round trip, the real solver. When it
// refuses it says *where* — `$.root.children[2].sizing.width — …` — and that
// pathed error is handed straight back as the repair turn.
//
// This is why the generator is ~150 lines and not a constrained decoder — but
// not for the reason first written here. That comment claimed recursion is
// inexpressible under a constrained grammar, and it is not: a frame containing
// frames is a textbook CFG, and CFG-based decoders execute exactly that. What is
// true is narrower, and the better argument is a different one entirely
// (`docs/RESEARCH.md` §1): JSON-*Schema* mode is depth-capped and `$ref`-fragile,
// and masked decoding has a *measured* quality cost — per-token masking distorts
// the distribution, so output is grammatical and less likely (Park et al.,
// NeurIPS 2024), and reasoning declines as format restriction tightens (Tam et
// al., EMNLP 2024). Validate-and-repair keeps the model's own distribution and
// spends a pathed refusal instead. The literature credits precisely that — the
// external verifier, not the loop around it (Olausson et al., ICLR 2024).
//
// Nothing here is in the gate's path. The network is not a test dependency:
// what ships is the *generated document*, committed as a fixture, and the gate
// replays it deterministically like any hand-authored app. Run this to make a
// new one; run `verify.sh` to prove the one you made is real.
import { spawnSync } from "node:child_process";
import { readFileSync, writeFileSync, existsSync, mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const ROOT = new URL("..", import.meta.url).pathname;
// Overridable so the repair/resample loop can be driven against a stub instead
// of a paid endpoint — the control flow is the part with bugs in it, and it is
// the part a network makes untestable.
const URL_CHAT = process.env.CEREBRAS_URL ?? "https://api.cerebras.ai/v1/chat/completions";
const MODEL = process.env.CEREBRAS_MODEL ?? "gpt-oss-120b";
// Two repairs on a transcript, then throw the transcript away and ask again.
// The old `ATTEMPTS = 5` was folklore: no source shows five productive rounds on
// one conversation, and once cost is counted the gains from repeated self-repair
// are modest and sometimes absent (Olausson et al., ICLR 2024) — while an
// independent sample is not carrying the earlier wrong document in its context.
// Same call budget, spent where the evidence points. See `docs/RESEARCH.md` §1c.
const REPAIRS = 2;
const SAMPLES = 2;

// The spec, verbatim. Not a summary of it — a summary is a second source of
// truth about the format, and the second source is always the one that rots.
const SPEC = readFileSync(join(ROOT, "docs/IR.md"), "utf8");

const SYSTEM = `You write documents in the IR described below. The description is the
authoritative specification: it is executable, and every example in it is run through the
real parser.

${SPEC}

Rules for your output:
- Emit ONE JSON object: the document. No prose, no markdown fence, no commentary.
- "version" is 0.
- Every id is unique across the whole document.
- Use only the six node types and only the seven ops in the vocabulary. There is no seventh
  type and no expression language. If the app seems to need one, express it with state and
  the ops that exist.
- There is no "x" or "y". Position is the solver's output. Lay things out with frames, gap,
  padding, flexGrow and grid columns.
- Put real sample data in "state" so the app has something to show — 3 or 4 items is plenty.
- Give buttons actions that actually do something to that state.`;

function key() {
	if (process.env.CEREBRAS_API_KEY) return process.env.CEREBRAS_API_KEY;
	const local = join(ROOT, ".env.local");
	if (existsSync(local)) {
		const m = readFileSync(local, "utf8").match(/^CEREBRAS_API_KEY=(.+)$/m);
		if (m) return m[1].trim();
	}
	throw new Error("no CEREBRAS_API_KEY — put it in the environment or .env.local");
}

async function complete(messages) {
	const res = await fetch(URL_CHAT, {
		method: "POST",
		headers: { authorization: `Bearer ${key()}`, "content-type": "application/json" },
		body: JSON.stringify({
			model: MODEL,
			messages,
			// JSON mode, not a json_schema: the IR is recursive (a frame contains
			// frames) and constrained decoders reject recursion. Our own parser is
			// the constraint, and it has better error paths than a grammar would.
			response_format: { type: "json_object" },
			temperature: 0.2,
			max_tokens: 16384,
		}),
	});
	if (!res.ok) throw new Error(`cerebras ${res.status}: ${(await res.text()).slice(0, 300)}`);
	const body = await res.json();
	return {
		content: body.choices[0].message.content,
		truncated: body.choices[0].finish_reason === "length",
	};
}

// The kernel's own answer, in the kernel's own words. Exit 0 with the canonical
// document written out, or the `(path, reason)` line that says what to fix.
function check(candidate, out) {
	const run = spawnSync("haxe", ["build/check.hxml"], {
		cwd: ROOT,
		encoding: "utf8",
		env: { ...process.env, CHECK_IN: candidate, CHECK_OUT: out },
	});
	const said = `${run.stdout}${run.stderr}`.trim();
	return { ok: run.status === 0, said };
}

async function generate(description, out) {
	const scratch = mkdtempSync(join(tmpdir(), "ir-gen-"));
	const candidate = join(scratch, "candidate.ir.json");
	let last = "never asked";

	for (let sample = 1; sample <= SAMPLES; sample++) {
		// A fresh transcript every sample: the point of resampling is to draw
		// from the model's own distribution again, not to keep arguing with the
		// document that was already refused.
		const messages = [
			{ role: "system", content: SYSTEM },
			{ role: "user", content: description },
		];

		for (let turn = 0; turn <= REPAIRS; turn++) {
			process.stdout.write(`  sample ${sample}/${SAMPLES}, turn ${turn + 1}/${REPAIRS + 1} — asking ${MODEL}… `);
			const { content, truncated } = await complete(messages);
			writeFileSync(candidate, content);

			const { ok, said } = check(candidate, out);
			if (ok) {
				console.log(said);
				return;
			}
			console.log(`refused: ${said}`);
			last = said;

			// Two failures, two turns. A truncated body is unfinished, not wrong —
			// replaying it would re-teach the very document that overran the limit.
			messages.push({ role: "assistant", content: truncated ? "" : content });
			messages.push({
				role: "user",
				content: truncated
					? "Your JSON was cut off at the token limit. Re-emit the complete app more compactly: fewer sample items in state, the same screen."
					: `The kernel refused that document: ${said}\nRe-emit the full corrected JSON object, nothing else.`,
			});
		}
	}
	throw new Error(`${SAMPLES} samples of ${REPAIRS + 1} turns and the kernel still refused it — last: ${last}`);
}

const [name, ...words] = process.argv.slice(2);
if (!name || words.length === 0) {
	console.error('usage: node scripts/gen.mjs <name> "<describe the app>"');
	process.exit(2);
}
const out = join(ROOT, "fixtures", `${name}.ir.json`);
console.log(`generating "${name}" from a sentence:\n  ${words.join(" ")}`);
await generate(words.join(" "), out);
console.log(`${name} → fixtures/${name}.ir.json`);
