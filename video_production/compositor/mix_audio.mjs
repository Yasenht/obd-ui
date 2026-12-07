// خلط الصوت: التعليق + المؤثرات (مُركّبة + أصوات التنبيه الحقيقية للتطبيق من
// assets/sounds) + موسيقى أصلية مع خفض تلقائي تحت الكلام، ثم تطبيع -14 LUFS.
// الاستخدام: node mix_audio.mjs full|promo
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(here, '..', '..');
const OUT = path.resolve(here, '..', 'out');
const which = process.argv[2] || 'full';
const SR = 48000;
const { duration, cues } = JSON.parse(fs.readFileSync(path.join(OUT, `cues_${which}.json`), 'utf8'));
const voDir = path.join(OUT, 'audio', which === 'promo' ? 'vo_promo' : 'vo_full');
const sfxDir = path.join(OUT, 'audio', 'sfx');

// موسيقى ومؤثرات مركّبة بطول الفيديو
execFileSync('node', [path.join(here, 'audio_synth.mjs'), sfxDir, String(Math.ceil(duration + 2))]);
fs.renameSync(path.join(sfxDir, 'music_0.wav'), path.join(sfxDir, `music_${which}.wav`));

const cache = {};
function load(file, channels = 1) {
  const key = `${file}|${channels}`;
  if (cache[key]) return cache[key];
  const raw = execFileSync('ffmpeg', ['-v', 'error', '-i', file, '-f', 'f32le', '-ac', String(channels), '-ar', String(SR), '-'], { maxBuffer: 1 << 30 });
  const arr = new Float32Array(raw.buffer, raw.byteOffset, raw.byteLength / 4);
  cache[key] = Float32Array.from(arr);
  return cache[key];
}
const SOURCES = {
  tap: [path.join(sfxDir, 'sfx_tap.wav'), 0.30],
  pop: [path.join(sfxDir, 'sfx_pop.wav'), 0.30],
  whoosh: [path.join(sfxDir, 'sfx_whoosh.wav'), 0.55],
  connect: [path.join(sfxDir, 'sfx_connect.wav'), 0.45],
  scan_done: [path.join(sfxDir, 'sfx_scan_done.wav'), 0.45],
  notify: [path.join(sfxDir, 'sfx_notify.wav'), 0.40],
  rise: [path.join(sfxDir, 'sfx_rise.wav'), 0.55],
  impact: [path.join(sfxDir, 'sfx_impact.wav'), 0.65],
  // أصوات التنبيه الحقيقية للتطبيق (قناة الإشعارات الحرجة/التحذير)
  critical: [path.join(ROOT, 'assets', 'sounds', 'drivescope_critical.wav'), 0.50],
  warning: [path.join(ROOT, 'assets', 'sounds', 'drivescope_warning.wav'), 0.50],
};

const N = Math.ceil((duration + 0.5) * SR);
const voice = new Float32Array(N);
const sfx = new Float32Array(N);
function place(buf, src, at, gain) {
  const o = Math.round(at * SR);
  for (let i = 0; i < src.length && o + i < buf.length; i++) if (o + i >= 0) buf[o + i] += src[i] * gain;
}
for (const c of cues) {
  if (c.s === 'narr') { place(voice, load(path.join(voDir, c.file)), c.at, 1.0); continue; }
  const s = SOURCES[c.s];
  if (!s) { console.warn('unknown cue', c.s); continue; }
  place(sfx, load(s[0]), c.at, s[1] * (c.gain ?? 1));
}
// غلاف الكلام لخفض الموسيقى (ducking)
const env = new Float32Array(N);
let e = 0; const att = Math.exp(-1 / (0.06 * SR)), rel = Math.exp(-1 / (0.45 * SR));
for (let i = 0; i < N; i++) { const x = Math.abs(voice[i]); e = x > e ? att * e + (1 - att) * x : rel * e + (1 - rel) * x; env[i] = e; }
const music = load(path.join(sfxDir, `music_${which}.wav`), 2);
const L = new Float32Array(N), R = new Float32Array(N);
const base = 0.34, ducked = 0.12;
for (let i = 0; i < N; i++) {
  const talk = Math.min(1, env[i] / 0.02);
  const g = base - (base - ducked) * talk;
  const ml = music[2 * i] || 0, mr = music[2 * i + 1] || 0;
  L[i] = voice[i] * 0.95 + sfx[i] + ml * g;
  R[i] = voice[i] * 0.95 + sfx[i] + mr * g;
}
const interleaved = new Float32Array(N * 2);
for (let i = 0; i < N; i++) { interleaved[2 * i] = L[i]; interleaved[2 * i + 1] = R[i]; }
const rawPath = path.join(OUT, 'audio', `mix_${which}.f32`);
fs.writeFileSync(rawPath, Buffer.from(interleaved.buffer));
// تطبيع بمرحلتين إلى -14 LUFS و -1.5 dBTP
const probe = execFileSync('ffmpeg', ['-hide_banner', '-f', 'f32le', '-ar', String(SR), '-ac', '2', '-i', rawPath, '-af', 'loudnorm=I=-14:TP=-1.5:LRA=11:print_format=json', '-f', 'null', '-'], { stdio: ['ignore', 'pipe', 'pipe'] });
const m = JSON.parse(String(execFileSync('bash', ['-c', `ffmpeg -hide_banner -f f32le -ar ${SR} -ac 2 -i "${rawPath}" -af loudnorm=I=-14:TP=-1.5:LRA=11:print_format=json -f null - 2>&1 | sed -n '/^{/,/^}/p'`])));
void probe;
const final = path.join(OUT, 'audio', `mix_${which}.wav`);
execFileSync('ffmpeg', ['-v', 'error', '-y', '-f', 'f32le', '-ar', String(SR), '-ac', '2', '-i', rawPath, '-af',
  `loudnorm=I=-14:TP=-1.5:LRA=11:measured_I=${m.input_i}:measured_TP=${m.input_tp}:measured_LRA=${m.input_lra}:measured_thresh=${m.input_thresh}:offset=${m.target_offset}:linear=true,aresample=48000`,
  '-c:a', 'pcm_s16le', final]);
fs.unlinkSync(rawPath);
console.log('mixed', final, 'measured', m.input_i, 'LUFS →', -14);
