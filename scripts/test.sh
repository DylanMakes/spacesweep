#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/cache
swiftc -module-cache-path "$PWD/build/cache" Sources/Scanner.swift Tests/ScannerTests.swift -o build/scanner-tests
build/scanner-tests
