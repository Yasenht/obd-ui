// يرسم مجسّم «وضع القيادة» بمحرّك التطبيق الحقيقي (assets/virtual_garage/engine.html)
// داخل Chrome بلا واجهة، ويعيد تشغيل أوامر المحرّك التي سجّلها الالتقاط بالترتيب
// نفسه وعلى الساعة نفسها، ثم يلتقط إطار المجسّم لكل لقطة من لقطات التطبيق.
//
//   node garage_replay.mjs probe <model.glb>                 → قدرات النموذج (JSON)
//   node garage_replay.mjs replay <engine_log.json> <outDir>  → إطار PNG لكل لقطة
//
// سجل المحرّك (يكتبه capture/drive_states_test.dart):
//   { dpr, commands: [{i, cmd, data}|{i, load: 'file.glb', mapping}], shots: [{name, t, upTo, w, h}] }
// t بالمللي ثانية من ساعة الاختبار، وupTo عدد الأوامر المنفَّذة قبل اللقطة.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import puppeteer from 'puppeteer-core';

const here = path.dirname(fileURLToPath(import.meta.url));
const repo = path.resolve(here, '..', '..');
const garageDir = path.join(repo, 'assets', 'virtual_garage');
const CHROME = process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const CHUNK = 192 * 1024;
// كثافة رسم المجسّم: الهاتف في الفيديو بحجم 1× تقريباً، فتكفي 1.25 (أسرع بأربع مرات).
const DPR = Number(process.env.GARAGE_DPR || 1.25);

// ساعة يدوية: المحرّك يرى وقتاً يتقدّم فقط حين نطلب، فتطابق حركته إطارات الالتقاط.
const CLOCK = `(() => {
  let now = 0; const queue = []; let id = 0;
  const realRaf = window.requestAnimationFrame.bind(window);
  window.__realRaf = realRaf;
  performance.now = () => now;
  Date.now = ((base) => () => base + now)(Date.now());
  window.requestAnimationFrame = (cb) => { queue.push([++id, cb]); return id; };
  window.cancelAnimationFrame = (x) => { const k = queue.findIndex((q) => q[0] === x); if (k >= 0) queue.splice(k, 1); };
  window.__advance = (ms, step = 1000 / 30) => {
    const end = now + ms;
    do {
      now = Math.min(end, now + step);
      const run = queue.splice(0);
      for (const [, cb] of run) { try { cb(now); } catch (e) { console.error(e); } }
    } while (now < end);
  };
  window.__messages = [];
  window.GarageBridge = { postMessage: (m) => window.__messages.push(JSON.parse(m)) };
})();`;

