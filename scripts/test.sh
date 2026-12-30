#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tools="$(xcode-select -p)"
flags=()
if [[ -d "$tools/Library/Developer/Frameworks/Testing.framework" ]]; then
    for dir in "$tools/Library/Developer/Frameworks" "$tools/Library/Developer/usr/lib"; do
        flags+=(-Xlinker -rpath -Xlinker "$dir")
    done
    flags+=(-Xswiftc -plugin-path -Xswiftc "$tools/usr/lib/swift/host/plugins/testing")
fi
# Whole songs are played frame by frame, which is slow without optimising. One
# test at a time: the font server of macOS can lock up when many ask at once.
swift test -c release -Xswiftc -enable-testing --no-parallel --scratch-path .build/tests ${flags[@]+"${flags[@]}"} "$@"
