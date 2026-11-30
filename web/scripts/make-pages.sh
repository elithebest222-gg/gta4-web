#!/bin/bash
# Makes the GTA IV on the Web site for GitHub Pages (or any static https host):
# the built engine and page, the hub's art and fonts, the button prompts and
# the RPF key, plus sw.js, which stands in for serve.py. No game files: each
# player picks their own disc image and Title Update 8 on the page.
#
# Usage: make-pages.sh <source> <out dir>
#   <source>: this repository with web/build/link built (rebuild.sh), or an
#             unzipped gta4-web-<version> release folder (the same layout).
# The page itself (index.html, check.html, sw.js) is always this repository's,
# so a release made before Pages support still gets the file pickers.
set -eu
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SRC=$(cd "${1:?usage: make-pages.sh <source> <out dir>}" && pwd)
OUT=${2:?usage: make-pages.sh <source> <out dir>}
LINK=$SRC/web/build/link
[ -f "$LINK/gta4.wasm" ] || { echo "no engine in $LINK: build it (rebuild.sh) or unzip a release there"; exit 1; }
if ls "$LINK"/prompts/*/frontend_360.xtd >/dev/null 2>&1; then
  echo "prompts/ has frontend_360.xtd (the game's menu textures): remove them first"; exit 1
fi
rm -rf "$OUT"
mkdir -p "$OUT/app0" "$OUT/iso"
for f in record.js scene3d.js webui.js gameinput.js touchinput.js demo.js gta4.js gta4.wasm scene3d-pipelines.json; do
  [ -f "$LINK/$f" ] && cp "$LINK/$f" "$OUT/"
done
cp -R "$LINK/wgsl" "$LINK/prompts" "$OUT/"
cp "$HERE/index.html" "$HERE/check.html" "$HERE/sw.js" "$OUT/"
cp -R "$SRC/ps5/package/hub" "$OUT/app0/hub"
cp -R "$SRC/ps5/assets/fonts" "$OUT/app0/fonts"
cp "$SRC/LibertyRecompLib/aes_key.bin" "$OUT/iso/aes_key"
[ -f "$SRC/LICENSE" ] && cp "$SRC/LICENSE" "$OUT/LICENSE.txt"
[ -f "$SRC/LICENSE.txt" ] && cp "$SRC/LICENSE.txt" "$OUT/LICENSE.txt"
# (no Jekyll: it would leave out files and folders that start with _)
touch "$OUT/.nojekyll"
# GitHub Pages takes no file over 100 MB
big=$(find "$OUT" -type f -size +100M)
[ -z "$big" ] || { echo "too big for GitHub Pages (100 MB a file): $big"; exit 1; }
echo "wrote $OUT ($(du -sh "$OUT" | cut -f1))"
