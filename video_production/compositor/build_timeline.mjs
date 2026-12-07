// يبني الإطار الزمني للفيديو من: الستوريبورد + سجلات الالتقاط (manifest) +
// مدد التعليق الصوتي. يُخرج: timeline_<name>.json (للمحرك)، cues_<name>.json
// (مؤثرات وتعليق)، وملفات الترجمة SRT بالعربية والإنجليزية.
// الاستخدام: node build_timeline.mjs full|promo
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { FULL, PROMO } from './storyboard.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const OUT = path.resolve(here, '..', 'out');
const which = process.argv[2] || 'full';
const board = which === 'promo' ? PROMO : FULL;
const narr = JSON.parse(fs.readFileSync(path.join(OUT, 'audio', which === 'promo' ? 'vo_promo' : 'vo_full', 'narration.json'), 'utf8'));
const narrById = Object.fromEntries(narr.map((n) => [n.id, n]));

// ---- فهرسة سجلات الالتقاط ----
const index = {}; const rects = {};
for (const f of fs.readdirSync(OUT).filter((f) => /^manifest_ch\d+\.json$/.test(f)).sort()) {
  const m = JSON.parse(fs.readFileSync(path.join(OUT, f), 'utf8'));
  let lastTap = null; let ordinal = 0;
  for (const e of m.entries) {
    if (e.type === 'tap') { lastTap = e; continue; }
    if (e.type === 'rect') { rects[e.label] = e.rect; continue; }
    if (e.type === 'error') continue;
    ordinal++;
    index[e.name] = { ...e, tap: lastTap, chapter: m.chapter, ordinal };
    lastTap = null;
  }
}
const missing = [];
const exists = (rel) => fs.existsSync(path.join(OUT, rel));

const r3 = (x) => Math.round(x * 1000) / 1000;
const PHONE_LEFT = { x: 540, y: 548 };

