#!/bin/bash
# Renders a design HTML file to a 390pt-wide phone PNG with headless Chrome.
# usage: render.sh <abs-path-to.html> <abs-out.png> [light|dark] [scale]
#
# Page contract (see SPEC.md):
#   <html lang="ar" dir="rtl">, body { margin: 0 0 0 auto; width: 390px; }
#   once fonts are ready the page sets <html data-page-height="N"> (N = full scroll height).
# Headless Chrome will not lay out narrower than 500px, so the page is rendered
# 500px wide with the 390px body pinned to the right edge, then cropped.
set -euo pipefail
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
IN="$1"; OUT="$2"; THEME="${3:-light}"; SCALE="${4:-3}"
VW=500; PW=390
URL="file://${IN}#${THEME}"
PROFILE="$(mktemp -d)"
H=$("$CHROME" --headless=new --disable-gpu --hide-scrollbars --user-data-dir="$PROFILE" \
      --window-size=${VW},900 --virtual-time-budget=8000 --dump-dom "$URL" 2>/dev/null \
    | grep -o 'data-page-height="[0-9]*"' | head -1 | grep -o '[0-9]*' || true)
H=${H:-844}
RAW="${OUT%.png}.raw.png"
"$CHROME" --headless=new --disable-gpu --hide-scrollbars --user-data-dir="$PROFILE" \
  --window-size=${VW},${H} --force-device-scale-factor=${SCALE} \
  --virtual-time-budget=8000 --screenshot="$RAW" "$URL" >/dev/null 2>&1
rm -rf "$PROFILE"
CW=$((PW * SCALE)); CH=$((H * SCALE)); CX=$(((VW - PW) * SCALE))
sips -c "$CH" "$CW" --cropOffset 0 "$CX" "$RAW" --out "$OUT" >/dev/null 2>&1
rm -f "$RAW"
echo "rendered $OUT (${PW}x${H} @${SCALE}x, $THEME)"
