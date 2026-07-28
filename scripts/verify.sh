#!/usr/bin/env bash
# The only definition of done. `verify.sh mN` runs milestone N's checks
# plus all earlier ones. Exit 0 = green.
#
# The core suite is cumulative by construction: every milestone adds tests to
# the one `TestMain`, and every milestone runs it on all three targets. A
# milestone only needs its own function when it adds a check *outside* the
# suite (e.g. a browser smoke at m3).
set -euo pipefail
cd "$(dirname "$0")/.."

m="${1:-m0}"

suite() {
	echo "== $m: interp target =="
	haxe build/interp.hxml
	echo "== $m: js target (node) =="
	haxe build/js.hxml
	node bin/js/tests.js
	echo "== $m: cpp target (hxcpp) =="
	mkdir -p bin
	haxe build/cpp.hxml > bin/cpp-build.log 2>&1 || { cat bin/cpp-build.log; exit 1; }
	./bin/cpp/TestMain
}

# The browser is a smoke test and nothing more: the command buffer is already
# proven on three targets above. This only shows that it reaches the GPU.
smoke() {
	echo "== $m: web build =="
	haxe build/web.hxml
	echo "== $m: browser smoke =="
	node scripts/smoke.mjs
}

# A generated document gets no exemption. `scripts/gen.mjs` needs a network and
# a key and is therefore never in the gate's path; what is gated is the document
# it produced, replayed through the same referee the repair loop used — the real
# parser, the round trip, the solver. If a generated app could not survive this,
# "describe an app → get a real web app" would be a demo rather than a claim.
generated() {
	echo "== $m: the generated document =="
	for app in trello; do
		CHECK_IN="fixtures/$app.ir.json" haxe build/check.hxml | sed "s/^/  $app: /"
	done
}

# The emitters are already proven on three targets by the suite. This only
# proves the whole ladder survives the round trip to disk as real source.
emit() {
	echo "== $m: emit every fixture =="
	rm -rf dist
	haxe build/emit.hxml
	for app in ledger ledger-editorial todo instagram invoices ledger-dragged board-default board-editorial board-terminal; do
		for f in "dist/$app/index.html" "dist/$app/App.svelte" "dist/$app/app.ir.json"; do
			[ -s "$f" ] || { echo "missing or empty: $f" >&2; exit 1; }
		done
	done
}

# `app = document × theme`, proven where it is cheapest: a theme is resolved
# before the solver runs, so the whole of it is a pure function of two documents
# and the suite already gates it on three targets. What this adds is the part
# that only disk can show — one document in roles, emitted as three apps, and
# the default one byte-identical to the board a person hand-wrote.
theme() {
	echo "== $m: one document, three themes =="
	diff -q dist/trello/app.ir.json dist/board-default/app.ir.json \
		|| { echo "board × default is no longer the hand-authored board" >&2; exit 1; }
	for t in editorial terminal; do
		cmp -s dist/board-default/index.html "dist/board-$t/index.html" \
			&& { echo "board × $t is indistinguishable from board × default" >&2; exit 1; }
	done
	echo "  board × {default, editorial, terminal}: one document, three apps"
}

# The author-time canvas, driven as a person drives it: press, drag, release,
# undo. The semantics are already gated on three targets — this proves the
# surface is wired to them and that what comes out is still a document.
canvas() {
	echo "== $m: author-time canvas (scripted drag) =="
	node scripts/canvas.mjs
}

# The studio, driven the way a person drives it: pick a template in the library,
# watch it, edit it, go back. The semantics are already gated on three targets by
# `tests/studio/StudioTest.hx` — the pose is a state field, the transition is the
# M5 morph, the store crosses it. This proves the surface is wired to them: that
# the rail's buttons are ordinary buttons, that the document opened into the
# chrome's hole is a second solve rather than a picture, and that a tap inside the
# hole belongs to the document in the hole.
studio() {
	echo "== $m: the studio (scripted navigation) =="
	node scripts/studio.mjs
}

# Does the browser lay out the emitted document the way the kernel says it does?
# Structure and per-node geometry are both gated. See scripts/fidelity.mjs.
fidelity() {
	echo "== $m: layout fidelity (browser vs solver) =="
	node scripts/fidelity.mjs
}

# `dist/` is the site. This adds the way in and the spec, then refuses to pass
# if anything it links to is missing. The spec's own examples are already run
# through the parser by the suite, on all three targets.
site() {
	echo "== $m: publishable site =="
	node scripts/site.mjs
}

case "$m" in
	m0 | m1 | m2 | m4 | m5) suite ;;
	m3)
		suite
		smoke
		;;
	m7)
		suite
		smoke
		emit
		fidelity
		;;
	theme)
		suite
		emit
		theme
		fidelity
		;;
	m8)
		suite
		smoke
		canvas
		emit
		fidelity
		;;
	studio)
		suite
		smoke
		studio
		emit
		theme
		fidelity
		;;
	publish)
		suite
		smoke
		canvas
		studio
		generated
		emit
		theme
		fidelity
		site
		;;
	*)
		echo "unknown milestone: $m" >&2
		exit 1
		;;
esac

echo "VERIFY $m: GREEN"
