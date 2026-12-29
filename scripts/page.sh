#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/portraits.sh --page
mkdir -p docs
for name in demo nap; do
  img2webp -loop 0 -lossy -q 85 -m 3 -d 40 build/page/"$name"*.png -o "docs/$name.webp"
done
cp build/page/demo055.png docs/still.png
cp build/page/nap021.png docs/asleep.png
cp build/page/{pop,folk,jazz,rock}.png docs/
