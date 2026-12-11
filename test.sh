#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
STAGE=$(mktemp -d "${TMPDIR:-/tmp}/snowfall-tests.XXXXXX")
trap 'rm -rf "$STAGE"' EXIT
cp PhysicsTests.swift "$STAGE/main.swift"
swiftc SnowPhysics.swift "$STAGE/main.swift" -o "$STAGE/physics-tests"
"$STAGE/physics-tests"
