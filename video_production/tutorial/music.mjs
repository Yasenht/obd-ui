// موسيقى أصلية هادئة وملهمة بلا كلمات للفيديو التعريفي — مركّبة برمجياً بالكامل
// (لا عينات ولا مقاطع خارجية)، فلا قيود حقوق عليها.
//   80 نبضة/دقيقة (النبضة 0.75 ث، المازورة 3 ث) — كل انتقالات المشاهد تقع على نبضة.
//   تبدأ جملة موسيقية جديدة مع بداية كل قسم من أقسام الفيديو (من الإطار الزمني).
//   بيانو ناعم + أوتار هادئة + باص خفيف + نبضة منخفضة جداً، بداية ونهاية تدريجيتان.
// الاستخدام: node music.mjs <timeline.json> <out.wav>
import fs from 'node:fs';

const SR = 48000;
const BEAT = 0.75, BAR = BEAT * 4;
const [tlPath, outPath] = process.argv.slice(2);
const tl = JSON.parse(fs.readFileSync(tlPath, 'utf8'));
const DUR = tl.duration + 0.5;
const N = Math.ceil(DUR * SR);
const L = new Float32Array(N), R = new Float32Array(N);
const midi = (m) => 440 * Math.pow(2, (m - 69) / 12);

function rng(seed) { let s = seed >>> 0; return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; }; }
const rand = rng(2026);

// ---------- الأقسام: الافتتاح، ثم كل قسم من أقسام المحتوى، ثم الخاتمة ----------
const closeStart = tl.scenes[tl.scenes.length - 1].start;
const bounds = [0, ...tl.parts.map((p) => p.start), closeStart, tl.duration].filter((v, i, a) => i === 0 || v > a[i - 1] + 1e-6);
const segments = [];
for (let i = 0; i < bounds.length - 1; i++) segments.push({ start: bounds[i], end: bounds[i + 1], idx: i });

// ---------- التآلفات (ري الكبير) ----------
// كل تآلف: [الجذر للباص, نغمات الوسط للأوتار, نغمات البيانو للتتابع]
const CH = {
  D: [38, [62, 66, 69, 73], [62, 66, 69, 73, 76]],
  Bm: [35, [59, 62, 66, 69], [59, 62, 66, 69, 74]],
  G: [31, [59, 62, 66, 67], [55, 59, 62, 66, 71]],
  A: [33, [57, 61, 64, 69], [57, 61, 64, 69, 71]],
  Asus: [33, [57, 62, 64, 69], [57, 62, 64, 69, 71]],
  Em: [28, [59, 62, 64, 67], [55, 59, 64, 67, 71]],
  DF: [42, [57, 62, 66, 69], [57, 62, 66, 69, 74]],
  Fm: [42, [57, 61, 66, 69], [54, 57, 61, 66, 69]],
};
const PROGS = [
  ['D', 'Bm', 'G', 'Asus'],
  ['G', 'DF', 'Em', 'A'],
  ['Bm', 'G', 'D', 'A'],
  ['D', 'Fm', 'G', 'Asus'],
];
// جمل لحنية قصيرة (درجات من السلم، null = صمت) على أرباع المازورة
const MOTIFS = [
  [78, null, 76, 74, 76, null, null, null, 74, null, 73, 71, 73, null, null, null],
  [74, 76, 78, null, 81, null, 78, null, 76, null, 74, null, 76, null, null, null],
  [71, null, 73, 74, 76, null, 74, null, 73, null, 69, null, 71, null, null, null],
];

// ---------- مولّدات ----------
function addPiano(t0, m, vel, pan = 0) {
  const f0 = midi(m);
  const len = Math.min(4.5, 2.2 + 60 / f0 * 6);
  const n0 = Math.round(t0 * SR), n = Math.round(len * SR);
  const parts = 7, B = 0.00035;
  const gl = Math.cos((pan + 1) * Math.PI / 4), gr = Math.sin((pan + 1) * Math.PI / 4);
  for (let k = 1; k <= parts; k++) {
    const fk = k * f0 * Math.sqrt(1 + B * k * k);
    if (fk > 9000) break;
    const amp = vel * Math.pow(k, -1.25) * (k === 2 ? 0.8 : 1);
    const tau = 1.6 / (1 + 0.55 * (k - 1)) * (220 / Math.max(110, f0)) ** 0.35;
    const w = 2 * Math.PI * fk / SR;
    const ph = rand() * 6.283;
    for (let i = 0; i < n; i++) {
      const j = n0 + i; if (j >= N) break;
      const tt = i / SR;
      const env = Math.min(1, tt / 0.004) * Math.exp(-tt / tau) * (1 - Math.max(0, (tt - (len - 0.3)) / 0.3));
      const v = Math.sin(w * i + ph) * amp * env;
      L[j] += v * gl; R[j] += v * gr;
    }
  }
}