function buildScene(sc, start) {
  const n = sc.narr ? narrById[sc.narr] : null;
  const nd = n ? n.duration : 0;
  const narrDelay = sc.narrDelay ?? 0.55;
  // إدراج إطارات «البحث بالتمرير» (_seekN) التي تسبق أي تمرير مذكور، لاستمرارية الحركة
  const expanded = [];
  for (const raw of sc.beats || []) {
    const b = typeof raw === 'string' ? { n: raw } : raw;
    for (let k = 0; index[`${b.n}_seek${k}`]; k++) expanded.push({ n: `${b.n}_seek${k}` });
    expanded.push(b);
  }
  const beats = expanded
    .map((b) => ({ ...b, e: index[b.n] }))
    .filter((b) => {
      if (!b.e) { missing.push(`${sc.id}:${b.n}`); return false; }
      if (b.e.type === 'shot' && !exists(b.e.file)) { missing.push(`${sc.id}:${b.n} (file)`); return false; }
      return true;
    });
  let fixed = 0; let sumW = 0;
  for (const b of beats) {
    if (b.e.type === 'frames') { b.dur = b.e.files.length / b.e.fps / (b.speed || 1); fixed += b.dur; }
    else { b.w = b.w ?? 1; sumW += b.w; }
  }
  let D = Math.max(sc.minDur || 0, narrDelay + nd + 1.1, fixed + sumW * 0.85 + 0.4);
  if (!beats.length && !sc.trio) D = Math.max(sc.minDur || 0, narrDelay + nd + 1.2);
  const unit = sumW ? (D - fixed) / sumW : 0;
  // ---- وضع اللقطات ----
  const screens = []; const taps = []; const highlights = []; const keys = []; const sfx = []; const cards = [];
  const drift = (t) => ({ ry: r3(7 - 5 * (t / D)), s: r3(1 + 0.03 * (t / D)) });
  keys.push({ at: 0, x: PHONE_LEFT.x, y: PHONE_LEFT.y, ...drift(0), zs: 1, zx: 195, zy: 422 });
  let t = 0; let prevOrdinal = null; const beatTimes = {};
  for (const b of beats) {
    const dur = b.e.type === 'frames' ? b.dur : b.w * unit;
    beatTimes[b.n] = { start: t, end: t + dur };
    const gap = prevOrdinal != null && b.e.chapter === beats[0].e.chapter ? b.e.ordinal - prevOrdinal : 1;
    const light = /_light/.test(b.n);
    if (b.e.type === 'frames') screens.push({ at: r3(t), frames: b.e.files, fps: b.e.fps * (b.speed || 1), light });
    else screens.push({ at: r3(t), src: b.e.file, xfade: b.xfade ?? (screens.length && gap > 1 ? 0.25 : undefined), light });
    if (b.e.tap && screens.length > 1) {
      taps.push({ at: r3(t + 0.02), x: b.e.tap.x, y: b.e.tap.y });
      sfx.push({ at: r3(start + t + 0.02), s: b.e.tap.note === 'swipe snackbar' ? 'pop' : 'tap' });
    }
    const z = b.zoom || b.zoomFrames;
    if (z && dur > 1.6) {
      // دفع الكاميرا نحو الهاتف (يكبر الهاتف كله وتبقى الواجهة كاملة العرض)
      const [, zy, zsRaw] = z;
      const zs = Math.min(zsRaw, 1.42);
      const push = (tt, k) => {
        const d = drift(tt);
        const s = r3(d.s * (1 + (zs - 1) * k));
        const offset = zy * 875 / 844 + 15 - 452.5;
        let y = 540 - s * offset;
        y = Math.max(1020 - s * 452.5, Math.min(60 + s * 452.5, y));
        y = PHONE_LEFT.y + (y - PHONE_LEFT.y) * k;
        const x = PHONE_LEFT.x + 40 * k;
        return { x: r3(x), y: r3(y), s, ry: r3(d.ry * (1 - 0.6 * k)) };
      };
      const a = t + Math.min(0.35, dur * 0.15), bIn = a + Math.min(1.0, dur * 0.32), bOut = t + dur - Math.min(0.7, dur * 0.22);
      keys.push({ at: r3(a), ...push(a, 0) });
      keys.push({ at: r3(bIn), ...push(bIn, 1), dur: r3(bIn - a) });
      keys.push({ at: r3(bOut), ...push(bOut, 1), dur: r3(bOut - bIn), ease: 'linear' });
      keys.push({ at: r3(t + dur), ...push(t + dur, 0), dur: r3(t + dur - bOut) });
    }
    if (b.hl) {
      const rect = Array.isArray(b.hl) ? b.hl : rects[b.hl];
      if (rect) highlights.push({ from: r3(t + 0.45), to: r3(t + dur - 0.35), rect });
    }
    if (b.sfx) sfx.push({ at: r3(start + t + (b.sfx.at || 0)), s: b.sfx.s });
    prevOrdinal = b.e.ordinal;
    t += dur;
  }
  keys.push({ at: r3(D), x: PHONE_LEFT.x, y: PHONE_LEFT.y, ...drift(D), zs: 1, dur: r3(Math.max(0.01, D - (keys[keys.length - 1].at || 0))), ease: 'linear' });
  keys.sort((a, b) => a.at - b.at);
  for (const c of sc.cards || []) {
    const bt = beatTimes[c.beat];
    if (!bt) continue;
    const from = bt.start + (c.dt || 0);
    cards.push({ ...c, from: r3(from), to: r3(Math.min(D - 0.4, from + (c.dur || 3))) });
  }
  for (const s of sc.sfx || []) sfx.push({ at: r3(start + s.at), s: s.s });

  const scene = { id: sc.id, start: r3(start), end: r3(start + D), badge: !sc.brand && !sc.titleOnly ? true : !!sc.badge };
  if (sc.brand) scene.brand = sc.brand;
  if (beats.length) {
    scene.phones = [{ screens, camera: keys, taps, highlights }];
  }
  if (sc.trio) {
    const pos = [[440, 560, 13], [960, 540, 0], [1480, 560, -13]];
    scene.phones = sc.trio.map((name, i) => {
      const e = index[name];
      if (!e) missing.push(`${sc.id}:${name}`);
      return {
        screens: [{ at: 0, src: e ? e.file : '' }],
        camera: [{ at: 0, x: pos[i][0], y: pos[i][1], s: 0.86, ry: pos[i][2], zs: 1 }, { at: D, x: pos[i][0], y: pos[i][1] - 6, s: 0.89, ry: pos[i][2] * 0.7, zs: 1, dur: D, ease: 'linear' }],
        enterFrom: (i - 1) * 60, phase: i * 1.3, enterDelay: 0.15 * i,
      };
    });
    scene.topTitle = which === 'promo'
      ? { ar: 'كل ما تحتاجه سيارتك في تطبيق واحد', en: 'Everything your car needs — one app' }
      : { ar: 'منصة واحدة: تشخيص، مراقبة، فهم', en: 'One platform: diagnose, monitor, understand' };
    scene.badge = true;
  }
  if (sc.title || sc.titleOnly) {
    scene.title = sc.titleOnly ? { ar: sc.titleOnly.ar, en: sc.titleOnly.en } : {
      chapter: which === 'promo' ? null : sc.chapter, kicker: sc.kicker, ar: sc.title, en: sc.en,
      bullets: (sc.bullets || []).map((b, i, arr) => ({ ...b, at: r3(1.0 + i * Math.min(1.3, (D * 0.5) / Math.max(1, arr.length))) })),
    };
    if (which === 'promo' && sc.kicker) scene.title.chapter = String(board.filter((x) => x.kicker).indexOf(sc) + 1).padStart(2, '0');
  }
  if (which === 'promo') scene.titleBig = true;
  if (n) sfx.push({ at: r3(start + narrDelay), s: 'narr', file: n.file, dur: n.duration });
  if (!sc.brand && start > 0) sfx.push({ at: r3(start + 0.02), s: 'whoosh', gain: 0.35 });
  return { scene, D, narr: n ? { ...n, at: r3(start + narrDelay) } : null, sfx };
}

