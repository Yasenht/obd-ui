// فيديوهات حالات الميزات (الصحة، خط الأساس، المزامنة، الأعطال…): نسخة عامة من
// build_timeline_scan.mjs. تقرأ scenes_<name>.mjs وstoryboard_<name>.mjs وسجلات
// out_<name>/manifest_ch*.json، وتكتب out_<name>/timeline_<name>.json.
// الاستخدام: node video_production/tutorial/build_timeline_feature.mjs <name>
// الاستخدام: node video_production/tutorial/build_timeline_v2.mjs
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const NAME = process.argv.slice(2).find((a) => a !== 'portrait');
if (!NAME) throw new Error('usage: build_timeline_feature.mjs <name>');
const { SCENES } = await import(`./scenes_${NAME}.mjs`);
const { BEATS, BRAND } = await import(`./storyboard_${NAME}.mjs`);
import { timeline as timeScenes, stepLabel, fmt } from './timing.mjs';
const RECTS = {};

const here = path.dirname(fileURLToPath(import.meta.url));
const OUT = path.resolve(here, '..', `out_${NAME}`);
const r3 = (x) => Math.round(x * 1000) / 1000;
// الوضع العمودي (للهاتف 1080×1920): node build_timeline.mjs portrait
const PORTRAIT = process.argv.includes('portrait');
const SIZE = PORTRAIT ? { w: 1080, h: 1920 } : { w: 1920, h: 1080 };
const PHONE = PORTRAIT ? { x: 540, top: 670, s: 1.17 } : { x: 560, y: 548, s: 1 };
// موضع الهاتف وحجمه: في الوضع العمودي تثبت حافته العليا تحت لوحة النص ويكبر نحو الأسفل
const placeAt = (s) => (PORTRAIT ? { x: PHONE.x, y: r3(PHONE.top + 452.5 * s) } : { x: PHONE.x, y: PHONE.y });
const LEAD = 1.0; // يظهر النص أولاً ثم تبدأ حركة الهاتف
const warn = [];

// ---- فهرسة سجلات الالتقاط ----
const index = {}; const rects = { ...RECTS };
for (const f of fs.readdirSync(OUT).filter((f) => /^manifest_ch\d+\.json$/.test(f)).sort()) {
  const m = JSON.parse(fs.readFileSync(path.join(OUT, f), 'utf8'));
  let lastTap = null;
  for (const e of m.entries) {
    if (e.type === 'tap') { lastTap = e; continue; }
    if (e.type === 'rect') { if (!RECTS[e.label]) rects[e.label] = e.rect; continue; }
    if (e.type === 'error') { warn.push(`capture error ${m.chapter}: ${e.step} — ${e.error}`); continue; }
    index[e.name] = { ...e, tap: lastTap, chapter: m.chapter };
    lastTap = null;
  }
}
const exists = (rel) => fs.existsSync(path.join(OUT, rel));

function resolveBeat(raw) {
  const b = typeof raw === 'string' ? { n: raw } : { ...raw };
  const e = index[b.n];
  if (!e) { warn.push(`missing beat ${b.n}`); return null; }
  if (b.last && e.type === 'frames') return { ...b, kind: 'still', file: e.files[e.files.length - 1], tap: null };
  if (b.first && e.type === 'frames') return { ...b, kind: 'still', file: e.files[0], tap: null };
  if (e.type === 'frames') {
    const files = e.files.filter(exists);
    if (!files.length) { warn.push(`no frames on disk ${b.n}`); return null; }
    const base = b.speed ?? (/scroll|seek|_up$|_down$|_top$|_back$/.test(b.n) ? 0.85 : 1);
    return { ...b, kind: 'frames', files, fps: e.fps, speed: base, tap: b.notap ? null : e.tap };
  }
  if (!exists(e.file)) { warn.push(`missing file ${e.file}`); return null; }
  return { ...b, kind: 'still', file: e.file, tap: b.notap ? null : e.tap };
}

function expandSeeks(list) {
  const out = [];
  for (const raw of list) {
    const n = typeof raw === 'string' ? raw : raw.n;
    const isFrames = index[n] && index[n].type === 'frames' && !(typeof raw === 'object' && (raw.last || raw.first));
    if (isFrames) for (let k = 0; index[`${n}_seek${k}`]; k++) out.push(`${n}_seek${k}`);
    out.push(raw);
  }
  return out;
}

