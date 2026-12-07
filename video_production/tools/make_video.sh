#!/bin/bash
# يبني فيديو driveScop من اللقطات الملتقطة: الإطار الزمني ← الصوت ← تصيير
# الإطارات (Chrome بلا واجهة، على أجزاء متوازية) ← دمج الصوت والترجمة.
# الاستخدام: tools/make_video.sh full|promo [parallel=3]
set -euo pipefail
which="${1:-full}"; par="${2:-3}"
here="$(cd "$(dirname "$0")/.." && pwd)"
comp="$here/compositor"; out="$here/out"; del="$here/deliverables"
mkdir -p "$out/render" "$del"
case "$which" in
  full)  final="$del/driveScop_FULL_DEMO.mp4" ;;
  promo) final="$del/driveScop_PROMOTIONAL_VIDEO.mp4" ;;
esac

node "$comp/build_timeline.mjs" "$which"
node "$comp/mix_audio.mjs" "$which"

dur=$(node -e "console.log(require('$out/timeline_$which.json').duration)")
seg=$(node -e "console.log(Math.ceil($dur / $par * 30) / 30)")
pids=(); parts=()
for ((i=0; i<par; i++)); do
  from=$(node -e "console.log(($i * $seg).toFixed(4))")
  to=$(node -e "console.log(Math.min($dur, ($i + 1) * $seg).toFixed(4))")
  part="$out/render/${which}_part$i.mp4"; parts+=("$part")
  node "$comp/render.mjs" "$out/timeline_$which.json" --video "$part" --from "$from" --to "$to" > "$out/render/${which}_part$i.log" 2>&1 &
  pids+=($!)
done
for p in "${pids[@]}"; do wait "$p"; done
list="$out/render/${which}_parts.txt"; : > "$list"
for p in "${parts[@]}"; do echo "file '$p'" >> "$list"; done
ffmpeg -v error -y -f concat -safe 0 -i "$list" -c copy "$out/render/${which}_video.mp4"

ffmpeg -v error -y -i "$out/render/${which}_video.mp4" -i "$out/audio/mix_$which.wav" \
  -i "$out/subs/${which}_ar.srt" -i "$out/subs/${which}_en.srt" \
  -map 0:v -map 1:a -map 2 -map 3 -c:v copy -c:a aac -b:a 192k -t "$dur" \
  -c:s mov_text -metadata:s:s:0 language=ara -metadata:s:s:0 title="العربية" \
  -metadata:s:s:1 language=eng -metadata:s:s:1 title="English" \
  -metadata title="driveScop — Your Car. Understood." -movflags +faststart "$final"
base="${final%.mp4}"
cp "$out/subs/${which}_ar.srt" "${base}_ar.srt"
cp "$out/subs/${which}_en.srt" "${base}_en.srt"
echo "done: $final"
ffprobe -v error -show_entries format=duration:stream=codec_name,width,height,r_frame_rate -of compact "$final"
