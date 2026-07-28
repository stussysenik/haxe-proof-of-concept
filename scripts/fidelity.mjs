// Does the browser lay out an emitted document the way the kernel says it does?
//
// This is the gate that makes an author-time canvas trustworthy. A visual
// builder is a promise that what you drag is what ships; if the solver and CSS
// disagree, that promise is a lie and every downstream feature inherits it.
// Figma-to-code fidelity is the cautionary example — a beautiful canvas over a
// layout model that was never CSS.
//
// It reports two different things, because they have different standing:
//
//   STRUCTURE — measured entirely in the browser, so it is font-independent and
//   gated hard. These are the solver's own property tests (children contained in
//   parents, siblings ordered and non-overlapping, declared gaps honoured) re-run
//   against the real engine instead of against the solver.
//
//   GEOMETRY — a per-node diff against the solver's dump, gated to within a
//   fraction of a pixel. This is only assertable because the emitted page ships
//   the same face the solver measured with and states its own line height; left
//   to the machine's fonts a text box drifted by hundreds of pixels and the
//   number could only be reported. What a canvas promises is that the box you
//   drag is the box that ships, and this is the sentence that checks it.
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { extname, join, normalize } from "node:path";
import { chromium } from "playwright";

const ROOT = new URL("../dist/", import.meta.url).pathname;
// `ledger-dragged` is not a fixture: it is the ledger after a real drag,
// emitted by tools/Emit.hx. It is here so the gate covers the author-time loop
// and not only hand-authored documents.
// `trello` is not hand-authored either: it was generated from a sentence and is
// held to exactly the same half-pixel as the rest. A generated app that the
// browser lays out differently from the solver is not an app you can keep
// editing, so the generator gets no exemption. `trello-tuned` is that document
// after three property edits, which is the inspector's half of author-time.
// The themed boards are one document read against three themes. They are in
// this list rather than exempt from it because role resolution happens *before*
// the solver: if a theme could ever move a box the browser did not move, this is
// where it would be caught, in the same half-pixel terms as everything else.
const APPS = ["ledger", "ledger-editorial", "todo", "instagram", "ledger-dragged", "invoices", "trello", "trello-tuned", "board-default", "board-editorial", "board-terminal", "studio-library", "studio-demo", "studio-editor"];
const TYPES = { ".html": "text/html", ".js": "text/javascript", ".json": "application/json" };

// Sub-pixel: CSS rounds, the solver does not. Anything above this is a real
// disagreement rather than a rounding artefact.
const TOL = 1.0;

// Geometry is held far tighter than structure, because it can be: the browser
// resolves lengths in 1/64px units, so everything left is quantisation and the
// odd hundredth of an em. A real layout bug is never this small.
const GEOM = 0.5;

// A pass with no margin is a failure that has not happened yet. The atlas and
// the woff2 that ship together disagree on exactly one glyph — `5`, by 0.015 em
// (see web/atlas/README.md) — so a document's worst delta scales with the size
// of its largest text containing a five: 0.44px at 30px, past the gate at 34px.
// A number this close to the line has to say so out loud, or the day it crosses
// looks like a regression in whatever was edited last rather than the known
// disagreement finally being asked a question big enough to expose it.
const HEADROOM = 0.6;

const server = createServer(async (req, res) => {
	const rel = normalize(decodeURI(req.url.split("?")[0])).replace(/^(\.\.[/\\])+/, "");
	try {
		const body = await readFile(join(ROOT, rel));
		res.writeHead(200, { "content-type": TYPES[extname(rel)] ?? "application/octet-stream" });
		res.end(body);
	} catch {
		res.writeHead(404).end("not found");
	}
});
await new Promise((r) => server.listen(0, "127.0.0.1", r));
const base = `http://127.0.0.1:${server.address().port}`;

const browser = await chromium.launch();
const failures = [];
const notes = [];

