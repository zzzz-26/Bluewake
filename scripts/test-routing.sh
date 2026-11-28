#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/module-cache
xcrun swiftc -module-cache-path "$PWD/build/module-cache" \
    Sources/MediaRouting.swift Sources/RecoveryController.swift tests/RoutingTests.swift -o build/routing-tests
build/routing-tests
