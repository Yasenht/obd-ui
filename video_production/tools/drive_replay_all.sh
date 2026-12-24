#!/bin/bash
# يرسم المجسّم لكل فصول «وضع القيادة» بمحرّك التطبيق داخل Chrome، ثم يدمجه في اللقطات.
# الاستخدام: video_production/tools/drive_replay_all.sh [ch82 ch83 …] (افتراضياً كل engine_ch*.json)
set -euo pipefail
vp="$(cd "$(dirname "$0")/.." && pwd)"
out="$vp/out_drive"
logs=()
if [ $# -gt 0 ]; then for c in "$@"; do logs+=("$out/engine_$c.json"); done; else logs=("$out"/engine_ch*.json); fi
for log in "${logs[@]}"; do
  echo "== $(basename "$log")"
  ch=$(basename "$log" .json); n=${ch#engine_ch}
  # لقطات الواجهة الأصلية القديمة لهذا الفصل لا تُستعمل بعد إعادة الالتقاط.
  rm -f "$out/shots_ui/c${n}_"*.png "$out/garage_frames/c${n}_"*.png
  node "$vp/compositor/garage_replay.mjs" replay "$log" "$out/garage_frames"
  node "$vp/compositor/garage_composite.mjs" "$out" "$log" "$out/garage_frames"
done