const padBufL = new Float32Array(N), padBufR = new Float32Array(N);
function addPad(t0, t1, notes, vel) {
  const n0 = Math.round(t0 * SR), n1 = Math.min(N, Math.round((t1 + 1.2) * SR));
  const att = 1.1, rel = 1.2, len = t1 - t0;
  for (const m of notes) {
    for (const [det, pan] of [[-0.07, -0.6], [0.0, 0], [0.07, 0.6]]) {
      const f = midi(m + det);
      let ph = rand();
      let lp = 0;
      const gl = Math.cos((pan + 1) * Math.PI / 4), gr = Math.sin((pan + 1) * Math.PI / 4);
      for (let j = n0; j < n1; j++) {
        const tt = (j - n0) / SR;
        ph += f / SR; if (ph >= 1) ph -= 1;
        const saw = ph * 2 - 1;
        lp += 0.035 * (saw - lp);
        const env = Math.min(1, tt / att) * (tt > len ? Math.max(0, 1 - (tt - len) / rel) : 1);
        const v = lp * env * vel * 0.33;
        padBufL[j] += v * gl; padBufR[j] += v * gr;
      }
    }
  }
}

function addBass(t0, m, len, vel) {
  const f = midi(m);
  const n0 = Math.round(t0 * SR), n = Math.round((len + 0.4) * SR);
  for (let i = 0; i < n; i++) {
    const j = n0 + i; if (j >= N) break;
    const tt = i / SR;
    const env = Math.min(1, tt / 0.02) * Math.exp(-tt / 1.8) * (tt > len ? Math.max(0, 1 - (tt - len) / 0.4) : 1);
    const v = (Math.sin(2 * Math.PI * f * tt) + 0.25 * Math.sin(4 * Math.PI * f * tt)) * env * vel;
    L[j] += v; R[j] += v;
  }
}

function addPulse(t0, vel) { // نبضة منخفضة جداً على أول المازورة
  const n0 = Math.round(t0 * SR), n = Math.round(0.6 * SR);
  for (let i = 0; i < n; i++) {
    const j = n0 + i; if (j >= N) break;
    const tt = i / SR;
    const f = 52 + 40 * Math.exp(-tt * 25);
    const v = Math.sin(2 * Math.PI * f * tt) * Math.exp(-tt * 7) * vel;
    L[j] += v; R[j] += v;
  }
}

function addSwell(t0, vel) { // نفَس هوائي ناعم قبل بداية القسم
  const len = 1.5, n0 = Math.round((t0 - len) * SR), n = Math.round(len * SR);
  let lp = 0;
  for (let i = 0; i < n; i++) {
    const j = n0 + i; if (j < 0 || j >= N) continue;
    const k = i / n;
    lp += 0.04 * ((rand() * 2 - 1) - lp);
    const v = lp * Math.pow(k, 2.2) * vel;
    L[j] += v; R[j] += v * 0.9;
  }
}

// ---------- التأليف ----------
for (const seg of segments) {
  const isIntro = seg.idx === 0;
  const isOutro = seg.start >= closeStart - 1e-6;
  const prog = PROGS[isIntro ? 0 : isOutro ? 0 : (seg.idx + 1) % PROGS.length];
  const energy = isIntro ? 0.55 : isOutro ? 1.0 : 0.72 + 0.18 * Math.sin(seg.idx * 1.7);
  if (seg.idx > 0) addSwell(seg.start, 0.05 * energy);
  let bar = 0;
  for (let t = seg.start; t < seg.end - 1e-6; t += BAR, bar++) {
    const barEnd = Math.min(seg.end, t + BAR);
    const chord = CH[prog[bar % 4]];
    const [root, padNotes, arp] = chord;
    addPad(t, barEnd, padNotes, 0.04 * (0.8 + 0.4 * energy));
    addBass(t, root, (barEnd - t) * 0.95, 0.045 * energy);
    if (!isIntro) addPulse(t, 0.028 * energy);
    // البيانو: تآلف في الافتتاح، وتتابع ثُمني هادئ في بقية الأقسام
    if (isIntro) {
      if (t + 0.01 < barEnd) arp.slice(0, 4).forEach((m, k) => addPiano(t + k * 0.06, m, 0.06, -0.3 + k * 0.2));
    } else {
      const pattern = [0, 2, 1, 3, 4, 3, 2, 1];
      for (let s = 0; s < 8; s++) {
        const at = t + s * BEAT / 2;
        if (at >= barEnd - 1e-6) break;
        const m = arp[pattern[s] % arp.length];
        const accent = s === 0 ? 1.15 : s % 2 ? 0.78 : 0.92;
        addPiano(at, m, 0.062 * accent * (0.85 + 0.3 * energy), s % 2 ? 0.25 : -0.25);
      }
      // لحن قصير على الجملة الثانية من كل قسم طويل، وفي الخاتمة
      const motif = MOTIFS[seg.idx % MOTIFS.length];
      if ((bar % 8 >= 4 && seg.end - seg.start > 20) || isOutro) {
        for (let q = 0; q < 4; q++) {
          const note = motif[(bar % 4) * 4 + q];
          const at = t + q * BEAT;
          if (note && at < barEnd - 1e-6) addPiano(at, note, 0.075 * energy, 0.1);
        }
      }
    }
  }
}

