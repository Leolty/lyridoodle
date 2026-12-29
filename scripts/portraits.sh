#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/portraits
files=()
for f in Sources/Lyridoodle/*.swift; do
  [[ "$f" = */App.swift ]] || files+=("$f")
done
swiftc -parse-as-library -target "$(uname -m)-apple-macos14" "${files[@]}" Tools/Icon.swift Tools/Page.swift Tools/Portraits.swift -o build/portraits/draw
build/portraits/draw "$@"
