// مولّد الموسيقى والمؤثرات الصوتية الأصلية لفيديو driveScop.
// كل الأصوات هنا مُركّبة برمجياً (لا عينات خارجية) => بلا قيود حقوق.
// الاستخدام: node audio_synth.mjs <outDir> <musicSeconds> [<musicSeconds2> ...]

import fs from 'node:fs';
import path from 'node:path';

const SR = 48000;

function writeWav(file, left, right = left) {
  const n = left.length;
  const buf = Buffer.alloc(44 + n * 4);
  buf.write('RIFF', 0); buf.writeUInt32LE(36 + n * 4, 4); buf.write('WAVE', 8);
  buf.write('fmt ', 12); buf.writeUInt32LE(16, 16); buf.writeUInt16LE(1, 20);
  buf.writeUInt16LE(2, 22); buf.writeUInt32LE(SR, 24); buf.writeUInt32LE(SR * 4, 28);
  buf.writeUInt16LE(4, 32); buf.writeUInt16LE(16, 34); buf.write('data', 36);
  buf.writeUInt32LE(n * 4, 40);
  for (let i = 0; i < n; i++) {
    const l = Math.max(-1, Math.min(1, left[i]));
    const r = Math.max(-1, Math.min(1, right[i]));
    buf.writeInt16LE(Math.round(l * 32767), 44 + i * 4);
    buf.writeInt16LE(Math.round(r * 32767), 46 + i * 4);
  }
  fs.writeFileSync(file, buf);
}

// مولّد أرقام عشوائية ثابت البذرة (نتيجة قابلة للإعادة).
function rng(seed) {
  let s = seed >>> 0;
  return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296 * 2 - 1; };
}

const midi = (m) => 440 * Math.pow(2, (m - 69) / 12);

class OnePole { constructor(c) { this.c = c; this.z = 0; } run(x) { this.z += this.c * (x - this.z); return this.z; } }

function normalize(arr, peak = 0.89) {
  let m = 0; for (const v of arr) m = Math.max(m, Math.abs(v));
  if (m > 0) for (let i = 0; i < arr.length; i++) arr[i] *= peak / m;
  return arr;
}

// تردد بسيط (reverb) بخطوط تأخير متوازية.
function reverb(input, mix = 0.25, seconds = [0.0297, 0.0371, 0.0411, 0.0437], fb = 0.78) {
  const out = new Float32Array(input.length);
  const lines = seconds.map((s) => ({ buf: new Float32Array(Math.round(s * SR * 3)), i: 0, lp: new OnePole(0.35) }));
  for (let n = 0; n < input.length; n++) {
    let wet = 0;
    for (const l of lines) {
      const y = l.buf[l.i];
      l.buf[l.i] = input[n] + l.lp.run(y) * fb;
      l.i = (l.i + 1) % l.buf.length;
      wet += y;
    }
    out[n] = input[n] * (1 - mix) + (wet / lines.length) * mix;
  }
  return out;
}

// ---------------------------------------------------------------------------
// الموسيقى: خلفية إلكترونية هادئة بطابع تقني (≈ 96 BPM)، تقدّم كوردات
// Am9 – Fmaj7 – C(add9) – G6 مع باص نابض وإيقاع خفيف ونغمات متتابعة.
// ---------------------------------------------------------------------------
function music(seconds, seed = 7, { intensity = 1 } = {}) {
  const n = Math.round(seconds * SR);
  const L = new Float32Array(n), R = new Float32Array(n);
  const bpm = 96, beat = 60 / bpm, bar = beat * 4;
  const chords = [
    [57, 60, 64, 67, 71], // Am9
    [53, 57, 60, 64, 67], // Fmaj9
    [48, 55, 60, 62, 64], // Cadd9
    [55, 59, 62, 64, 67], // G6
  ];
  const roots = [45, 41, 48, 43];
  const rand = rng(seed);
  const pad = new Float32Array(n), bass = new Float32Array(n), drums = new Float32Array(n), arp = new Float32Array(n);
  // pad
  const padLp = new OnePole(0.02);
  const phases = new Float64Array(16);
  for (let i = 0; i < n; i++) {
    const t = i / SR;
    const ci = Math.floor(t / bar) % 4;
    const tin = (t % bar) / bar;
    const env = Math.min(1, tin * 6) * (1 - Math.max(0, tin - 0.9) * 4);
    let s = 0, k = 0;
    for (const m of chords[ci]) {
      for (const det of [-0.06, 0.06]) {
        const f = midi(m + det);
        phases[k] = (phases[k] + f / SR) % 1;
        s += (phases[k] * 2 - 1) * 0.5 + Math.sin(phases[k] * 2 * Math.PI) * 0.5;
        k++;
      }
    }
    const lfo = 0.012 + 0.01 * Math.sin(t * 0.35);
    padLp.c = lfo;
    pad[i] = padLp.run(s) * 0.12 * (0.55 + 0.45 * env);
  }
  // bass (نبضة على كل نصف نبضة)
  let bph = 0;
  for (let i = 0; i < n; i++) {
    const t = i / SR;
    const ci = Math.floor(t / bar) % 4;
    const tb = t % (beat / 2);
    const env = Math.exp(-tb * 7);
    bph = (bph + midi(roots[ci] - 12) / SR) % 1;
    bass[i] = Math.sin(bph * 2 * Math.PI) * env * 0.30;
  }
  // drums: kick on 1 & 3، hat on 8ths، clap خفيف على 2 & 4
  const hatLp = new OnePole(0.6);
  for (let i = 0; i < n; i++) {
    const t = i / SR;
    const inBeat = t % beat;
    const beatIdx = Math.floor(t / beat) % 4;
    let d = 0;
    if (beatIdx === 0 || beatIdx === 2) {
      const f = 48 + 90 * Math.exp(-inBeat * 30);
      d += Math.sin(2 * Math.PI * f * inBeat) * Math.exp(-inBeat * 9) * 0.55;
    }
    const inHalf = t % (beat / 2);
    const noise = rand();
    d += (noise - hatLp.run(noise)) * Math.exp(-inHalf * 60) * 0.035;
    if (beatIdx === 1 || beatIdx === 3) d += noise * Math.exp(-inBeat * 25) * 0.05;
    drums[i] = d * intensity;
  }
  // arp: نغمات متتابعة رقيقة من الكورد الحالي على أرباع النبضة
  let aph = 0;
  for (let i = 0; i < n; i++) {
    const t = i / SR;
    const ci = Math.floor(t / bar) % 4;
    const step = Math.floor(t / (beat / 2));
    const notes = chords[ci];
    const m = notes[(step * 3) % notes.length] + 12;
    const ts = t % (beat / 2);
    aph = (aph + midi(m) / SR) % 1;
    const tri = 1 - 4 * Math.abs(aph - 0.5);
    arp[i] = tri * Math.exp(-ts * 6) * 0.06 * intensity;
  }
  const padR = reverb(pad, 0.35);
  const arpR = reverb(arp, 0.45, [0.0331, 0.0389, 0.0447, 0.0513], 0.82);
  for (let i = 0; i < n; i++) {
    const t = i / SR;
    const fade = Math.min(1, t / 3) * Math.min(1, (seconds - t) / 4);
    const pan = 0.5 + 0.25 * Math.sin(t * 0.9);
    L[i] = (padR[i] + bass[i] + drums[i] + arpR[i] * (1 - pan) * 1.4) * fade;
    R[i] = (padR[i] * 0.98 + bass[i] + drums[i] + arpR[i] * pan * 1.4) * fade;
  }
  // تطبيع مشترك
  let m = 0; for (let i = 0; i < n; i++) m = Math.max(m, Math.abs(L[i]), Math.abs(R[i]));
  for (let i = 0; i < n; i++) { L[i] *= 0.85 / m; R[i] *= 0.85 / m; }
  return [L, R];
}

