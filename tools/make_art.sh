#!/usr/bin/env bash
# OpenGame page art in assets/opengame/ (1920x1080): four gallery shots of the OpenGame build and the banner
# (also the gallery card), with headless Chrome and tools/shot.html. Needs google-chrome and PIL. Uploads nothing.
set -euo pipefail
cd "$(dirname "$0")/.."
tools/opengame.sh
tmp="$(mktemp -d)"
mkdir "$tmp/web"
trap 'kill $srv 2>/dev/null || true; rm -rf "$tmp"' EXIT
cp -r build/opengame/. "$tmp/web/"
cp tools/shot.html tools/board.js "$tmp/web/"
port=8799
python3 -m http.server -d "$tmp/web" $port >/dev/null 2>&1 &
srv=$!
sleep 1
mkdir -p assets/opengame
shot() { # scene, output file, window size
	timeout 40 google-chrome --headless=new --disable-gpu --hide-scrollbars --window-size="$3" --user-data-dir="$tmp/profile-$1" \
		--virtual-time-budget=5000 --screenshot="$2" "http://localhost:$port/shot.html?scene=$1" >/dev/null 2>&1
}
out="$PWD/assets/opengame"
shot title "$out/shot-1-title.png" 1920,1080 & a=$!
shot play "$out/shot-2-play.png" 1920,1080 & b=$!
shot big "$out/shot-3-big.png" 1920,1080 & c=$!
wait $a; wait $b; wait $c
shot won "$out/shot-4-won.png" 1920,1080 & a=$!
shot cover "$tmp/cover.png" 2880,1350 & b=$!
shot about "$PWD/build/about.png" 1920,1080 & c=$! # only to look at
wait $a; wait $b; wait $c
python3 tools/make_cover.py "$tmp/cover.png" --banner
ls "$out"
