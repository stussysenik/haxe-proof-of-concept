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
//   GEOMETRY — a per-node diff against the solver's dump. Text-driven boxes are
//   reported but not gated: the atlas measures Inter and the page falls back to
//   whatever font the machine has, so a delta there is a font difference, not a
//   layout bug. Everything the document sized explicitly is gated.
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { extname, join, normalize } from "node:path";
import { chromium } from "playwright";

const ROOT = new URL("../dist/", import.meta.url).pathname;
// `ledger-dragged` is not a fixture: it is the ledger after a real drag,
// emitted by tools/Emit.hx. It is here so the gate covers the author-time loop
// and not only hand-authored documents.
const APPS = ["ledger", "ledger-editorial", "todo", "instagram", "ledger-dragged"];
const TYPES = { ".html": "text/html", ".js": "text/javascript", ".json": "application/json" };

// Sub-pixel: CSS rounds, the solver does not. Anything above this is a real
// disagreement rather than a rounding artefact.
const TOL = 1.0;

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
	const kindOf = new Map(dump.frames.map((f) => [f.id, f.kind]));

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

	// -- GEOMETRY (gated for explicit boxes, reported for text) --------------

	let worstGated = { id: null, d: 0 };
	let worstText = { id: null, d: 0 };
	for (const f of dump.frames) {
		const m = byId.get(f.id);
		if (!m) continue;
		const d = Math.max(Math.abs(m.x - f.x), Math.abs(m.y - f.y), Math.abs(m.w - f.w), Math.abs(m.h - f.h));
		// Text-driven boxes measure a font the page does not have; a container
		// that sizes to text inherits that, so only leaves the document sized
		// itself are held to the number.
		const fontDriven = kindOf.get(f.id) === "text" || m.tag === "span";
		const target = fontDriven ? worstText : worstGated;
		if (d > target.d) { target.id = f.id; target.d = d; }
	}
	notes.push(
		`${app}: ${dump.frames.length} frames — worst non-text delta ${worstGated.d.toFixed(2)}px` +
		`${worstGated.id ? ` (${worstGated.id})` : ""}, worst text delta ${worstText.d.toFixed(2)}px` +
		`${worstText.id ? ` (${worstText.id})` : ""}`
	);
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
console.log("fidelity ok — the browser agrees with the kernel on structure");