for (const app of APPS) {
	const dump = JSON.parse(await readFile(join(ROOT, app, "frames.json"), "utf8"));
	const { w, h } = dump.viewport;
	const page = await browser.newPage({ viewport: { width: w, height: h } });
	page.on("pageerror", (e) => failures.push(`${app}: pageerror ${e.message}`));

	await page.goto(`${base}/${app}/index.html`, { waitUntil: "load" });

	// The face is inlined as a data: URI, but it is still loaded asynchronously —
	// measuring before it lands measures the fallback and proves nothing.
	await page.evaluate(() => document.fonts.ready);

	const measured = await page.evaluate(() => {
		const out = [];
		for (const el of document.querySelectorAll("[data-id]")) {
			const r = el.getBoundingClientRect();
			const parent = el.parentElement?.closest("[data-id]");
			out.push({
				id: el.getAttribute("data-id"),
				tag: el.tagName.toLowerCase(),
				parent: parent ? parent.getAttribute("data-id") : null,
				display: getComputedStyle(el).display,
				flexDirection: getComputedStyle(el).flexDirection,
				gap: parseFloat(getComputedStyle(el).gap) || 0,
				x: r.x + window.scrollX,
				y: r.y + window.scrollY,
				w: r.width,
				h: r.height,
			});
		}
		return out;
	});
	await page.close();

	const byId = new Map(measured.map((m) => [m.id, m]));

	// -- STRUCTURE (gated) ---------------------------------------------------

	// Every node the solver resolved must exist in the page, or the canvas has
	// nothing to attach a handle to.
	for (const f of dump.frames) {
		if (!byId.has(f.id)) failures.push(`${app}: solver frame "${f.id}" has no element in the page`);
	}

	for (const m of measured) {
		if (!m.parent) continue;
		const p = byId.get(m.parent);
		if (!p) continue;
		// Containment. Padding means a child is strictly inside; overflow being
		// visible means it may exceed, so only the origin side is gated.
		if (m.x < p.x - TOL || m.y < p.y - TOL) {
			failures.push(`${app}: "${m.id}" starts outside its parent "${m.parent}"`);
		}
	}

	// Sibling order and non-overlap inside flow containers — the solver's own
	// property checks, asked of the browser.
	const kids = new Map();
	for (const m of measured) {
		if (!m.parent) continue;
		if (!kids.has(m.parent)) kids.set(m.parent, []);
		kids.get(m.parent).push(m);
	}
	for (const [pid, list] of kids) {
		const p = byId.get(pid);
		if (!p || p.display !== "flex" || list.length < 2) continue;
		const row = p.flexDirection === "row";
		for (let i = 1; i < list.length; i++) {
			const a = list[i - 1], b = list[i];
			const aEnd = row ? a.x + a.w : a.y + a.h;
			const bStart = row ? b.x : b.y;
			if (bStart < aEnd - TOL) {
				failures.push(`${app}: "${b.id}" overlaps its previous sibling "${a.id}" in ${row ? "row" : "column"} "${pid}"`);
			}
			// The declared gap is the document's word; the engine must honour it.
			const spacing = bStart - aEnd;
			if (Math.abs(spacing - p.gap) > TOL) {
				failures.push(`${app}: gap between "${a.id}" and "${b.id}" is ${spacing.toFixed(2)}px, document declares ${p.gap}px`);
			}
		}
	}

	// -- GEOMETRY (gated) ----------------------------------------------------

	let worst = { id: null, d: 0 };
	for (const f of dump.frames) {
		const m = byId.get(f.id);
		if (!m) continue;
		// The one asymmetry, and it is the document's own: the solver hands the
		// root exactly the viewport, while the page is free to grow past it when
		// the content is taller. Growing is allowed; falling short is not.
		const root = f.id === dump.frames[0].id;
		const dh = root && m.h > f.h ? 0 : Math.abs(m.h - f.h);
		const d = Math.max(Math.abs(m.x - f.x), Math.abs(m.y - f.y), Math.abs(m.w - f.w), dh);
		if (d > worst.d) { worst = { id: f.id, d }; }
		if (d > GEOM) {
			failures.push(
				`${app}: "${f.id}" is ${d.toFixed(2)}px from the layout the solver resolved — ` +
				`kernel ${fmt(f)}, browser ${fmt(m)}`
			);
		}
	}
	const near = worst.d > GEOM * HEADROOM ? `  ← ${Math.round((worst.d / GEOM) * 100)}% of the ${GEOM}px gate` : "";
	notes.push(`${app}: ${dump.frames.length} frames — worst delta ${worst.d.toFixed(2)}px${worst.id ? ` (${worst.id})` : ""}${near}`);
}

function fmt(b) {
	return `${b.x.toFixed(1)},${b.y.toFixed(1)} ${b.w.toFixed(1)}×${b.h.toFixed(1)}`;
}

await browser.close();
server.close();

for (const n of notes) console.log(`  ${n}`);

if (failures.length) {
	console.error(`\nfidelity FAILED — ${failures.length} problem(s):`);
	for (const f of failures.slice(0, 40)) console.error(`  ${f}`);
	if (failures.length > 40) console.error(`  … and ${failures.length - 40} more`);
	process.exit(1);
}
console.log(`fidelity ok — the browser agrees with the kernel on structure and geometry to within ${GEOM}px`);
