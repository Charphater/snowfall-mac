#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
# Stage outside synced folders: Finder/iCloud can add metadata while signing.
STAGE=$(mktemp -d "${TMPDIR:-/tmp}/snowfall-build.XXXXXX")
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/Snowfall.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build
MACOSX_DEPLOYMENT_TARGET=13.0 swiftc -O -framework AppKit -framework QuartzCore main.swift SnowPhysics.swift SnowRenderer.swift -o "$APP/Contents/MacOS/Snowfall"
cp Info.plist "$APP/Contents/Info.plist"
xattr -cr "$APP"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"
ditto -c -k --sequesterRsrc --keepParent "$APP" build/Snowfall-macOS.zip
ditto "$APP" build/Snowfall.app
xattr -cr build/Snowfall.app
echo "Built build/Snowfall.app and build/Snowfall-macOS.zip"
