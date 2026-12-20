// يضع إطارات المجسّم (من garage_replay.mjs) مكان لون المفتاح الأخضر في لقطات
// واجهة «وضع القيادة». تُحفظ لقطات الواجهة الأصلية في shots_ui/ وتُستبدل shots/.
//   node garage_composite.mjs <outDir> <engine_log.json> <framesDir>
//
// الدمج لكل بكسل (داخل Chrome، على لوحة رسم): ما بقي من الأخضر في البكسل هو
// مقدار ما يظهر من المجسّم خلفه. فالأخضر الصافي = المجسّم كما هو، والأخضر
// المعتم تحت ظل ورقة مفتوحة = المجسّم معتماً بالقدر نفسه، وحواف النص واللوحات
// شبه الشفافة تمتزج بالمجسّم بدل أن تبقى خضراء.
import fs from 'node:fs';
import path from 'node:path';
import puppeteer from 'puppeteer-core';

const [outDir, logFile, framesDir] = process.argv.slice(2).map((p) => path.resolve(p));
const log = JSON.parse(fs.readFileSync(logFile, 'utf8'));
const dpr = log.dpr || 2.4;
const shots = path.join(outDir, 'shots');
const ui = path.join(outDir, 'shots_ui');
fs.mkdirSync(ui, { recursive: true });
const CHROME = process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';

const browser = await puppeteer.launch({ executablePath: CHROME, headless: true, args: ['--allow-file-access-from-files', '--force-color-profile=srgb'] });
const page = await browser.newPage();
await page.goto('file://' + path.join(outDir, 'shots'));
await page.evaluate(() => {
  const load = (src) => new Promise((ok, bad) => { const i = new Image(); i.onload = () => ok(i); i.onerror = bad; i.src = src; });
  window.mix = async (uiUrl, gUrl, x, y, w, h) => {
    const [u, g] = await Promise.all([load(uiUrl), load(gUrl)]);
    const c = document.createElement('canvas'); c.width = u.width; c.height = u.height;
    const ctx = c.getContext('2d');
    ctx.drawImage(u, 0, 0);
    const out = ctx.getImageData(0, 0, c.width, c.height);
    const g2 = document.createElement('canvas'); g2.width = u.width; g2.height = u.height;
    const gctx = g2.getContext('2d');
    gctx.drawImage(g, x, y, w, h);
    const back = gctx.getImageData(0, 0, c.width, c.height).data;
    const d = out.data;
    const x0 = Math.max(0, x), y0 = Math.max(0, y), x1 = Math.min(c.width, x + w), y1 = Math.min(c.height, y + h);
    for (let py = y0; py < y1; py++) {
      for (let px = x0; px < x1; px++) {
        const k = (py * c.width + px) * 4;
        const r = d[k], gg = d[k + 1], b = d[k + 2];
        const m = Math.max(r, b);
        const f = (gg - m) / 255;
        if (f <= 0.004) continue; // بكسل واجهة بلا أثر للأخضر
        // البكسل = لون رمادي من الواجهة (m) + f × الأخضر. نستبدل الأخضر بالمجسّم.
        d[k] = Math.min(255, r + f * back[k]);
        d[k + 1] = Math.min(255, m + f * back[k + 1]);
        d[k + 2] = Math.min(255, b + f * back[k + 2]);
      }
    }
    ctx.putImageData(out, 0, 0);
    return c.toDataURL('image/png');
  };
});

let n = 0;
for (const s of log.shots) {
  if (!(s.w > 0)) continue;
  const frame = path.join(framesDir, `${s.name}.png`);
  const target = path.join(shots, `${s.name}.png`);
  if (!fs.existsSync(frame) || !fs.existsSync(target)) continue;
  const original = path.join(ui, `${s.name}.png`);
  if (!fs.existsSync(original)) fs.copyFileSync(target, original);
  const url = await page.evaluate((a, b, x, y, w, h) => window.mix(a, b, x, y, w, h),
    'file://' + original, 'file://' + frame,
    Math.round(s.x * dpr), Math.round(s.y * dpr), Math.round(s.w * dpr), Math.round(s.h * dpr));
  fs.writeFileSync(target, Buffer.from(url.split(',')[1], 'base64'));
  n++;
}
await browser.close();
console.log(`composited ${n} shots`);
