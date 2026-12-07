// محرك إطارات فيديو driveScop: يرسم حالة المسرح عند الزمن t (ثوانٍ) من
// TIMELINE بشكل حتمي (نفس t => نفس الإطار)، ليُصوَّر عبر Chrome بلا متصفح مرئي.
/* eslint-disable no-undef */
(function () {
  'use strict';
  const $ = (s) => document.querySelector(s);
  const clamp = (v, a = 0, b = 1) => Math.max(a, Math.min(b, v));
  const lerp = (a, b, k) => a + (b - a) * k;
  const ease = {
    linear: (k) => k,
    inOut: (k) => (k < 0.5 ? 4 * k * k * k : 1 - Math.pow(-2 * k + 2, 3) / 2),
    out: (k) => 1 - Math.pow(1 - k, 3),
    outQuint: (k) => 1 - Math.pow(1 - k, 5),
    in: (k) => k * k * k,
    outBack: (k) => { const c1 = 1.20158, c3 = c1 + 1; return 1 + c3 * Math.pow(k - 1, 3) + c1 * Math.pow(k - 1, 2); },
  };
  const ramp = (t, start, dur, fn = ease.out) => fn(clamp((t - start) / dur));

  const SCREEN_W = 404, SCREEN_H = 875, LOGICAL_W = 390, LOGICAL_H = 844;
  const PHONE_W = 432, PHONE_H = 905;
  const SX = SCREEN_W / LOGICAL_W, SY = SCREEN_H / LOGICAL_H;

  // ---------- عناصر الهاتف (حتى 3) ----------
  const phonesEl = $('#phones');
  const phones = [];
  function makePhone() {
    const el = document.createElement('div');
    el.className = 'phone';
    el.innerHTML = `
      <div class="body"></div>
      <div class="btn" style="right:-4px;top:200px;height:96px"></div>
      <div class="btn" style="right:-4px;top:320px;height:62px"></div>
      <div class="btn" style="left:-4px;top:230px;height:120px"></div>
      <div class="screen">
        <div class="zoomwrap">
          <img class="layer a" alt="">
          <img class="layer b" alt="" style="opacity:0">
          <div class="statusbar"><span class="sb-icons">
            <svg width="18" height="13" viewBox="0 0 18 13"><path d="M1 12h2V9H1zm4 0h2V7H5zm4 0h2V4H9zm4 0h2V1h-2z" fill="currentColor"/></svg>
            <svg width="17" height="13" viewBox="0 0 24 18"><path d="M12 17.5l3.6-4.5a6 6 0 0 0-7.2 0zM2 6.6l2.2 2.7a12.4 12.4 0 0 1 15.6 0L22 6.6a15.9 15.9 0 0 0-20 0zm4.4 5.5l2.2 2.7a6.4 6.4 0 0 1 6.8 0l2.2-2.7a9.9 9.9 0 0 0-11.2 0z" fill="currentColor"/></svg>
            <svg width="27" height="13" viewBox="0 0 27 13"><rect x=".5" y=".5" width="23" height="12" rx="3.5" fill="none" stroke="currentColor" opacity=".5"/><rect x="2" y="2" width="20" height="9" rx="2" fill="currentColor"/><rect x="24.5" y="4" width="2" height="5" rx="1" fill="currentColor" opacity=".5"/></svg>
          </span><span class="clock">9:41</span></div>
          <div class="taps"></div>
          <div class="hls"></div>
        </div>
        <div class="cam"></div>
        <div class="homebar"></div>
        <div class="glass"></div>
      </div>`;
    phonesEl.appendChild(el);
    return {
      el, zoom: el.querySelector('.zoomwrap'), a: el.querySelector('img.a'), b: el.querySelector('img.b'),
      taps: el.querySelector('.taps'), hls: el.querySelector('.hls'), sb: el.querySelector('.statusbar'),
      srcA: '', srcB: '',
    };
  }
  for (let i = 0; i < 3; i++) phones.push(makePhone());

  // ---------- الخلفية ----------
  const streaksEl = $('#streaks');
  const streaks = [];
  for (let i = 0; i < 7; i++) {
    const s = document.createElement('div');
    s.className = 'streak';
    streaksEl.appendChild(s);
    streaks.push(s);
  }
  function renderBackground(t) {
    $('#glowA').style.transform = `translate(${1180 + Math.sin(t * 0.11) * 160}px, ${-120 + Math.cos(t * 0.09) * 90}px)`;
    $('#glowB').style.transform = `translate(${-140 + Math.cos(t * 0.07) * 140}px, ${560 + Math.sin(t * 0.13) * 80}px)`;
    $('#grid').style.transform = `translate(${(t * 6) % 64}px, ${(t * 3) % 64}px)`;
    streaks.forEach((s, i) => {
      const period = 9 + i * 2.3;
      const ph = ((t + i * 3.7) % period) / period; // 0..1
      const y = 120 + ((i * 137) % 840);
      const x = -600 + ph * 3200;
      s.style.transform = `translate(${x}px, ${y}px) rotate(-8deg)`;
      s.style.opacity = String(Math.sin(ph * Math.PI) * 0.35);
    });
  }

  // ---------- الإطار الزمني ----------
  let TL = null;
  function sceneAt(t) {
    const ss = TL.scenes;
    for (let i = 0; i < ss.length; i++) if (t >= ss[i].start && t < ss[i].end) return [ss[i], i];
    return [ss[ss.length - 1], ss.length - 1];
  }

  // قيمة مفاتيح زمنية مع easing: keys = [{at, ...props}]
  function keyframe(keys, lt, props, defaults) {
    const out = Object.assign({}, defaults);
    if (!keys || !keys.length) return out;
    let prev = keys[0], next = null;
    for (const k of keys) { if (k.at <= lt) prev = k; else { next = k; break; } }
    const fromBase = Object.assign({}, defaults, ...keys.filter((k) => k.at <= prev.at));
    if (!next || lt <= keys[0].at) { for (const p of props) out[p] = fromBase[p]; return out; }
    const toBase = Object.assign({}, fromBase, next);
    const dur = next.dur ?? (next.at - prev.at);
    const start = next.at - dur;
    const k = (ease[next.ease || 'inOut'])(clamp((lt - start) / dur));
    for (const p of props) out[p] = lerp(fromBase[p], toBase[p], k);
    return out;
  }

  // مصدر شاشة الهاتف عند lt: screens = [{at, src} | {at, frames:[...], fps}]
  function screenSrc(screens, lt) {
    if (!screens || !screens.length) return null;
    let cur = screens[0];
    for (const s of screens) if (s.at <= lt) cur = s;
    if (cur.frames) {
      const idx = clamp(Math.floor((lt - cur.at) * (cur.fps || 30)), 0, cur.frames.length - 1);
      return cur.frames[idx];
    }
    return cur.src;
  }
  function prevStill(screens, lt) { // للتلاشي بين لقطتين ثابتتين
    let cur = null, prev = null;
    for (const s of screens) if (s.at <= lt) { prev = cur; cur = s; }
    return { cur, prev };
  }

  const pending = [];
  function setImg(img, src) {
    const full = TL.base + src;
    if (img.dataset.src === full) return;
    img.dataset.src = full;
    img.src = full;
    pending.push(img.decode().catch(() => {}));
  }

  function renderPhone(p, cfg, lt, sceneT) {
    if (!cfg) { p.el.style.display = 'none'; return; }
    p.el.style.display = 'block';
    const cam = keyframe(cfg.camera, lt, ['x', 'y', 's', 'ry', 'rx', 'rz', 'o', 'zs', 'zx', 'zy'],
      { x: 520, y: 540, s: 1, ry: 0, rx: 0, rz: 0, o: 1, zs: 1, zx: 195, zy: 422 });
    // دخول/خروج المشهد
    let enter = 1, exit = 0;
    if (!cfg.continuousIn) enter = ramp(sceneT.lt, cfg.enterDelay || 0, 0.7, ease.outQuint);
    if (!cfg.continuousOut) exit = ramp(sceneT.lt, sceneT.dur - 0.45, 0.45, ease.in);
    const dx = (1 - enter) * (cfg.enterFrom ?? -90) + exit * -40;
    const op = cam.o * enter * (1 - exit);
    const float = Math.sin((sceneT.global) * 0.8 + (cfg.phase || 0)) * 4;
    p.el.style.opacity = String(op);
    p.el.style.transform = `translate(${cam.x - PHONE_W / 2 + dx}px, ${cam.y - PHONE_H / 2 + float}px) perspective(2200px) rotateY(${cam.ry + (1 - enter) * 10}deg) rotateX(${cam.rx}deg) rotateZ(${cam.rz}deg) scale(${cam.s * (1 - exit * 0.03)})`;
    // تكبير داخل الشاشة حول (zx, zy) منطقياً
    if (cam.zs !== 1) {
      const fx = cam.zx * SX, fy = cam.zy * SY;
      let tx = SCREEN_W / 2 - fx * cam.zs, ty = SCREEN_H / 2 - fy * cam.zs;
      tx = clamp(tx, SCREEN_W - SCREEN_W * cam.zs, 0);
      ty = clamp(ty, SCREEN_H - SCREEN_H * cam.zs, 0);
      p.zoom.style.transform = `translate(${tx}px, ${ty}px) scale(${cam.zs})`;
    } else p.zoom.style.transform = 'none';

    // الشاشة: تلاشٍ قصير بين اللقطات الثابتة، وإطارات حقيقية للحركات
    const { cur, prev } = prevStill(cfg.screens, lt);
    const src = screenSrc(cfg.screens, lt);
    const xf = cur && !cur.frames && prev && cur.xfade ? clamp((lt - cur.at) / cur.xfade) : 1;
    if (xf < 1) {
      setImg(p.a, screenSrc([prev], lt));
      setImg(p.b, src);
      p.b.style.opacity = String(ease.inOut(xf));
    } else {
      setImg(p.a, src);
      p.b.style.opacity = '0';
    }
    p.sb.classList.toggle('light', !!cfg.lightStatus || !!(cur && cur.light));
    p.sb.style.display = cfg.statusBar === false ? 'none' : 'flex';

    // أثر اللمس
    let tapsHtml = '';
    for (const tap of cfg.taps || []) {
      const d = lt - tap.at;
      if (d < -0.35 || d > 0.7) continue;
      const x = tap.x * SX, y = tap.y * SY;
      const down = clamp((d + 0.35) / 0.25);
      const dotO = d < 0.15 ? down : clamp(1 - (d - 0.15) / 0.3);
      const ringK = clamp(d / 0.55);
      const dotS = 0.7 + 0.3 * ease.out(down) - (d > 0 && d < 0.12 ? 0.12 : 0);
      tapsHtml += `<div class="tap" style="left:${x}px;top:${y}px"><div class="dot" style="opacity:${dotO};transform:scale(${dotS})"></div>` +
        (d >= 0 ? `<div class="ring" style="opacity:${1 - ringK};transform:scale(${1 + ringK * 1.6})"></div>` : '') + `</div>`;
    }
    p.taps.innerHTML = tapsHtml;

    // إبراز منطقة: {from, to, rect:[x,y,w,h]} بالإحداثيات المنطقية
    let hlHtml = '';
    for (const h of cfg.highlights || []) {
      if (lt < h.from - 0.05 || lt > h.to + 0.4) continue;
      const k = ramp(lt, h.from, 0.35) * (1 - ramp(lt, h.to, 0.35));
      const pulse = 0.65 + 0.35 * Math.sin((lt - h.from) * 5);
      const [x, y, w, hh] = h.rect;
      hlHtml += `<div class="hl" style="left:${x * SX - 6}px;top:${y * SY - 6}px;width:${w * SX + 12}px;height:${hh * SY + 12}px;opacity:${k};box-shadow:0 0 ${18 + 18 * pulse}px rgba(127,202,214,${0.45 + 0.3 * pulse})"></div>`;
    }
    p.hls.innerHTML = hlHtml;
  }

  // ---------- العناوين ----------
  const titlesEl = $('#titles');
  let titlesFor = null;
  function renderTitles(scene, lt, dur) {
    const T = scene.title;
    if (!T) { titlesEl.style.display = 'none'; return; }
    titlesEl.style.display = 'flex';
    if (titlesFor !== scene.id) {
      titlesFor = scene.id;
      titlesEl.innerHTML =
        (T.chapter ? `<div class="chapter"><span>${T.kicker || ''}</span><span class="num">${T.chapter}</span></div>` : '') +
        `<h1>${T.ar}</h1>` + (T.en ? `<div class="en">${T.en}</div>` : '') +
        (T.desc ? `<p class="desc">${T.desc}</p>` : '') +
        (T.bullets ? `<ul>${T.bullets.map((b) => `<li><span class="ic">${b.icon ? String.fromCodePoint(b.icon) : '✓'}</span><span>${b.ar}</span>${b.en ? `<span class="en2">${b.en}</span>` : ''}</li>`).join('')}</ul>` : '');
    }
    const side = scene.titleSide || 'right';
    titlesEl.style.left = side === 'right' ? '1010px' : '110px';
    titlesEl.style.width = side === 'right' ? '800px' : '800px';
    titlesEl.style.alignItems = 'stretch';
    const exitK = ramp(lt, dur - 0.45, 0.4, ease.in);
    const items = titlesEl.children;
    const base = scene.titleDelay ?? 0.25;
    for (let i = 0; i < items.length; i++) {
      const el = items[i];
      if (el.tagName === 'UL') {
        const lis = el.children;
        for (let j = 0; j < lis.length; j++) {
          const at = scene.title.bullets[j].at ?? (base + 0.6 + j * 0.18);
          const k = ramp(lt, at, 0.5, ease.outQuint);
          lis[j].style.opacity = String(k * (1 - exitK));
          lis[j].style.transform = `translateX(${(1 - k) * 40 + exitK * 20}px)`;
        }
        continue;
      }
      const k = ramp(lt, base + i * 0.1, 0.6, ease.outQuint);
      el.style.opacity = String(k * (1 - exitK));
      el.style.transform = `translateX(${(1 - k) * 50 + exitK * 20}px)`;
    }
  }

  // ---------- البطاقات العائمة ----------
  const cardsEl = $('#cards');
  function renderCards(scene, lt) {
    let html = '';
    for (const c of scene.cards || []) {
      if (lt < c.from - 0.1 || lt > c.to + 0.5) continue;
      const k = ramp(lt, c.from, 0.5, ease.outQuint) * (1 - ramp(lt, c.to, 0.4, ease.in));
      const color = c.tone === 'err' ? 'var(--err)' : c.tone === 'warn' ? 'var(--warn)' : c.tone === 'ok' ? 'var(--ok)' : 'var(--teal-hi)';
      html += `<div class="card" style="left:${c.x}px;top:${c.y}px;opacity:${k};transform:translateY(${(1 - k) * 24}px) scale(${0.96 + 0.04 * k});border-color:${color}">` +
        `<div class="k" style="color:${color}">${c.k || ''}</div><div class="v">${c.v || ''}</div>${c.s ? `<div class="s">${c.s}</div>` : ''}</div>`;
    }
    cardsEl.innerHTML = html;
  }

  // ---------- مشاهد العلامة ----------
  const brandEl = $('#brand');
  let brandFor = null;
  function renderBrand(scene, lt, dur) {
    const B = scene.brand;
    if (!B) { brandEl.classList.add('hidden'); return; }
    brandEl.classList.remove('hidden');
    if (brandFor !== scene.id) {
      brandFor = scene.id;
      if (B.kind === 'open') {
        brandEl.innerHTML = `<div class="mark">&#xf6b2;</div><div class="name">drive<b>Scop</b></div>` +
          `<div class="tag">Your Car. Understood.</div><div class="tagar">سيارتك… مفهومة.</div>` +
          (B.sub ? `<div class="sub">${B.sub}</div>` : '');
      } else {
        brandEl.innerHTML = `<div class="words">${['Diagnose.', 'Monitor.', 'Understand.'].map((w) => `<span>${w}</span>`).join('')}</div>` +
          `<div class="words" style="margin-top:18px"><span><b>Drive with Confidence.</b></span></div>` +
          `<div class="tagar" style="margin-top:26px">شخّص. راقب. افهم. وقُد بثقة.</div>` +
          `<div class="mark" style="margin-top:60px;width:120px;height:120px;border-radius:32px;font-size:60px">&#xf6b2;</div>` +
          `<div class="name" style="font-size:72px;margin-top:22px">drive<b>Scop</b></div>` +
          `<div class="tag" style="font-size:30px">Your Car. Understood.</div>` +
          (B.sub ? `<div class="sub">${B.sub}</div>` : '');
      }
    }
    const kids = brandEl.children;
    const out = ramp(lt, dur - 0.6, 0.6, ease.in);
    const starts = B.kind === 'open' ? [0.3, 1.0, 1.9, 2.4, 3.0] : [0.2, 1.4, 2.4, 3.2, 3.6, 3.9, 4.4];
    if (B.kind !== 'open') {
      const words = kids[0].children;
      for (let j = 0; j < words.length; j++) {
        const k = ramp(lt, 0.2 + j * 0.45, 0.6, ease.outQuint);
        words[j].style.opacity = String(k);
        words[j].style.transform = `translateY(${(1 - k) * 30}px)`;
        words[j].style.display = 'inline-block';
      }
    }
    for (let i = 0; i < kids.length; i++) {
      if (B.kind !== 'open' && i === 0) { kids[i].style.opacity = String(1 - out); continue; }
      const k = ramp(lt, starts[i] ?? (0.3 + i * 0.4), 0.8, ease.outQuint);
      kids[i].style.opacity = String(k * (1 - out));
      const isMark = kids[i].classList.contains('mark');
      kids[i].style.transform = isMark ? `scale(${0.7 + 0.3 * ease.outBack(k)})` : `translateY(${(1 - k) * 26}px)`;
      if (isMark) kids[i].style.boxShadow = `0 30px 80px rgba(0,0,0,.45), 0 0 ${80 + 60 * Math.sin(lt * 2)}px rgba(62,142,158,${0.25 + 0.15 * k})`;
    }
  }

  // ---------- عنوان علوي (مشهد الهواتف الثلاثة) ----------
  const topEl = $('#toptitle');
  let topFor = null;
  function renderTopTitle(scene, lt, dur) {
    if (!scene.topTitle) { topEl.style.display = 'none'; return; }
    topEl.style.display = 'block';
    if (topFor !== scene.id) { topFor = scene.id; topEl.innerHTML = `<h2>${scene.topTitle.ar}</h2><div class="en">${scene.topTitle.en}</div>`; }
    const k = ramp(lt, 0.4, 0.7, ease.outQuint) * (1 - ramp(lt, dur - 0.5, 0.45, ease.in));
    topEl.style.opacity = String(k);
    topEl.style.transform = `translateY(${(1 - k) * 18}px)`;
  }

  // ---------- الرسم ----------
  window.renderAt = async function (t) {
    TL = TL || window.TIMELINE;
    const [scene] = sceneAt(t);
    const lt = t - scene.start, dur = scene.end - scene.start;
    renderBackground(t);
    const sceneT = { lt, dur, global: t };
    for (let i = 0; i < 3; i++) renderPhone(phones[i], scene.phones ? scene.phones[i] : null, lt, sceneT);
    renderTitles(scene, lt, dur);
    renderCards(scene, lt);
    renderTopTitle(scene, lt, dur);
    renderBrand(scene, lt, dur);
    $('#badge').classList.toggle('hidden', !scene.badge);
    $('#brandmark').classList.toggle('hidden', !!scene.brand);
    $('#progress').style.width = `${(t / TL.duration) * 100}%`;
    $('#progress').style.opacity = scene.brand ? '0' : '0.9';
    const fin = ramp(t, 0, 0.8, ease.inOut);
    const fout = ramp(t, TL.duration - 1.0, 1.0, ease.inOut);
    let dip = 0;
    if (scene.dipIn) dip = Math.max(dip, 1 - ramp(lt, 0, 0.5));
    $('#fade').style.opacity = String(Math.max(1 - fin, fout, dip));
    if (pending.length) { await Promise.all(pending.splice(0)); }
    return true;
  };
  window.setTimeline = function (tl) { TL = tl; titlesFor = null; brandFor = null; topFor = null; };
})();