const timed = timeScenes(SCENES);
const contentParts = [];
for (const s of SCENES) if (!['المقدمة', 'الخاتمة'].includes(s.part) && !contentParts.includes(s.part)) contentParts.push(s.part);

let prevLastImage = null;
const scenes = [];
for (const sc of timed) {
  const D = sc.dur;
  const scene = { id: sc.id, start: r3(sc.start), end: r3(sc.end) };
  const pi = contentParts.indexOf(sc.part);
  if (pi >= 0) scene.partIdx = pi;
  const board = BEATS[sc.id];
  if (sc.layout !== 'brand' && !board?.trio) {
    scene.panel = { kicker: sc.kicker || '', step: stepLabel(sc.step), title: sc.title, body: sc.body };
    scene.badge = true;
  }

  // ---- هاتف واحد ----
  if (board && board.beats) {
    const beats = expandSeeks(board.beats).map(resolveBeat).filter(Boolean);
    if (!beats.length) { warn.push(`${sc.id}: no beats available`); scenes.push(scene); continue; }
    const startsWithFrames = beats[0].kind === 'frames';
    const lead = startsWithFrames ? LEAD : 0;
    let fixed = beats.filter((b) => b.kind === 'frames').reduce((a, b) => a + b.files.length / b.fps / b.speed, 0);
    const sumW = beats.filter((b) => b.kind === 'still').reduce((a, b) => a + (b.w ?? 1), 0);
    const avail = D - lead - 0.15;
    const minStill = sumW * 0.6;
    if (fixed > 0 && fixed + minStill > avail) {
      const f = fixed / Math.max(0.5, avail - minStill);
      for (const b of beats) if (b.kind === 'frames') b.speed *= f;
      if (f > 2.2) warn.push(`${sc.id}: frames sped up ×${f.toFixed(2)}`);
      fixed = beats.filter((b) => b.kind === 'frames').reduce((a, b) => a + b.files.length / b.fps / b.speed, 0);
    }
    const unit = sumW ? (avail - fixed) / sumW : 0;
    const screens = []; const taps = []; const highlights = []; const keys = [];
    const drift = (t) => {
      const ry = r3((PORTRAIT ? 0.5 : 1) * (6 - 4 * (t / D)));
      const sc = r3(PHONE.s * (1 + 0.025 * (t / D)));
      return { ry, s: sc, ...placeAt(sc) };
    };
    keys.push({ at: 0, ...drift(0), zs: 1, zx: 195, zy: 422 });
    let t = 0;
    if (board.beats[0] && typeof board.beats[0] === 'object' && board.beats[0].xin && prevLastImage) {
      screens.push({ at: 0, src: prevLastImage });
    }
    const xin = screens.length > 0;
    if (lead) { screens.push({ at: r3(xin ? 0.01 : 0), src: beats[0].files[0], xfade: xin ? 0.7 : undefined, light: !!beats[0].light }); t = lead; }
    beats.forEach((b, i) => {
      const dur = b.kind === 'frames' ? b.files.length / b.fps / b.speed : (b.w ?? 1) * unit;
      const at = r3(i === 0 && xin && !lead ? 0.01 : t);
      const xf = i === 0 && xin && !lead ? 0.7 : b.xfade;
      if (b.kind === 'frames') screens.push({ at, frames: b.files, fps: r3(b.fps * b.speed), light: !!b.light });
      else screens.push({ at, src: b.file, xfade: xf, crop: b.crop, light: !!b.light });
      if (b.tap && (i > 0 || lead || !xin)) taps.push({ at: r3(t + 0.02), x: b.tap.x, y: b.tap.y });
      if (b.hl) {
        const rect = Array.isArray(b.hl) ? b.hl : rects[b.hl];
        if (rect && dur > 1.0) highlights.push({ from: r3(t + 0.45), to: r3(t + dur - 0.3), rect });
        else if (!rect) warn.push(`${sc.id}: no rect '${b.hl}'`);
      }
      const z = b.zoom;
      if (z && dur > 1.6) {
        const [, zy, zsRaw] = z;
        // في الوضع العمودي لا يتجاوز الهاتف المكبَّر أسفل الإطار
        const zs = Math.min(zsRaw, PORTRAIT ? (1905 - PHONE.top) / (905 * PHONE.s * 1.025) : 1.3);
        const push = (tt, k) => {
          if (PORTRAIT) {
            const d = drift(tt);
            const sc = r3(d.s * (1 + (zs - 1) * k));
            return { ...placeAt(sc), s: sc, ry: r3(d.ry * (1 - 0.7 * k)) };
          }
          const d = drift(tt);
          const s = r3(d.s * (1 + (zs - 1) * k));
          const offset = zy * 875 / 844 + 15 - 452.5;
          let y = 540 - s * offset;
          y = Math.max(1030 - s * 452.5, Math.min(50 + s * 452.5, y));
          y = PHONE.y + (y - PHONE.y) * k;
          return { x: r3(PHONE.x + 30 * k), y: r3(y), s, ry: r3(d.ry * (1 - 0.7 * k)) };
        };
        const a = t + Math.min(0.4, dur * 0.15), bIn = a + Math.min(1.2, dur * 0.35), bOut = t + dur - Math.min(0.9, dur * 0.25);
        keys.push({ at: r3(a), ...push(a, 0) });
        keys.push({ at: r3(bIn), ...push(bIn, 1), dur: r3(bIn - a) });
        keys.push({ at: r3(bOut), ...push(bOut, 1), dur: r3(bOut - bIn), ease: 'linear' });
        keys.push({ at: r3(t + dur), ...push(t + dur, 0), dur: r3(t + dur - bOut) });
      }
      t += dur;
    });
    keys.push({ at: r3(D), ...drift(D), zs: 1, dur: r3(Math.max(0.01, D - keys[keys.length - 1].at)), ease: 'linear' });
    keys.sort((a, b) => a.at - b.at);
    const lastB = beats[beats.length - 1];
    prevLastImage = lastB.kind === 'frames' ? lastB.files[lastB.files.length - 1] : lastB.file;
    scene.phones = [{ screens, camera: keys, taps, highlights }];
  }

  // ---- ثلاثة هواتف ----
  if (board && board.trio) {
    const pos = PORTRAIT ? [[856, 1250, -6], [540, 1240, 0], [224, 1250, 6]] : [[1450, 600, -10], [960, 590, 0], [470, 600, 10]]; // من اليمين إلى اليسار
    const until = board.trioUntil ?? D;
    scene.phones = board.trio.map(([name, label], i) => {
      const e = index[name];
      if (!e) warn.push(`${sc.id}: missing ${name}`);
      const file = e ? (e.type === 'frames' ? e.files[e.files.length - 1] : e.file) : '';
      const s0 = PORTRAIT ? 0.68 : 0.72;
      return {
        screens: [{ at: 0, src: file }],
        camera: [{ at: 0, x: pos[i][0], y: pos[i][1], s: s0, ry: pos[i][2], zs: 1 },
          { at: r3(until), x: pos[i][0], y: pos[i][1] - 8, s: s0 + 0.02, ry: pos[i][2] * 0.6, zs: 1, dur: r3(until), ease: 'linear' }],
        enterFrom: (1 - i) * 50, phase: i * 1.3, enterDelay: 0.25 + 0.2 * i, label,
        exitAt: board.trioUntil ? r3(until) : undefined,
      };
    });
    const [first, ...rest] = sc.body.split(/(?<=\.)\s+/);
    scene.top = { title: sc.title, body: board.trioUntil ? first : sc.body, until: board.trioUntil };
    scene.badge = true;
  }

  // ---- الافتتاح والختام ----
  if (BRAND[sc.id]) scene.brand = { ...BRAND[sc.id] };
  scenes.push(scene);
}

// استمرارية الهاتف بين المشاهد المتتالية ذات الهاتف الواحد
for (let i = 0; i < scenes.length; i++) {
  const s = scenes[i];
  if (!s.phones || s.phones.length !== 1) continue;
  const prev = scenes[i - 1], next = scenes[i + 1];
  s.phones[0].continuousIn = !!(prev && prev.phones && prev.phones.length === 1);
  s.phones[0].continuousOut = !!(next && next.phones && next.phones.length === 1);
}

const duration = r3(timed[timed.length - 1].end);
const parts = contentParts.map((name) => ({ name, start: r3(timed.find((s) => s.part === name).start) }));
const tl = { fps: 30, duration, size: SIZE, parts, scenes };
fs.writeFileSync(path.join(OUT, PORTRAIT ? `timeline_${NAME}_portrait.json` : `timeline_${NAME}.json`), JSON.stringify(tl));
console.log(`tutorial: ${scenes.length} scenes, ${fmt(duration)} (${duration}s), ${parts.length} parts`);
if (warn.length) console.log('WARN:\n  ' + warn.join('\n  '));
