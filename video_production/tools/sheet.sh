#!/bin/bash
# ورقة معاينة: يضع لقطات متعددة جنباً إلى جنب (للمراجعة البصرية السريعة).
# الاستخدام: sheet.sh out.jpg shot1 shot2 ...   (أسماء بدون .png من out/shots)
out="$1"; shift
dir="$(cd "$(dirname "$0")/../out/shots" && pwd)"
inputs=(); filters=""; i=0
for n in "$@"; do inputs+=(-i "$dir/$n.png"); filters+="[$i:v]scale=-1:900,pad=iw+12:ih:0:0:white[v$i];"; i=$((i+1)); done
chain=""; for ((k=0;k<i;k++)); do chain+="[v$k]"; done
ffmpeg -v error -y "${inputs[@]}" -filter_complex "${filters}${chain}hstack=inputs=$i" -q:v 3 "$out"
echo "$out"
