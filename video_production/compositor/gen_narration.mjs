// يولّد التعليق الصوتي العربي من نص السكريبت بصوت النظام العربي (macOS: Majed)
// ويقيس مدة كل مقطع. يمكن استبدال الملفات الناتجة بتسجيل بشري بنفس الأسماء.
// الاستخدام: node gen_narration.mjs <narration.json> <outDir> [tempo]
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';

const [src, outDir, tempoArg] = process.argv.slice(2);
const tempo = Number(tempoArg || '1.12');
const lines = JSON.parse(fs.readFileSync(src, 'utf8'));
fs.mkdirSync(outDir, { recursive: true });
const voice = process.env.VOICE || 'Majed';
const result = [];
for (const l of lines) {
  const aiff = path.join(outDir, `${l.id}.aiff`);
  const wav = path.join(outDir, `${l.id}.wav`);
  // ملف بشري جاهز بنفس الاسم يُستخدم كما هو (human_<id>.wav)
  const human = path.join(outDir, `human_${l.id}.wav`);
  if (fs.existsSync(human)) {
    execFileSync('ffmpeg', ['-v', 'error', '-y', '-i', human, '-ar', '48000', '-ac', '1', wav]);
  } else {
    execFileSync('say', ['-v', voice, '-o', aiff, l.tts || l.ar]);
    // سرعة أوضح + إزالة الصمت الطرفي + تنعيم بسيط وتوحيد المستوى
    execFileSync('ffmpeg', ['-v', 'error', '-y', '-i', aiff, '-af',
      `atempo=${tempo},silenceremove=start_periods=1:start_threshold=-50dB,areverse,silenceremove=start_periods=1:start_threshold=-50dB,areverse,highpass=f=70,lowpass=f=9500,acompressor=threshold=-20dB:ratio=3:attack=5:release=80,loudnorm=I=-16:TP=-2:LRA=7`,
      '-ar', '48000', '-ac', '1', wav]);
    fs.unlinkSync(aiff);
  }
  const dur = Number(execFileSync('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', wav]).toString().trim());
  result.push({ ...l, file: path.basename(wav), duration: Math.round(dur * 1000) / 1000 });
  console.log(l.id, dur.toFixed(2) + 's');
}
fs.writeFileSync(path.join(outDir, 'narration.json'), JSON.stringify(result, null, 1));
console.log('total', result.reduce((a, b) => a + b.duration, 0).toFixed(1) + 's');
