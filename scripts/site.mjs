// Assembles the publishable site out of what the kernel already emitted.
//
// `dist/` *is* the site: every app is a standalone page with no runtime and no
// build step, so publishing is copying a directory. This script adds the two
// things a directory of pages does not have — a way in, and the spec — and then
// gates the result: every link it writes must resolve on disk, or the site is
// not publishable and this exits 1.
//
// The spec is rendered from docs/IR.md, which is the same file the Haxe suite
// runs through the real parser. One source, checked by the compiler and read by
// a human at a URL.
import { mkdir, readFile, readdir, writeFile } from "node:fs/promises";
import { join } from "node:path";

const ROOT = new URL("../", import.meta.url).pathname;
const DIST = join(ROOT, "dist");

// What each app is *for* — the ladder is an argument about protocol breadth, so
// the site says what each rung stresses rather than just listing names.
const APPS = [
	["ledger", "Records ledger", "The CRUD scenario: form, bound list, derived total. Every state op in one document."],
	["ledger-editorial", "Ledger, editorial", "The same state, a different document. This is the pair the morph interpolates between."],
	["todo", "Todo", "The ledger reshaped. Landed as a fixture with zero kernel changes."],
	["instagram", "Instagram", "Media grid under aspect-ratio constraints. Cost the protocol exactly one container: dir: grid."],
	["invoices", "Receivables", "The document the others could not be: one collection whose records move through three states, with two totals that move in opposite directions under a tap. It cost the protocol one optional field \u2014 a predicate on a derivation \u2014 and no new op: a transition is setAt, which has existed since M4."],
	["ledger-dragged", "Ledger, dragged", "Not hand-authored: the ledger after a real drag, written back out as a document and emitted as an app in its own right."],
	["trello", "Trello, from a sentence", "Not hand-authored either: one English sentence through scripts/gen.mjs, accepted first try by the kernel's own parser, round trip and solver. The spec it was written against is the spec below."],
	["board-default", "Board \u00d7 default", "The same board as the next two. One document written in roles, read against themes/default.json \u2014 and byte-identical to the hand-authored Trello above, which is what app = document \u00d7 theme means when it is true."],
	["board-editorial", "Board \u00d7 editorial", "The same document, a second theme. Type changes, so the layout legitimately re-solves; nothing about the board was edited."],
	["board-terminal", "Board \u00d7 terminal", "The same document, a third theme. Paint may restyle a box and may never move one \u2014 gated as numbers, not asserted as a sentence."],
	["trello-tuned", "Trello, adjusted", "The generated board after three property edits — gap, padding, a pinned column width. Everything an inspector can offer, because the edit vocabulary is closed."],
	["studio-library", "The studio: library", "Not an app the kernel renders \u2014 the kernel's own tool, written in its own IR. The template rail is an each over state, so the library of templates is itself a template."],
	["studio-demo", "The studio: demo", "The same chrome in a second pose, and the pose is a field of the state. It leaves a hole; the document you opened is solved at the size of that hole and moved into it. Two documents, one frame, one draw."],
	["studio-editor", "The studio: editor", "The third pose. Going between these three is not a route \u2014 the ids pair and the numbers interpolate, so navigation is the morph the kernel has owned since M5, and the store is the same store on both sides."],
];

const ART = [
	["index.html", "app"],
	["app.ir.json", "document"],
	["App.svelte", "svelte"],
	["frames.json", "frames"],
];

const esc = (s) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
const slug = (s) => s.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");

// Inline markdown, applied to already-escaped text so a `<` in code stays a `<`.
const inline = (s) =>
	esc(s)
		.replace(/`([^`]+)`/g, "<code>$1</code>")
		.replace(/\*\*([^*]+)\*\*/g, "<strong>$1</strong>")
		.replace(/(^|[^*])\*([^*]+)\*/g, "$1<em>$2</em>")
		.replace(/\[([^\]]+)\]\(([^)]+)\)/g, '<a href="$2">$1</a>');

const row = (line, cell) =>
	`<tr>${line
		.replace(/^\||\|$/g, "")
		.split("|")
		.map((c) => `<${cell}>${inline(c.trim())}</${cell}>`)
		.join("")}</tr>`;

/** The subset docs/IR.md is written in. A document that needs more grows this. */
function markdown(src) {
	const lines = src.split("\n");
	const out = [];
	let para = [];

	const flush = () => {
		if (para.length) out.push(`<p>${inline(para.join(" "))}</p>`);
		para = [];
	};

	for (let i = 0; i < lines.length; i++) {
		const line = lines[i];

		if (line.startsWith("```")) {
			flush();
			const body = [];
			while (++i < lines.length && !lines[i].startsWith("```")) body.push(lines[i]);
			out.push(`<pre><code>${esc(body.join("\n"))}</code></pre>`);
			continue;
		}

		const head = line.match(/^(#{1,6})\s+(.*)$/);
		if (head) {
			flush();
			const n = head[1].length;
			out.push(`<h${n} id="${slug(head[2])}">${inline(head[2])}</h${n}>`);
			continue;
		}

		if (line.startsWith("|") && /^\|[\s:|-]+\|$/.test(lines[i + 1] ?? "")) {
			flush();
			const head = row(line, "th");
			const body = [];
			i++;
			while (++i < lines.length && lines[i].startsWith("|")) body.push(row(lines[i], "td"));
			i--;
			out.push(`<table><thead>${head}</thead><tbody>${body.join("")}</tbody></table>`);
			continue;
		}

		if (line.startsWith("- ")) {
			flush();
			const items = [];
			do items.push(`<li>${inline(lines[i].slice(2))}</li>`);
			while (lines[++i]?.startsWith("- "));
			i--;
			out.push(`<ul>${items.join("")}</ul>`);
			continue;
		}

		if (line.trim() === "") flush();
		else para.push(line.trim());
	}
	flush();
	return out.join("\n");
}

