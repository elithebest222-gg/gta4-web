#!/bin/bash
# Makes the GTA IV on the Web site for GitHub Pages (or any static https host):
# the built engine and page, the hub's art and fonts, the button prompts and
# the RPF key, plus sw.js, which stands in for serve.py. No game files: each
# player picks their own disc image and Title Update 8 on the page.
#
# Usage: make-pages.sh <source> <out dir>
#   <source>: this repository with web/build/link built (rebuild.sh), an
#             unzipped gta4-web-<version> release, or any unzipped folder with
#             gta4.wasm and gta4.js (and wgsl/, prompts/) somewhere in it.
# The page itself (index.html, check.html, sw.js) is always this repository's,
# so a release made before Pages support still gets the file pickers.
set -eu
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO=$(cd "$HERE/../.." && pwd)
SRC=$(cd "${1:?usage: make-pages.sh <source> <out dir>}" && pwd)
OUT=${2:?usage: make-pages.sh <source> <out dir>}
# The engine: the folder gta4.wasm is in, wherever it is in <source> (a
# release's web/build/link, or a zip of the built files alone).
WASM=$(find "$SRC" -name gta4.wasm -type f -not -path '*/__MACOSX/*' | head -1)
[ -n "$WASM" ] || { echo "no gta4.wasm in $SRC: build it (rebuild.sh), or unzip a release or a zip of web/build/link there"; exit 1; }
LINK=$(dirname "$WASM")
[ -f "$LINK/gta4.js" ] || { echo "gta4.js isn't beside $WASM"; exit 1; }
echo "engine from $LINK"
# (the hub's art, its fonts and the RPF key: the source's, else this repository's)
either() { if [ -e "$SRC/$1" ]; then echo "$SRC/$1"; else echo "$REPO/$1"; fi; }
if ls "$LINK"/prompts/*/frontend_360.xtd >/dev/null 2>&1; then
  echo "prompts/ has frontend_360.xtd (the game's menu textures): remove them first"; exit 1
fi
rm -rf "$OUT"
mkdir -p "$OUT/app0" "$OUT/iso"
for f in record.js scene3d.js webui.js gameinput.js touchinput.js demo.js gta4.js gta4.wasm scene3d-pipelines.json; do
  if [ -f "$LINK/$f" ]; then cp "$LINK/$f" "$OUT/"
  elif [ -f "$HERE/$f" ]; then cp "$HERE/$f" "$OUT/"
  fi
done
for d in wgsl prompts; do
  if [ -d "$LINK/$d" ]; then cp -R "$LINK/$d" "$OUT/"
  else echo "warning: no $d/ beside gta4.wasm: the game may not draw or show its button prompts"
  fi
done
cp "$HERE/index.html" "$HERE/check.html" "$HERE/sw.js" "$OUT/"
cp -R "$(either ps5/package/hub)" "$OUT/app0/hub"
cp -R "$(either ps5/assets/fonts)" "$OUT/app0/fonts"
cp "$(either LibertyRecompLib/aes_key.bin)" "$OUT/iso/aes_key"
if [ -f "$SRC/LICENSE.txt" ]; then cp "$SRC/LICENSE.txt" "$OUT/LICENSE.txt"; else cp "$REPO/LICENSE" "$OUT/LICENSE.txt"; fi
# (no Jekyll: it would leave out files and folders that start with _)
touch "$OUT/.nojekyll"
# GitHub Pages takes no file over 100 MB
big=$(find "$OUT" -type f -size +100M)
[ -z "$big" ] || { echo "too big for GitHub Pages (100 MB a file): $big"; exit 1; }
echo "wrote $OUT ($(du -sh "$OUT" | cut -f1))"