const scenes = []; const allSfx = []; const narrPlaced = [];
let t = 0;
for (const sc of board) {
  const { scene, D, narr: np, sfx } = buildScene(sc, t);
  scenes.push(scene); allSfx.push(...sfx);
  if (np) narrPlaced.push(np);
  t += D;
}
// استمرارية الهاتف بين المشاهد المتتالية (لا خروج/دخول بينها)
for (let i = 0; i < scenes.length; i++) {
  const s = scenes[i];
  if (!s.phones || s.phones.length !== 1) continue;
  const prev = scenes[i - 1], next = scenes[i + 1];
  s.phones[0].continuousIn = !!(prev && prev.phones && prev.phones.length === 1);
  s.phones[0].continuousOut = !!(next && next.phones && next.phones.length === 1);
}
const duration = r3(t);
const timeline = { fps: 30, duration, scenes };
fs.writeFileSync(path.join(OUT, `timeline_${which}.json`), JSON.stringify(timeline));
fs.writeFileSync(path.join(OUT, `cues_${which}.json`), JSON.stringify({ duration, cues: allSfx }, null, 1));

// ---- الترجمة ----
function chunks(text, maxChars) {
  const parts = text.split(/(?<=[،,.:؛;؟?!…—])\s+/).filter(Boolean);
  const out = []; let cur = '';
  for (const p of parts) {
    if ((cur + ' ' + p).trim().length > maxChars && cur) { out.push(cur.trim()); cur = p; } else cur = (cur + ' ' + p).trim();
  }
  if (cur) out.push(cur.trim());
  // تقسيم أي جزء أطول من الحد على الكلمات
  return out.flatMap((c) => {
    if (c.length <= maxChars) return [c];
    const words = c.split(/\s+/); const res = []; let line = '';
    for (const w of words) { if ((line + ' ' + w).trim().length > maxChars && line) { res.push(line.trim()); line = w; } else line = (line + ' ' + w).trim(); }
    if (line) res.push(line);
    return res;
  });
}
function wrap2(text, max = 42) {
  if (text.length <= max) return text;
  const words = text.split(/\s+/); let best = text, bestDiff = 1e9; let a = '';
  for (let i = 0; i < words.length - 1; i++) {
    a = (a + ' ' + words[i]).trim();
    const b = words.slice(i + 1).join(' ');
    const diff = Math.abs(a.length - b.length);
    if (diff < bestDiff && a.length <= max + 6 && b.length <= max + 6) { bestDiff = diff; best = `${a}\n${b}`; }
  }
  return best;
}
const ts = (s) => { const ms = Math.round(s * 1000); const h = Math.floor(ms / 3600000), m = Math.floor(ms / 60000) % 60, sec = Math.floor(ms / 1000) % 60, r = ms % 1000; return `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}:${String(sec).padStart(2, '0')},${String(r).padStart(3, '0')}`; };
function srt(lang) {
  let i = 1; const lines = [];
  for (const n of narrPlaced) {
    const text = lang === 'ar' ? n.ar : n.en;
    const cs = chunks(text, 80);
    const total = cs.reduce((a, c) => a + c.length, 0);
    let at = n.at;
    for (const c of cs) {
      const d = n.duration * (c.length / total);
      const end = Math.max(at + 1.0, at + d - 0.05);
      lines.push(`${i++}\n${ts(at)} --> ${ts(end)}\n${lang === 'ar' ? '‫' : ''}${wrap2(c)}${lang === 'ar' ? '‬' : ''}\n`);
      at += d;
    }
  }
  return lines.join('\n');
}
fs.mkdirSync(path.join(OUT, 'subs'), { recursive: true });
fs.writeFileSync(path.join(OUT, 'subs', `${which}_ar.srt`), srt('ar'));
fs.writeFileSync(path.join(OUT, 'subs', `${which}_en.srt`), srt('en'));

console.log(`${which}: ${scenes.length} scenes, ${duration.toFixed(1)}s, ${allSfx.length} cues`);
for (const s of scenes) console.log(`  ${s.id.padEnd(14)} ${s.start.toFixed(1).padStart(6)} → ${s.end.toFixed(1).padStart(6)}  (${(s.end - s.start).toFixed(1)}s)`);
if (missing.length) console.log('MISSING:', missing.join(', '));