const CSS = `
:root { color-scheme: light dark; --ink: #16161a; --dim: #6b6b76; --line: #e2e2e6; --bg: #fbfbfc; --panel: #fff; --accent: #2f5eff; }
@media (prefers-color-scheme: dark) { :root { --ink: #ececf1; --dim: #9a9aa8; --line: #2a2a31; --bg: #0e0e11; --panel: #16161b; --accent: #8aa4ff; } }
* { box-sizing: border-box; }
body { margin: 0; background: var(--bg); color: var(--ink); font: 16px/1.6 ui-sans-serif, -apple-system, "Segoe UI", sans-serif; }
main { max-width: 46rem; margin: 0 auto; padding: 4rem 1.5rem 6rem; }
h1 { font-size: 2rem; letter-spacing: -0.02em; margin: 0 0 .5rem; }
h2 { font-size: 1.25rem; letter-spacing: -0.01em; margin: 3rem 0 .75rem; padding-top: 1.5rem; border-top: 1px solid var(--line); }
h3 { font-size: 1rem; margin: 2rem 0 .5rem; }
p, li { color: var(--ink); }
a { color: var(--accent); text-decoration-thickness: 1px; text-underline-offset: 2px; }
code { font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: .875em; background: color-mix(in srgb, var(--ink) 8%, transparent); padding: .1em .35em; border-radius: 4px; }
pre { background: var(--panel); border: 1px solid var(--line); border-radius: 8px; padding: 1rem; overflow-x: auto; }
pre code { background: none; padding: 0; font-size: .8125rem; line-height: 1.5; }
table { border-collapse: collapse; width: 100%; display: block; overflow-x: auto; font-size: .9375rem; }
th, td { border-bottom: 1px solid var(--line); padding: .5rem .75rem .5rem 0; text-align: left; vertical-align: top; }
th { color: var(--dim); font-weight: 600; }
.lede { color: var(--dim); font-size: 1.0625rem; max-width: 34rem; }
.app { border-top: 1px solid var(--line); padding: 1.5rem 0; }
.app h2 { border: 0; padding: 0; margin: 0 0 .25rem; font-size: 1.0625rem; }
.app p { margin: 0 0 .75rem; color: var(--dim); font-size: .9375rem; }
.links { display: flex; flex-wrap: wrap; gap: .5rem; }
.links a { border: 1px solid var(--line); border-radius: 999px; padding: .2rem .7rem; font-size: .8125rem; text-decoration: none; background: var(--panel); }
.links a:hover { border-color: var(--accent); }
footer { margin-top: 4rem; padding-top: 1.5rem; border-top: 1px solid var(--line); color: var(--dim); font-size: .875rem; }
`;

const page = (title, body) =>
	`<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(title)}</title>
<style>${CSS}</style>
</head><body><main>
${body}
</main></body></html>
`;

const index = page(
	"Matrix Canvas Kernel",
	`<h1>Matrix Canvas Kernel</h1>
<p class="lede">Describe an app &rarr; get a real web app you can keep editing: by prompt, by hand, or by drag.</p>
<p class="lede">Fourteen apps below \u2014 and the last three are the tool itself. Each is one JSON document run through one solver. The page, the Svelte
component and the geometry are all outputs of the same document &mdash; and the document is published beside
them, because the format is the asset. <a href="./spec.html">Read the IR spec &rarr;</a></p>
${APPS.map(
	([dir, name, note]) => `<section class="app">
<h2>${esc(name)}</h2>
<p>${esc(note)}</p>
<div class="links">${ART.map(([f, label]) => `<a href="./${dir}/${f}">${label}</a>`).join("")}</div>
</section>`,
).join("\n")}
<footer>One Haxe core, verified on interp, Node and native C++, plus a browser gate that
checks the emitted page against the solver box by box. <code>scripts/verify.sh publish</code>.</footer>`,
);

await mkdir(DIST, { recursive: true });
await writeFile(join(DIST, "index.html"), index);
await writeFile(join(DIST, "spec.html"), page("The IR — v0", markdown(await readFile(join(ROOT, "docs/IR.md"), "utf8"))));

// The gate: every link the site publishes must resolve, and every app must have
// shipped all four artefacts. A dead link in the front door is a broken build.
const missing = new Set();
for (const [dir] of APPS) {
	const present = new Set(await readdir(join(DIST, dir)).catch(() => []));
	for (const [file] of ART) if (!present.has(file)) missing.add(`${dir}/${file}`);
}
for (const href of [...index.matchAll(/href="\.\/([^"]+)"/g)].map((m) => m[1]))
	await readFile(join(DIST, href)).catch(() => missing.add(href));

if (missing.size) {
	console.error(`SITE: missing ${missing.size} artefact(s):\n  ${[...missing].join("\n  ")}`);
	process.exit(1);
}

console.log(`SITE: dist/index.html + dist/spec.html, ${APPS.length} apps, ${APPS.length * ART.length} artefacts, no dead links`);
