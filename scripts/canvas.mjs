// The author-time canvas, driven the way a person drives it.
//
// The *semantics* of a drag are already gated on three targets by the unit
// suite — `Drag.drop` and `Edits.apply` never need a browser. What only a
// browser can answer is whether the surface wired to them is real: that a press
// and a release over actual pixels reach the kernel, that the document under
// the canvas is rewritten, and that what comes out is still a document — one
// that re-solves and re-emits rather than a picture of the app it used to be.
//
// So this asserts the loop, not the look. No screenshots.
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { extname, join, normalize } from "node:path";
import { chromium } from "playwright";

const ROOT = new URL("../web/", import.meta.url).pathname;
const TYPES = { ".html": "text/html", ".js": "text/javascript", ".json": "application/json", ".png": "image/png" };

const server = createServer(async (req, res) => {
	const rel = normalize(decodeURI(req.url.split("?")[0])).replace(/^(\.\.[/\\])+/, "");
	const file = join(ROOT, rel === "/" ? "index.html" : rel);
	try {
		const body = await readFile(file);
		res.writeHead(200, { "content-type": TYPES[extname(file)] ?? "application/octet-stream" });
		res.end(body);
	} catch {
		res.writeHead(404).end("not found");
	}
});
await new Promise((r) => server.listen(0, "127.0.0.1", r));
const url = `http://127.0.0.1:${server.address().port}/`;

const browser = await chromium.launch({
	args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--use-gl=angle"],
});
const page = await browser.newPage({ viewport: { width: 1000, height: 700 } });

const problems = [];
page.on("console", (m) => m.type() === "error" && problems.push(`console: ${m.text()}`));
page.on("pageerror", (e) => problems.push(`pageerror: ${e.message}`));

await page.goto(`${url}?app=ledger`, { waitUntil: "load" });
await page.waitForFunction(() => document.getElementById("ir").textContent.length > 0);

const read = () => page.evaluate(() => ({
	ir: document.getElementById("ir").textContent,
	html: document.getElementById("html").textContent,
	editing: document.body.classList.contains("editing"),
}));

// -- the app runs until you ask to edit it --------------------------------

const before = await read();
if (before.editing) problems.push("the canvas started in author mode; it must run the app first");
if (await page.locator("#source").isVisible()) problems.push("the source panel is visible outside author mode");

// A tap in run mode is an intent, never an edit. This is the ambiguity the
// mode exists to remove, so it is worth one assertion.
await page.mouse.click(500, 400);
if ((await read()).ir !== before.ir) problems.push("a tap in run mode rewrote the document");

// -- ⌘E, then a real drag --------------------------------------------------

await page.keyboard.press("Meta+e");
if (!(await read()).editing) problems.push("⌘E did not enter author mode");

// The grab and the drop are read off the solver's own geometry rather than
// typed in, so this stays a gesture over the real layout instead of a pair of
// magic coordinates that quietly stop meaning anything when the layout changes.
const boxes = JSON.parse(await page.textContent("#frames")).frames;
const at = (id) => {
	const f = boxes.find((b) => b.id === id);
	if (!f) throw new Error(`the solver resolved no frame "${id}"`);
	return f;
};

const title = at("header.title");
const form = at("form");
const add = at("form.add");

await page.mouse.move(title.x + title.w / 2, title.y + title.h / 2);
await page.mouse.down();
await page.mouse.move(add.x + add.w - 1, form.y + form.h - 2, { steps: 8 });
await page.mouse.up();

const after = await read();

if (after.ir === before.ir) problems.push("the drag left the document unchanged");
if (after.html === before.html) problems.push("the document changed but its emitted source did not");

// What came out has to be a document, not debris: it must parse, and it must
// still describe the same app rather than a fragment of one.
try {
	const doc = JSON.parse(after.ir);
	if (!doc.root) problems.push("the rewritten document has no root");

	// Not just "something changed": the node the gesture grabbed is now a child
	// of the container it was dropped into, and is no longer a child of the one
	// it left. Anything weaker passes on a document that was merely disturbed.
	const find = (n, id) => n.id === id ? n : (n.children ?? []).reduce((hit, k) => hit ?? find(k, id), null);
	const kidsOf = (id) => (find(doc.root, id)?.children ?? []).map((k) => k.id);
	if (!kidsOf("form").includes("header.title")) {
		problems.push(`the drag did not reparent the title into the form — form holds [${kidsOf("form")}]`);
	}
	if (kidsOf("header").includes("header.title")) {
		problems.push("the title is still a child of the header it was dragged out of");
	}
} catch (e) {
	problems.push(`the rewritten document does not parse: ${e.message}`);
}

// -- and it is undoable, because a layout edit is an edit -------------------

await page.keyboard.press("Meta+z");
if ((await read()).ir !== before.ir) problems.push("undo did not restore the document the drag rewrote");

await browser.close();
server.close();

if (problems.length) {
	console.error(`canvas FAILED — ${problems.length} problem(s):`);
	for (const p of problems) console.error(`  ${p}`);
	process.exit(1);
}
console.log(`canvas ok — a drag rewrote the document (${before.ir.length} → ${after.ir.length} bytes), re-emitted it, and undid`);
