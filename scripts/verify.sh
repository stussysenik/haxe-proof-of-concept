#!/usr/bin/env bash
# The only definition of done. `verify.sh mN` runs milestone N's checks
# plus all earlier ones. Exit 0 = green.
set -euo pipefail
cd "$(dirname "$0")/.."

m="${1:-m0}"

m0() {
	echo "== m0: interp target =="
	haxe build/interp.hxml
	echo "== m0: js target (node) =="
	haxe build/js.hxml
	node bin/js/tests.js
	echo "== m0: cpp target (hxcpp) =="
	mkdir -p bin
	haxe build/cpp.hxml > bin/cpp-build.log 2>&1 || { cat bin/cpp-build.log; exit 1; }
	./bin/cpp/TestMain
}

case "$m" in
	m0) m0 ;;
	*)
		echo "unknown milestone: $m" >&2
		exit 1
		;;
esac

echo "VERIFY $m: GREEN"
