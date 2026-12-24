// يصوّر إطارات المسرح بـ Chrome بلا واجهة ويمررها إلى ffmpeg.
// الاستخدام:
//   node render.mjs <timeline.json> --still <t1,t2,...> --out <dir>      (إطارات معاينة PNG)
//   node render.mjs <timeline.json> --video <out.mp4> [--from s --to s] [--scale 1|2]
import fs from 'node:fs';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import puppeteer from 'puppeteer-core';

const here = path.dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2);
const tlPath = path.resolve(args[0]);
const opt = (name, def) => { const i = args.indexOf(name); return i >= 0 ? args[i + 1] : def; };
const timeline = JSON.parse(fs.readFileSync(tlPath, 'utf8'));
// مسارات اللقطات نسبةً إلى مجلد out/ (أو --base، مثل out_v2 للإصدار الثاني)
timeline.base = 'file://' + path.resolve(opt('--base', path.resolve(here, '..', 'out'))) + '/';

const CHROME = process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const scale = Number(opt('--scale', '1'));

async function openStage() {
  const browser = await puppeteer.launch({
    executablePath: CHROME, headless: true,
    args: ['--force-color-profile=srgb', '--hide-scrollbars', '--allow-file-access-from-files'],
  });
  const page = await browser.newPage();
  await page.setViewport({ width: timeline.size?.w || 1920, height: timeline.size?.h || 1080, deviceScaleFactor: scale });
  await page.goto('file://' + path.resolve(opt('--stage', path.join(here, 'stage.html'))));
  await page.evaluate((tl) => { window.TIMELINE = tl; window.setTimeline(tl); }, timeline);
  await page.evaluate(() => document.fonts.ready);
  const stage = await page.$('#stage');
  return { browser, page, stage };
}

async function frame(page, t) {
  await page.evaluate((tt) => window.renderAt(tt), t);
  return page.screenshot({ type: 'jpeg', quality: 94, optimizeForSpeed: true });
}

const stills = opt('--still');
if (stills) {
  const outDir = path.resolve(opt('--out', 'previews'));
  fs.mkdirSync(outDir, { recursive: true });
  const { browser, page } = await openStage();
  for (const t of stills.split(',').map(Number)) {
    await page.evaluate((tt) => window.renderAt(tt), t);
    await page.evaluate((tt) => window.renderAt(tt), t); // تثبيت الصور
    const file = path.join(outDir, `t_${t.toFixed(2).padStart(7, '0')}.png`);
    await page.screenshot({ path: file, type: 'png' });
    console.log(file);
  }
  await browser.close();
  process.exit(0);
}

const videoOut = opt('--video');
if (videoOut) {
  const fps = timeline.fps || 30;
  const from = Number(opt('--from', '0'));
  const to = Number(opt('--to', String(timeline.duration)));
  const n = Math.round((to - from) * fps);
  const ff = spawn('ffmpeg', ['-hide_banner', '-loglevel', 'error', '-y', '-f', 'image2pipe', '-framerate', String(fps), '-c:v', 'mjpeg', '-i', '-',
    '-c:v', 'libx264', '-preset', 'medium', '-crf', '16', '-pix_fmt', 'yuv420p', '-r', String(fps), videoOut], { stdio: ['pipe', 'inherit', 'inherit'] });
  const { browser, page } = await openStage();
  const t0 = Date.now();
  for (let i = 0; i < n; i++) {
    const t = from + i / fps;
    const buf = await frame(page, t);
    if (!ff.stdin.write(buf)) await new Promise((r) => ff.stdin.once('drain', r));
    if (i % 150 === 0) {
      const el = (Date.now() - t0) / 1000;
      console.log(`[${path.basename(videoOut)}] frame ${i}/${n} t=${t.toFixed(1)}s elapsed=${el.toFixed(0)}s eta=${((el / (i + 1)) * (n - i)).toFixed(0)}s`);
    }
  }
  ff.stdin.end();
  await new Promise((r) => ff.on('close', r));
  await browser.close();
  console.log('done', videoOut);
  process.exit(0);
}
