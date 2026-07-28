// The studio, driven the way a person drives it: pick a template, watch it, edit
// it, go back — without the application ever changing.
//
// The *semantics* are already gated on three targets by `tests/studio/StudioTest.hx`
// — the pose is a state field, the transition is `Morph.at`, the store crosses it.
// What only a browser can answer is whether the surface wired to them is real:
// that a click on a card in the library reaches `loadAt`, that the rail's buttons
// are ordinary buttons firing ordinary intents, that the document opened into the
// chrome's hole is a second solve rather than a picture, and that a tap inside the
// hole belongs to the document in the hole.
//
// So this asserts frame identity, not the look. No screenshots.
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

await page.goto(`${url}?app=studio`, { waitUntil: "load" });
await page.waitForFunction(() => window.kernel !== undefined);

const probe = () => page.evaluate(() => window.kernel.frames());
const ir = () => page.evaluate(() => document.getElementById("ir").textContent);

/** Clicks the centre of a resolved frame, by id — a real gesture over real geometry. */
async function tap(shot, id) {
	const f = shot.frames.find((f) => f.id === id);
	if (!f) {
		problems.push(`no frame "${id}" to tap`);
		return shot;
	}
	await page.mouse.click(f.x + f.w / 2, f.y + f.h / 2);
	// A transition owns time; wait for it to settle rather than guessing a delay.
	await page.waitForFunction(() => !window.kernel.frames().morphing, null, { timeout: 4000 });
	// The canvas coalesces every cause of a redraw into one animation frame, so
	// the probe has to stand behind that frame or it reads the layout the tap
	// replaced.
	await page.evaluate(() => new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r))));
	return probe();
}

const has = (shot, id) => shot.frames.some((f) => f.id === id);
const box = (shot, id) => shot.frames.find((f) => f.id === id);

// -- the library ----------------------------------------------------------

let shot = await probe();
if (shot.pose !== "library") problems.push(`the studio must open at the library, got "${shot.pose}"`);
for (const id of ["studio", "studio.head", "studio.rail", "studio.rail.editor", "studio.library.grid"])
	if (!has(shot, id)) problems.push(`the library pose is missing "${id}"`);
if (shot.frames.some((f) => f.id.startsWith("app/")))
	problems.push("the library must not have a document in a hole; it has no hole");

// The chrome is a document, and this is the panel proving it: what the canvas
// would emit right now is the studio's own IR.
if (!(await ir()).includes("studio.rail")) problems.push("the panel does not show the chrome as a document");

const shell = shot.frames.filter((f) => f.id.startsWith("studio.head") || f.id.startsWith("studio.rail")).map((f) => f.id);

// -- open a template, then navigate ---------------------------------------

// Card 2 is Todo. Opening is `loadAt` — the same op a list row uses — and it
// must not navigate: selecting and going somewhere are different acts.
shot = await tap(shot, "studio.library.cards[2]/card.open");
if (shot.pose !== "library") problems.push("opening a template must not navigate");

shot = await tap(shot, "studio.rail.demo");
if (shot.pose !== "demo") problems.push(`the rail must navigate, got pose "${shot.pose}"`);
if (!has(shot, "app/root")) problems.push("the opened document is not in the hole");
// It is *todo* in there, not the ledger the studio starts pointing at: the card
// we clicked chose it, through `loadAt` and nothing else.
if (!has(shot, "app/items[0]/item.mark")) problems.push("the hole holds a document the library did not choose");
// And now that a document is placed, the panel follows the cursor's owner: what
// you would emit is the app in the hole, not the chrome around it.
if (!(await ir()).includes('"item.mark"')) problems.push("the panel does not follow the document in the hole");

const hole = box(shot, "studio.stage.hole");
const root = box(shot, "app/root");
if (hole && root) {
	if (Math.abs(root.x - hole.x) > 0.01 || Math.abs(root.y - hole.y) > 0.01)
		problems.push(`the document does not sit at the hole's origin: ${root.x},${root.y} vs ${hole.x},${hole.y}`);
	if (root.w > hole.w + 0.01) problems.push("the document was not solved at the hole's size");
}

// -- the editor: the same hole, compressed --------------------------------

const wide = root?.w ?? 0;
shot = await tap(shot, "studio.rail.editor");
if (shot.pose !== "editor") problems.push(`the rail must reach the editor, got "${shot.pose}"`);
if (!has(shot, "studio.inspector")) problems.push("the editor pose must draw the inspector");
const narrow = box(shot, "app/root");
if (!narrow) problems.push("the document must survive the transition into the editor");
else if (!(narrow.w < wide - 100))
	problems.push(`the document must re-solve into the compressed hole: ${wide} → ${narrow.w}`);

// Every node of the chrome we started with is still the same node. This is the
// pairing claim, read in the browser rather than argued about.
for (const id of shell) if (!has(shot, id)) problems.push(`the shell node "${id}" did not survive navigation`);

// -- a tap inside the hole belongs to the document inside it --------------

const rowsBefore = shot.frames.filter((f) => f.id.startsWith("app/items[")).length;
shot = await tap(shot, "app/new.add");
const rowsAfter = shot.frames.filter((f) => f.id.startsWith("app/items[")).length;
if (rowsAfter <= rowsBefore)
	problems.push(`a tap in the hole did not reach the document: ${rowsBefore} → ${rowsAfter} rows`);
if (shot.pose !== "editor") problems.push("a tap in the hole must not navigate the chrome");

// -- and back -------------------------------------------------------------

shot = await tap(shot, "studio.rail.library");
if (shot.pose !== "library") problems.push("the rail must go back");
if (has(shot, "studio.inspector")) problems.push("the inspector must be gone once the library settles");
// Back in the library there is no hole, so the panel is the chrome's again —
// and the document we opened is still loaded, waiting for the next pose.
if (!(await ir()).includes("studio.rail")) problems.push("the panel does not show the chrome as a document");
shot = await tap(shot, "studio.rail.demo");
if (!has(shot, "app/items[0]/item.mark")) problems.push("the opened document did not outlive the round trip");
if (shot.frames.filter((f) => f.id.startsWith("app/items[")).length !== rowsAfter)
	problems.push("the document in the hole lost the row we added");

await browser.close();
server.close();

if (problems.length) {
	console.error(`studio FAILED — ${problems.length} problem(s):`);
	for (const p of problems) console.error(`  ${p}`);
	process.exit(1);
}
console.log(`studio ok — library → todo → demo → editor → back, ${shell.length} shell nodes paired throughout`);
