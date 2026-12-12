#!/usr/bin/env bash
# Build the wasm game into build/web. Pass --size for the shipping build.
# Every file URL the page loads carries ?v=<build id> (the __BUILD__ placeholder), so a CDN never pairs a
# new page with an old wasm (the vault's Gotchas: "GitHub Pages serves a new page with an old wasm").
set -euo pipefail
cd "$(dirname "$0")/.."
opt=speed
[[ "${1:-}" == "--size" ]] && opt=size
mkdir -p build/web
odin build src/web -collection:poips=. -target:js_wasm32 -out:build/web/game.wasm -o:$opt -vet-shadowing -vet-unused
cp "$(odin root)/core/sys/wasm/js/odin.js" build/web/
cp assets/font/m5x7.png build/web/font.png
id="$(cat build/web/game.wasm web/index.html | sha1sum | cut -c1-10)"
sed "s/__BUILD__/$id/g" web/index.html > build/web/index.html
echo "built build/web ($opt, $id)"
