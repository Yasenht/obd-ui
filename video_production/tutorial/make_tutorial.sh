#!/bin/bash
# يبني الفيديو التعريفي: الإطار الزمني ← الموسيقى ← تصيير الإطارات (Chrome بلا
# واجهة، على أجزاء متوازية) ← دمج الصوت وتطبيعه ← MP4 نهائي.
# الاستخدام: video_production/tutorial/make_tutorial.sh [parallel=4] [landscape|portrait]
#   portrait: نسخة الهاتف العمودية 1080×1920 بخلفية فاتحة.
set -euo pipefail
par="${1:-4}"; orient="${2:-landscape}"
here="$(cd "$(dirname "$0")" && pwd)"
vp="$(cd "$here/.." && pwd)"
out="$vp/out"; del="$vp/deliverables"
mkdir -p "$out/render" "$out/audio" "$del"
if [ "$orient" = portrait ]; then
  final="$del/DriveScope_TUTORIAL_AR_VERTICAL.mp4"; tl="$out/timeline_tutorial_portrait.json"; stage="$here/stage_portrait.html"; tag=tutorialp
  node "$here/build_timeline.mjs" portrait
else
  final="$del/DriveScope_TUTORIAL_AR.mp4"; tl="$out/timeline_tutorial.json"; stage="$here/stage.html"; tag=tutorial
  node "$here/build_timeline.mjs"
fi
node "$here/music.mjs" "$tl" "$out/audio/music_tutorial.wav"

dur=$(node -e "console.log(require('$tl').duration)")
seg=$(node -e "console.log(Math.ceil($dur / $par * 30) / 30)")
pids=(); parts=()
for ((i=0; i<par; i++)); do
  from=$(node -e "console.log(($i * $seg).toFixed(4))")
  to=$(node -e "console.log(Math.min($dur, ($i + 1) * $seg).toFixed(4))")
  part="$out/render/${tag}_part$i.mp4"; parts+=("$part")
  node "$vp/compositor/render.mjs" "$tl" --stage "$stage" \
    --video "$part" --from "$from" --to "$to" > "$out/render/${tag}_part$i.log" 2>&1 &
  pids+=($!)
done
for p in "${pids[@]}"; do wait "$p"; done
list="$out/render/${tag}_parts.txt"; : > "$list"
for p in "${parts[@]}"; do echo "file '$p'" >> "$list"; done
ffmpeg -v error -y -f concat -safe 0 -i "$list" -c copy "$out/render/${tag}_video.mp4"

# تطبيع الموسيقى بمرحلتين إلى -14 LUFS وذروة حقيقية -1.5 dBTP
m=$(ffmpeg -hide_banner -i "$out/audio/music_tutorial.wav" -af loudnorm=I=-14:TP=-1.5:LRA=11:print_format=json -f null - 2>&1 | sed -n '/^{/,/^}/p')
mi=$(echo "$m" | node -e "const j=JSON.parse(require('fs').readFileSync(0));console.log([j.input_i,j.input_tp,j.input_lra,j.input_thresh,j.target_offset].join(' '))")
read -r I TP LRA TH OFF <<< "$mi"
ffmpeg -v error -y -i "$out/render/${tag}_video.mp4" -i "$out/audio/music_tutorial.wav" \
  -map 0:v -map 1:a \
  -vf "scale=in_range=pc:out_range=tv,format=yuv420p" -c:v libx264 -preset medium -crf 17 \
  -color_range tv -colorspace bt709 -color_primaries bt709 -color_trc bt709 \
  -af "loudnorm=I=-14:TP=-1.5:LRA=11:measured_I=$I:measured_TP=$TP:measured_LRA=$LRA:measured_thresh=$TH:offset=$OFF:linear=true,aresample=48000" \
  -c:a aac -b:a 192k -t "$dur" \
  -metadata title="DriveScope — فيديو تعريفي" -metadata:s:a:0 language=ara \
  -movflags +faststart "$final"
echo "done: $final"
ffprobe -v error -show_entries format=duration:stream=codec_name,width,height,r_frame_rate -of compact "$final"
