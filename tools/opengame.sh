#!/usr/bin/env bash
# Builds the shipping wasm into build/opengame/ for OpenGame (opengame.json's build.command and output).
# Same as the Pages build, minus the part of web/index.html marked pages:start to pages:end: the footer
# (the user's rule, December 11, 2026: OpenGame's sandboxed frame blocks links; the credits and the AI
# statement are on the title's About screen). The canvas fills the window, so the floor grid carries on past
# the 320 by 200 picture. Does not commit, push or deploy.
set -euo pipefail
cd "$(dirname "$0")/.."
tools/build.sh --size >/dev/null
rm -rf build/opengame
mkdir -p build/opengame
cp -r build/web/. build/opengame/
python3 -I - build/opengame/index.html <<'PY'
import re, sys
p = sys.argv[1]
s = open(p).read()
for what, old, new in (
    ("canvas size", """    cv.width = W * zoom; cv.height = H * zoom;
    cv.style.width = W * zoom / dpr + "px"; cv.style.height = H * zoom / dpr + "px";
    ctx.setTransform(zoom, 0, 0, zoom, 0, 0);
""", """    cv.width = Math.round(document.documentElement.clientWidth * dpr); cv.height = Math.round(innerHeight * dpr);
    cv.style.width = cv.width / dpr + "px"; cv.style.height = cv.height / dpr + "px";
    left = Math.floor((cv.width - W * zoom) / 2); top_ = Math.floor((cv.height - H * zoom) / 2);
    ctx.setTransform(zoom, 0, 0, zoom, left, top_);
"""),
    ("offsets", "  let zoom = 1;\n", "  let zoom = 1, left = 0, top_ = 0; // OpenGame only: where the picture starts in the window\n"),
    ("clearing", "ctx.fillRect(0, 0, W, H); }", "ctx.fillRect(-left / zoom - 1, -top_ / zoom - 1, cv.width / zoom + 2, cv.height / zoom + 2); }"),
    ("pointer", "return [(e.clientX - r.left) / r.width * W, (e.clientY - r.top) / r.height * H];",
     "return [((e.clientX - r.left) / r.width * cv.width - left) / zoom, ((e.clientY - r.top) / r.height * cv.height - top_) / zoom];"),
    ("scrollbars", "html, body { margin: 0;", "html, body { margin: 0; overflow: hidden;"),
):
    if s.count(old) != 1:
        sys.exit(f"opengame.sh: {what}: {s.count(old)} found in index.html, not 1")
    s = s.replace(old, new)
s, n = re.subn(r"<!-- pages:start.*?pages:end -->\n", "", s, flags=re.S)
if n != 1:
    sys.exit(f"opengame.sh: footer: {n} found in index.html, not 1")
for left in ("<footer", "http"):
    if left in s:
        sys.exit(f"opengame.sh: '{left}' is still in the OpenGame page")
open(p, "w").write(s)
PY
echo "build/opengame/ ready: $(du -sh build/opengame | cut -f1)"
