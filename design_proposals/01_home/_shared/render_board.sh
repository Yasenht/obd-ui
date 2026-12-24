#!/bin/bash
# Renders the comparison board for one design.
# usage: render_board.sh <out.png> <hash-params>
# hash params: d=<folder>&n=01&name=..&en=..&concept=..&primary=dark|light&pal=hex,hex&fonts=A|B
set -euo pipefail
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
DIR="$(cd "$(dirname "$0")" && pwd)"
OUT="$1"; PARAMS="$2"; W=1000; SCALE=2
URL="file://${DIR}/board.html#${PARAMS}"
PROFILE="$(mktemp -d)"
H=$("$CHROME" --headless=new --disable-gpu --hide-scrollbars --allow-file-access-from-files \
      --user-data-dir="$PROFILE" --window-size=${W},900 --virtual-time-budget=8000 --dump-dom "$URL" 2>/dev/null \
    | grep -o 'data-page-height="[0-9]*"' | head -1 | grep -o '[0-9]*' || true)
H=${H:-2400}
"$CHROME" --headless=new --disable-gpu --hide-scrollbars --allow-file-access-from-files \
  --user-data-dir="$PROFILE" --window-size=${W},${H} --force-device-scale-factor=${SCALE} \
  --virtual-time-budget=8000 --screenshot="$OUT" "$URL" >/dev/null 2>&1
rm -rf "$PROFILE"
echo "board $OUT (${W}x${H} @${SCALE}x)"