// ---------- مزج + صدى (Freeverb مبسّط) ----------
function reverb(inp, combs, allp, fb = 0.84, damp = 0.25) {
  const out = new Float32Array(inp.length);
  const cs = combs.map((d) => ({ b: new Float32Array(d), i: 0, z: 0 }));
  const as = allp.map((d) => ({ b: new Float32Array(d), i: 0 }));
  for (let n = 0; n < inp.length; n++) {
    const x = inp[n] * 0.2;
    let y = 0;
    for (const c of cs) {
      const o = c.b[c.i];
      c.z = o * (1 - damp) + c.z * damp;
      c.b[c.i] = x + c.z * fb;
      c.i = (c.i + 1) % c.b.length;
      y += o;
    }
    for (const a of as) {
      const o = a.b[a.i];
      const v = y + o * 0.5;
      a.b[a.i] = v;
      a.i = (a.i + 1) % a.b.length;
      y = o - v * 0.5;
    }
    out[n] = y;
  }
  return out;
}
const sc = SR / 44100;
const combsL = [1116, 1188, 1277, 1356, 1422, 1491].map((d) => Math.round(d * sc));
const combsR = combsL.map((d) => d + Math.round(23 * sc));
const allps = [556, 441, 341].map((d) => Math.round(d * sc));
const dryL = new Float32Array(N), dryR = new Float32Array(N);
for (let i = 0; i < N; i++) { dryL[i] = L[i] + padBufL[i]; dryR[i] = R[i] + padBufR[i]; }
// تمرير عالٍ لطيف عند 45 هرتز: يزيل الطنين المنخفض جداً دون أن يفقد الباص دفئه
for (const ch of [dryL, dryR]) {
  const a = Math.exp(-2 * Math.PI * 45 / SR);
  let x1 = 0, y1 = 0;
  for (let i = 0; i < N; i++) { const y = a * (y1 + ch[i] - x1); x1 = ch[i]; y1 = y; ch[i] = y; }
}
const wetL = reverb(dryL, combsL, allps), wetR = reverb(dryR, combsR, allps);
let peak = 0;
for (let i = 0; i < N; i++) {
  const t = i / SR;
  const fade = Math.min(1, t / 3) * Math.min(1, Math.max(0, (tl.duration - t) / 4));
  L[i] = (dryL[i] * 0.78 + wetL[i] * 0.55) * fade;
  R[i] = (dryR[i] * 0.78 + wetR[i] * 0.55) * fade;
  peak = Math.max(peak, Math.abs(L[i]), Math.abs(R[i]));
}
const g = 0.89 / peak;
const buf = Buffer.alloc(44 + N * 4);
buf.write('RIFF', 0); buf.writeUInt32LE(36 + N * 4, 4); buf.write('WAVE', 8);
buf.write('fmt ', 12); buf.writeUInt32LE(16, 16); buf.writeUInt16LE(1, 20); buf.writeUInt16LE(2, 22);
buf.writeUInt32LE(SR, 24); buf.writeUInt32LE(SR * 4, 28); buf.writeUInt16LE(4, 32); buf.writeUInt16LE(16, 34);
buf.write('data', 36); buf.writeUInt32LE(N * 4, 40);
for (let i = 0; i < N; i++) {
  buf.writeInt16LE(Math.round(Math.max(-1, Math.min(1, L[i] * g)) * 32767), 44 + i * 4);
  buf.writeInt16LE(Math.round(Math.max(-1, Math.min(1, R[i] * g)) * 32767), 46 + i * 4);
}
fs.writeFileSync(outPath, buf);
console.log(`music ${DUR.toFixed(1)}s, ${segments.length} sections → ${outPath}`);
