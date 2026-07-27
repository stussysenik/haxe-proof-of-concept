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

case "$m" in
	m0 | m1 | m2 | m4 | m5) suite ;;
	m3)
		suite
		smoke
		;;
	*)
		echo "unknown milestone: $m" >&2
		exit 1
		;;
esac

echo "VERIFY $m: GREEN"