async function openEngine(w, h, dpr) {
  const browser = await puppeteer.launch({
    executablePath: CHROME, headless: true,
    args: ['--force-color-profile=srgb', '--hide-scrollbars', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'],
  });
  const page = await browser.newPage();
  page.on('console', (m) => { if (m.type() === 'error') console.error('[page]', m.text()); });
  await page.setBypassCSP(true);
  await page.setViewport({ width: w, height: h, deviceScaleFactor: dpr });
  await page.evaluateOnNewDocument(CLOCK);
  await page.goto('file://' + path.join(garageDir, 'engine.html'), { waitUntil: 'load' });
  await waitFor(page, (m) => m.type === 'ready' || m.type === 'unsupported', 'ready');
  return { browser, page };
}

async function messages(page) {
  return page.evaluate(() => window.__messages.splice(0));
}

const seen = [];
async function waitFor(page, pred, label, ms = 20000) {
  const t0 = Date.now();
  for (;;) {
    for (const m of await messages(page)) {
      seen.push(m);
      if (m.type === 'need') await provide(page, m.file);
      if (m.type === 'error' || m.type === 'loadFailed') console.error('[engine]', JSON.stringify(m));
    }
    const hit = seen.findIndex(pred);
    if (hit >= 0) return seen.splice(hit, 1)[0];
    if (Date.now() - t0 > ms) throw new Error(`timeout waiting for ${label}`);
    await page.evaluate(() => window.__advance(50));
    await new Promise((r) => setTimeout(r, 20));
  }
}

async function cmd(page, name, data = {}) {
  await page.evaluate((n, d) => window.garageCommand(n, d), name, data);
}

/// صور الأماكن وإضاءتها تُطلب بالاسم كما يفعل التطبيق (WebGarageEngine._provide).
async function provide(page, file) {
  const ok = /^places\/[a-z0-9_]+\.(webp|hdr)$/.test(file) && fs.existsSync(path.join(garageDir, file));
  if (ok) {
    const bytes = fs.readFileSync(path.join(garageDir, file));
    for (let i = 0; i < bytes.length; i += CHUNK) {
      await cmd(page, 'fileChunk', { file, data: bytes.subarray(i, i + CHUNK).toString('base64') });
    }
  }
  await cmd(page, 'endFile', { file, found: ok });
}

let token = 0;
async function loadModel(page, file, mapping = {}) {
  const bytes = fs.readFileSync(file);
  const t = `${++token}`;
  await cmd(page, 'beginLoad', { token: t });
  for (let i = 0; i < bytes.length; i += CHUNK) {
    await cmd(page, 'chunk', { token: t, data: bytes.subarray(i, i + CHUNK).toString('base64') });
  }
  await cmd(page, 'endLoad', { token: t, mapping });
  const m = await waitFor(page, (x) => (x.type === 'loaded' || x.type === 'loadFailed') && x.token === t, 'model');
  if (m.type !== 'loaded') throw new Error('model failed: ' + JSON.stringify(m));
  return m.capabilities;
}

const [mode, a1, a2] = process.argv.slice(2);

if (mode === 'probe') {
  const { browser, page } = await openEngine(390, 400, 1);
  const caps = await loadModel(page, path.resolve(a1));
  console.log(JSON.stringify(caps));
  await page.evaluate(() => window.__advance(1500));
  await new Promise((r) => page.evaluate(() => new Promise((res) => window.__realRaf(res))).then(r));
  if (a2) await page.screenshot({ path: a2 });
  await browser.close();
} else if (mode === 'replay') {
  const log = JSON.parse(fs.readFileSync(path.resolve(a1), 'utf8'));
  const outDir = path.resolve(a2);
  fs.mkdirSync(outDir, { recursive: true });
  const logDir = path.dirname(path.resolve(a1));
  const first = log.shots.find((s) => s.w > 0) || { w: 390, h: 500 };
  let size = `${first.w}x${first.h}`;
  let { browser, page } = await openEngine(first.w, first.h, DPR);
  let done = 0; let clock = 0;
  for (const shot of log.shots) {
    while (done < shot.upTo) {
      const c = log.commands[done++];
      if (c.load) await loadModel(page, path.join(logDir, c.load), c.mapping || {});
      else await cmd(page, c.cmd, c.data || {});
    }
    for (const m of await messages(page)) if (m.type === 'need') await provide(page, m.file);
    if (!(shot.w > 0)) continue; // لا مجسّم ظاهر في هذه اللقطة
    if (`${shot.w}x${shot.h}` !== size) {
      size = `${shot.w}x${shot.h}`;
      await page.setViewport({ width: shot.w, height: shot.h, deviceScaleFactor: DPR });
    }
    const dt = Math.max(0, shot.t - clock);
    clock = shot.t;
    await page.evaluate((ms) => window.__advance(ms), Math.min(dt, 4000));
    await page.evaluate(() => new Promise((res) => window.__realRaf(() => window.__realRaf(res))));
    await page.screenshot({ path: path.join(outDir, `${shot.name}.png`) });
  }
  await browser.close();
  console.log(`replayed ${log.shots.length} shots, ${log.commands.length} commands`);
}
