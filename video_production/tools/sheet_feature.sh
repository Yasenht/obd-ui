#!/bin/bash
# ورقة معاينة لفيديوهات حالات الميزات (FEATURE=health …): sheet_v2.sh out.jpg shot1 shot2 ... (من out_${FEATURE:-scan}/shots)
out="$1"; shift
dir="$(cd "$(dirname "$0")/../out_${FEATURE:-scan}/shots" && pwd)"
inputs=(); filters=""; i=0
for n in "$@"; do [ -f "$dir/$n.png" ] || { echo "missing $n" >&2; continue; }; inputs+=(-i "$dir/$n.png"); filters+="[$i:v]scale=-1:700,pad=iw+10:ih:0:0:white[v$i];"; i=$((i+1)); done
chain=""; for ((k=0;k<i;k++)); do chain+="[v$k]"; done
ffmpeg -v error -y "${inputs[@]}" -filter_complex "${filters}${chain}hstack=inputs=$i" -q:v 4 "$out"
echo "$out"
