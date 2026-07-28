// M3's browser check, and deliberately the *only* one: everything about the
// command buffer is already proven by unit tests on three targets. All this has
// to show is that the buffer reaches the GPU and the GPU draws it.
//
// It reads the drawing buffer back rather than eyeballing a screenshot, so the
// assertions are about pixels that actually exist: the clear colour, the
// button's fill, and light glyph ink. `preserveDrawingBuffer` is forced by the
// harness, never by the app.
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

// Test-only: make the drawing buffer readable without changing the app.
await page.addInitScript(() => {
	const real = HTMLCanvasElement.prototype.getContext;
	HTMLCanvasElement.prototype.getContext = function (type, attrs) {
		return real.call(this, type, { ...(attrs ?? {}), preserveDrawingBuffer: true });
	};
});

// The colour assertions below are the ledger's, so the ledger is what this
// loads. The other documents on the ladder are checked for ink, not for taste.
await page.goto(`${url}?app=ledger`, { waitUntil: "load" });
await page.waitForFunction(() => {
	const c = document.getElementById("canvas");
	return c && c.width > 0 && c.getContext("webgl2") != null;
});
// Let the app's own requestAnimationFrame render land.
await page.evaluate(() => new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r))));

const sample = () => page.evaluate(() => {
	const c = document.getElementById("canvas");
	const gl = c.getContext("webgl2");
	const px = new Uint8Array(c.width * c.height * 4);
	gl.readPixels(0, 0, c.width, c.height, gl.RGBA, gl.UNSIGNED_BYTE, px);

	const colours = new Set();
	let hash = 2166136261;
	let blue = 0;
	let ink = 0;
	for (let i = 0; i < px.length; i += 4) {
		const [r, g, b] = [px[i], px[i + 1], px[i + 2]];
		colours.add((r << 16) | (g << 8) | b);
		hash = Math.imul(hash ^ r ^ (g << 1) ^ (b << 2), 16777619) >>> 0;
		if (Math.abs(r - 0x1f) < 24 && Math.abs(g - 0x6f) < 24 && Math.abs(b - 0xeb) < 24) blue++;
		// 0x7DD3A0 is the derived total's text colour and nothing else in the
		// document uses it, so these pixels can only be glyphs.
		if (Math.abs(r - 0x7d) < 28 && Math.abs(g - 0xd3) < 28 && Math.abs(b - 0xa0) < 28) ink++;
	}
	return { colours: colours.size, hash, blue, ink, pixels: px.length / 4 };
});

const seen = await sample();

const expect = (ok, what) => ok || problems.push(`assertion: ${what}`);
expect(seen.colours > 8, `canvas is blank (${seen.colours} distinct colours)`);
expect(seen.blue > 200, `no button chrome on screen (${seen.blue} px)`);
expect(seen.ink > 100, `no glyph ink on screen (${seen.ink} px)`);

// The rest of the demo ladder: a different document, the same build, nothing
// in the kernel that knows which app it is. Their geometry is already pinned
// exactly by the unit suite on three targets — all the browser owes them is
// proof that they reach the GPU without erroring.
for (const app of ["instagram", "todo"]) {
	await page.goto(`${url}?app=${app}`, { waitUntil: "load" });
	await page.evaluate(() => new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r))));
	const shot = await sample();
	expect(shot.colours > 8, `${app} drew a blank canvas (${shot.colours} distinct colours)`);
}

await browser.close();
server.close();

if (problems.length > 0) {
	console.error("SMOKE FAILED\n  " + problems.join("\n  "));
	process.exit(1);
}
console.log(`smoke ok — ${seen.colours} colours, ${seen.blue} chrome px, ${seen.ink} ink px, hash ${seen.hash.toString(16)}`);