// ---------------------------------------------------------------------------
// المؤثرات
// ---------------------------------------------------------------------------
function tone(seconds, fn) { const n = Math.round(seconds * SR); const a = new Float32Array(n); for (let i = 0; i < n; i++) a[i] = fn(i / SR, i); return a; }

function sfxTap() {
  const r = rng(3); const lp = new OnePole(0.5);
  return normalize(tone(0.06, (t) => Math.sin(2 * Math.PI * 1900 * t) * Math.exp(-t * 90) * 0.6 + lp.run(r()) * Math.exp(-t * 160) * 0.5), 0.5);
}
function sfxWhoosh() {
  const r = rng(11); let z = 0;
  return normalize(tone(0.55, (t) => { const c = 0.02 + 0.25 * Math.sin(Math.PI * t / 0.55); z += c * (r() - z); return z * Math.sin(Math.PI * t / 0.55); }), 0.45);
}
function chime(notes, spacing, decay = 3.2, len = 1.4) {
  return normalize(tone(len, (t) => {
    let s = 0;
    notes.forEach((m, k) => { const t0 = t - k * spacing; if (t0 >= 0) { const f = midi(m); s += (Math.sin(2 * Math.PI * f * t0) + 0.3 * Math.sin(4 * Math.PI * f * t0)) * Math.exp(-t0 * decay) * Math.min(1, t0 * 400); } });
    return s;
  }), 0.6);
}
const sfxConnect = () => reverb(chime([76, 83], 0.11, 4.5, 1.0), 0.3);
const sfxScanDone = () => reverb(chime([72, 76, 79, 84], 0.09, 3.5, 1.6), 0.3);
const sfxNotify = () => reverb(chime([81, 88], 0.08, 6, 0.9), 0.25);
const sfxPop = () => normalize(tone(0.12, (t) => Math.sin(2 * Math.PI * (500 + 900 * Math.exp(-t * 40)) * t) * Math.exp(-t * 30)), 0.35);
function sfxRise() { // صعود ناعم للافتتاحية والشعار
  return reverb(normalize(tone(2.2, (t) => { const f = 110 * Math.pow(2, t * 1.4); return (Math.sin(2 * Math.PI * f * t) * 0.4 + Math.sin(2 * Math.PI * f * 1.5 * t) * 0.2) * Math.pow(t / 2.2, 2) * Math.exp(-Math.max(0, t - 2.0) * 30); }), 0.55), 0.4);
}
function sfxImpact() { // ضربة ناعمة للشعار
  const r = rng(5); const lp = new OnePole(0.05);
  return reverb(normalize(tone(2.5, (t) => Math.sin(2 * Math.PI * (40 + 60 * Math.exp(-t * 8)) * t) * Math.exp(-t * 2.2) * 0.9 + lp.run(r()) * Math.exp(-t * 4) * 0.5), 0.8), 0.45);
}

const outDir = process.argv[2];
fs.mkdirSync(outDir, { recursive: true });
const sfx = { tap: sfxTap, whoosh: sfxWhoosh, connect: sfxConnect, scan_done: sfxScanDone, notify: sfxNotify, pop: sfxPop, rise: sfxRise, impact: sfxImpact };
for (const [name, fn] of Object.entries(sfx)) writeWav(path.join(outDir, `sfx_${name}.wav`), fn());
for (const [i, secArg] of process.argv.slice(3).entries()) {
  const sec = Number(secArg);
  const [L, R] = music(sec, 7 + i, { intensity: i === 0 ? 1 : 1.15 });
  writeWav(path.join(outDir, `music_${i}.wav`), L, R);
}
console.log('audio written to', outDir);
