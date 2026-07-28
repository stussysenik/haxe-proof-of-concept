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

# The emitters are already proven on three targets by the suite. This only
# proves the whole ladder survives the round trip to disk as real source.
emit() {
	echo "== $m: emit every fixture =="
	rm -rf dist
	haxe build/emit.hxml
	for app in ledger ledger-editorial todo instagram ledger-dragged; do
		for f in "dist/$app/index.html" "dist/$app/App.svelte" "dist/$app/app.ir.json"; do
			[ -s "$f" ] || { echo "missing or empty: $f" >&2; exit 1; }
		done
	done
}

# Does the browser lay out the emitted document the way the kernel says it does?
# Structure is gated; per-node geometry is reported. See scripts/fidelity.mjs.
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
	m7 | m8)
		suite
		smoke
		emit
		fidelity
		;;
	publish)
		suite
		smoke
		emit
		fidelity
		site
		;;
	*)
		echo "unknown milestone: $m" >&2
		exit 1
		;;
esac

echo "VERIFY $m: GREEN"
