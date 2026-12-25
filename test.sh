#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
swiftc -D STANDALONE Sources/TreeMap/{Disk,Layout,Model}.swift Tests/TreeMapTests/TreeMapTests.swift -o .build/TreeMapTests
.build/TreeMapTests
