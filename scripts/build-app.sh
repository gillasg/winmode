#!/usr/bin/env bash
# Builds a release binary and packages it as an ad-hoc signed build/WinMode.app.
# Does not launch the app.
set -euo pipefail
cd "$(dirname "$0")/.."

APP=build/WinMode.app
CONTENTS="$APP/Contents"

echo "==> Compiling (release, arm64)"
swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)/WinMode"

echo "==> Assembling $APP"
rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
cp "$BIN" "$CONTENTS/MacOS/WinMode"
cp Resources/Info.plist "$CONTENTS/Info.plist"
printf 'APPL????' > "$CONTENTS/PkgInfo"
plutil -lint "$CONTENTS/Info.plist" >/dev/null

echo "==> Signing (ad-hoc)"
codesign --force --sign - --options runtime --timestamp=none "$APP"
codesign --verify --strict --verbose=2 "$APP"

echo "==> Done: $(pwd)/$APP"
