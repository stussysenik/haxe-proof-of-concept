#!/usr/bin/env bash
# Assembles the macOS shell into bin/MatrixCanvas.app.
#
# It bundles the canvas (`web/`) and every document (`fixtures/*.ir.json`, plus
# the two derived documents `dist/` holds) so "Open Document…" can reach them.
# The *library* is no longer a list in the shell — it is a pose of the studio,
# drawn by the kernel from `fixtures/studio-library.ir.json`. These files are what
# the menu opens, not what the rail is made of.
# The app has no server and no network: a document is read off disk and handed to
# the canvas through `kernel.open`.
# Run `scripts/verify.sh publish` first: this script ships those outputs, it
# does not check them. The gate stays the gate.
set -euo pipefail
cd "$(dirname "$0")/.."

APP=bin/MatrixCanvas.app
RES=$APP/Contents/Resources

[ -f dist/index.html ] || { echo "no dist/ — run scripts/verify.sh publish first"; exit 1; }

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$RES/templates"
cp -R web "$RES/canvas"
cp fixtures/*.ir.json "$RES/templates/"
# `trello-tuned` and `ledger-dragged` are not hand-authored fixtures — they are
# documents the kernel wrote (a property edit, a drag) and `Emit` publishes them
# beside their outputs. They are templates on exactly the same footing.
for derived in trello-tuned ledger-dragged; do
	[ -f "dist/$derived/app.ir.json" ] && cp "dist/$derived/app.ir.json" "$RES/templates/$derived.ir.json"
done

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleName</key><string>Matrix Canvas</string>
	<key>CFBundleDisplayName</key><string>Matrix Canvas</string>
	<key>CFBundleIdentifier</key><string>dev.sovereign.matrixcanvas</string>
	<key>CFBundleExecutable</key><string>MatrixCanvas</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>0.1.0</string>
	<key>LSMinimumSystemVersion</key><string>12.0</string>
	<key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

swiftc -O -target arm64-apple-macos12.0 \
	-o "$APP/Contents/MacOS/MatrixCanvas" \
	native/mac/MatrixCanvas.swift

# Ad-hoc signature: enough for the app to launch and be dragged to /Applications.
# A Developer ID identity is a distribution decision, not a build one.
codesign --force --sign - "$APP" >/dev/null 2>&1 || true

echo "MAC: $APP — the canvas + $(ls "$RES/templates" | wc -l | tr -d ' ') templates"
