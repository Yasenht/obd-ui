// يولّد وثائق الستوريبورد وسكريبت التعليق من نفس مصادر الفيديو (لتبقى مطابقة).
// الاستخدام: node tools/gen_docs.mjs
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { FULL, PROMO } from '../compositor/storyboard.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '..');
const out = path.join(root, 'out');
const fmt = (s) => { const m = Math.floor(s / 60); return `${m}:${(s % 60).toFixed(1).padStart(4, '0')}`; };

function storyboard(which, board, title) {
  const tl = JSON.parse(fs.readFileSync(path.join(out, `timeline_${which}.json`), 'utf8'));
  const narr = JSON.parse(fs.readFileSync(path.join(out, 'audio', which === 'promo' ? 'vo_promo' : 'vo_full', 'narration.json'), 'utf8'));
  const cues = JSON.parse(fs.readFileSync(path.join(out, `cues_${which}.json`), 'utf8')).cues;
  const byId = Object.fromEntries(narr.map((n) => [n.id, n]));
  const rows = [];
  for (const sc of board) {
    const s = tl.scenes.find((x) => x.id === sc.id);
    if (!s) continue;
    const n = sc.narr ? byId[sc.narr] : null;
    const shots = (sc.beats || []).map((b) => (typeof b === 'string' ? b : b.n)).filter((b) => !/_(scroll|seek|to|back|open|close|enter)/.test(b));
    const visual = sc.brand ? (sc.brand.kind === 'open' ? 'شعار التطبيق + الشعار النصي' : 'الشعار الختامي + الكلمات الأربع')
      : sc.trio ? `ثلاثة هواتف: ${sc.trio.join('، ')}` : shots.join('، ');
    const title = sc.title || (sc.titleOnly && sc.titleOnly.ar) || (s.topTitle && s.topTitle.ar) || '—';
    const sounds = [...new Set(cues.filter((c) => c.at >= s.start && c.at < s.end && c.s !== 'narr').map((c) => c.s))].join('، ') || '—';
    rows.push(`| ${fmt(s.start)}–${fmt(s.end)} | \`${sc.id}\` | ${title} | ${visual} | ${n ? n.ar : '(موسيقى فقط)'} | ${sounds} |`);
  }
  return `# ${title}\n\nمولَّد تلقائياً من \`compositor/storyboard.mjs\` و\`out/timeline_${which}.json\`. المدة: ${fmt(tl.duration)} — 1920×1080 @ 30fps.\n\n` +
    '| الوقت | المشهد | العنوان على الشاشة | ما يُرى (لقطات حقيقية من التطبيق) | التعليق الصوتي | المؤثرات |\n|---|---|---|---|---|---|\n' + rows.join('\n') + '\n';
}

fs.writeFileSync(path.join(root, 'script', 'STORYBOARD_FULL.md'), storyboard('full', FULL, 'ستوريبورد العرض الكامل — driveScop_FULL_DEMO'));
fs.writeFileSync(path.join(root, 'script', 'STORYBOARD_PROMO.md'), storyboard('promo', PROMO, 'ستوريبورد الفيديو الترويجي — driveScop_PROMOTIONAL_VIDEO'));

function script(which, title) {
  const narr = JSON.parse(fs.readFileSync(path.join(out, 'audio', which === 'promo' ? 'vo_promo' : 'vo_full', 'narration.json'), 'utf8'));
  const tl = JSON.parse(fs.readFileSync(path.join(out, `timeline_${which}.json`), 'utf8'));
  const cues = JSON.parse(fs.readFileSync(path.join(out, `cues_${which}.json`), 'utf8')).cues.filter((c) => c.s === 'narr');
  const lines = narr.map((n) => {
    const c = cues.find((x) => x.file === n.file);
    return `### ${n.id} — ${c ? fmt(c.at) : ''} (${n.duration.toFixed(1)} ث) — مشهد \`${n.scene}\`\n\n**العربية:** ${n.ar}\n\n**English:** ${n.en}\n\n<sub>نص النطق (مُشكَّل للصوت الآلي): ${n.tts}</sub>\n`;
  });
  return `# ${title}\n\nالمدة الكلية للتعليق: ${narr.reduce((a, b) => a + b.duration, 0).toFixed(1)} ث من أصل ${fmt(tl.duration)}.\n\n` + lines.join('\n');
}
fs.writeFileSync(path.join(root, 'script', 'NARRATION_SCRIPT_FULL.md'), script('full', 'سكريبت التعليق الصوتي العربي — العرض الكامل'));
fs.writeFileSync(path.join(root, 'script', 'NARRATION_SCRIPT_PROMO.md'), script('promo', 'سكريبت التعليق الصوتي العربي — الفيديو الترويجي'));
console.log('docs written');
