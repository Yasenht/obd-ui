// محرك إطارات الفيديو التعريفي: يرسم حالة المسرح عند الزمن t من TIMELINE
// بشكل حتمي (نفس t => نفس الإطار) ليُصوَّر بـ Chrome بلا واجهة.
// مبني على compositor/engine.js مع لوحة نص عربية، وحركة أهدأ، وخلفية بسيطة.
/* eslint-disable no-undef */
(function () {
  'use strict';
  const $ = (s) => document.querySelector(s);
  const clamp = (v, a = 0, b = 1) => Math.max(a, Math.min(b, v));
  const lerp = (a, b, k) => a + (b - a) * k;
  const ease = {
    linear: (k) => k,
    inOut: (k) => (k < 0.5 ? 4 * k * k * k : 1 - Math.pow(-2 * k + 2, 3) / 2),
    sine: (k) => -(Math.cos(Math.PI * k) - 1) / 2,
    out: (k) => 1 - Math.pow(1 - k, 3),
    outQuint: (k) => 1 - Math.pow(1 - k, 5),
    in: (k) => k * k * k,
    outBack: (k) => { const c1 = 1.2, c3 = c1 + 1; return 1 + c3 * Math.pow(k - 1, 3) + c1 * Math.pow(k - 1, 2); },
  };
  const ramp = (t, start, dur, fn = ease.out) => fn(clamp((t - start) / dur));
  const esc = (s) => String(s ?? '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');

  const SCREEN_W = 404, SCREEN_H = 875, LOGICAL_W = 390, LOGICAL_H = 844;
  const PHONE_W = 432, PHONE_H = 905;
  const SX = SCREEN_W / LOGICAL_W, SY = SCREEN_H / LOGICAL_H;
  const XF = 0.75; // مدة الانتقال بين المشاهد = نبضة موسيقية

  // ---------- الهواتف (حتى 3) ----------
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
      </div>
      <div class="label hidden"><i></i></div>`;
    phonesEl.appendChild(el);
    return {
      el, zoom: el.querySelector('.zoomwrap'), a: el.querySelector('img.a'), b: el.querySelector('img.b'),
      taps: el.querySelector('.taps'), hls: el.querySelector('.hls'), sb: el.querySelector('.statusbar'),
      label: el.querySelector('.label'), labelText: el.querySelector('.label i'),
    };
  }
  for (let i = 0; i < 3; i++) phones.push(makePhone());

  // ---------- الخلفية: توهجان يتحركان ببطء شديد ----------
  function renderBackground(t) {
    const W = (TL && TL.size && TL.size.w) || 1920, H = (TL && TL.size && TL.size.h) || 1080;
    $('#glowA').style.transform = `translate(${W * 0.55 + Math.sin(t * 0.05) * 120}px, ${-H * 0.17 + Math.cos(t * 0.04) * 70}px)`;
    $('#glowB').style.transform = `translate(${-W * 0.06 + Math.cos(t * 0.035) * 110}px, ${H * 0.48 + Math.sin(t * 0.06) * 60}px)`;
  }

  let TL = null;
  function sceneAt(t) {
    const ss = TL.scenes;
    for (let i = 0; i < ss.length; i++) if (t >= ss[i].start && t < ss[i].end) return i;
    return ss.length - 1;
  }

  // مفاتيح زمنية مع easing: keys = [{at, dur?, ease?, ...props}]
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
    const k = (ease[next.ease || 'sine'])(clamp((lt - start) / dur));
    for (const p of props) out[p] = lerp(fromBase[p], toBase[p], k);
    return out;
  }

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
  function curPrev(screens, lt) {
    let cur = null, prev = null;
    for (const s of screens) if (s.at <= lt) { prev = cur; cur = s; }
    return { cur, prev };
  }

  // قص داخل الشاشة لكل لقطة على حدة: crop = [zx, zy, zs] بالإحداثيات المنطقية
  function cropTransform(entry) {
    if (!entry || !entry.crop) return 'none';
    const [zx, zy, zs] = entry.crop;
    let tx = SCREEN_W / 2 - zx * SX * zs, ty = SCREEN_H / 2 - zy * SY * zs;
    tx = clamp(tx, SCREEN_W - SCREEN_W * zs, 0);
    ty = clamp(ty, SCREEN_H - SCREEN_H * zs, 0);
    return `translate(${tx}px, ${ty}px) scale(${zs})`;
  }

  const pending = [];
  function setImg(img, src) {
    if (!src) return;
    const full = TL.base + src;
    if (img.dataset.src === full) return;
    img.dataset.src = full;
    img.src = full;
    pending.push(img.decode().catch(() => {}));
  }

  function renderPhone(p, cfg, lt, ctx) {
    if (!cfg) { p.el.style.display = 'none'; return; }
    p.el.style.display = 'block';
    const cam = keyframe(cfg.camera, lt, ['x', 'y', 's', 'ry', 'zs', 'zx', 'zy'],
      { x: 520, y: 540, s: 1, ry: 0, zs: 1, zx: 195, zy: 422 });
    // دخول وخروج ناعمان (انزلاق خفيف + تلاشٍ) إلا إذا استمر الهاتف بين مشهدين
    let enter = 1, exit = 0;
    if (!cfg.continuousIn) enter = ramp(lt, cfg.enterDelay || 0, 0.9, ease.outQuint);
    if (!cfg.continuousOut) exit = ramp(lt, (cfg.exitAt ?? ctx.dur) - XF, XF, ease.sine);
    const dx = (1 - enter) * (cfg.enterFrom ?? -70) + exit * -30;
    const float = Math.sin(ctx.global * 0.6 + (cfg.phase || 0)) * 3;
    p.el.style.opacity = String(enter * (1 - exit));
    p.el.style.transform = `translate(${cam.x - PHONE_W / 2 + dx}px, ${cam.y - PHONE_H / 2 + float}px) perspective(2400px) rotateY(${cam.ry + (1 - enter) * 8}deg) scale(${cam.s})`;
    if (cam.zs !== 1) {
      const fx = cam.zx * SX, fy = cam.zy * SY;
      let tx = SCREEN_W / 2 - fx * cam.zs, ty = SCREEN_H / 2 - fy * cam.zs;
      tx = clamp(tx, SCREEN_W - SCREEN_W * cam.zs, 0);
      ty = clamp(ty, SCREEN_H - SCREEN_H * cam.zs, 0);
      p.zoom.style.transform = `translate(${tx}px, ${ty}px) scale(${cam.zs})`;
    } else p.zoom.style.transform = 'none';

    // الشاشة: تلاشٍ ناعم بين اللقطات الثابتة، وإطارات حقيقية للحركات
    const { cur, prev } = curPrev(cfg.screens, lt);
    const src = screenSrc(cfg.screens, lt);
    const xf = cur && prev && cur.xfade ? clamp((lt - cur.at) / cur.xfade) : 1;
    if (xf < 1) {
      setImg(p.a, screenSrc([prev], lt));
      setImg(p.b, src);
      p.a.style.transform = cropTransform(prev);
      p.b.style.transform = cropTransform(cur);
      p.b.style.opacity = String(ease.sine(xf));
    } else {
      setImg(p.a, src);
      p.a.style.transform = cropTransform(cur);
      p.b.style.opacity = '0';
    }
    p.sb.classList.toggle('light', !!(cur && cur.light));

    // أثر اللمس: يظهر قبل اللمسة بقليل، يضغط، ثم حلقة تتسع وتتلاشى
    let tapsHtml = '';
    for (const tap of cfg.taps || []) {
      const d = lt - tap.at;
      if (d < -0.55 || d > 0.95) continue;
      const x = tap.x * SX, y = tap.y * SY;
      const appear = clamp((d + 0.55) / 0.35);
      const dotO = d < 0.25 ? ease.out(appear) : clamp(1 - (d - 0.25) / 0.45);
      const press = d > -0.08 && d < 0.14 ? 0.86 : 1;
      const ringK = clamp(d / 0.8);
      tapsHtml += `<div class="tap" style="left:${x}px;top:${y}px"><div class="dot" style="opacity:${dotO};transform:scale(${(0.75 + 0.25 * ease.out(appear)) * press})"></div>` +
        (d >= 0 ? `<div class="ring" style="opacity:${(1 - ringK) * 0.95};transform:scale(${1 + ringK * 1.5})"></div>` : '') + `</div>`;
    }
    p.taps.innerHTML = tapsHtml;

    // إطار مضيء حول عنصر مهم
    let hlHtml = '';
    for (const h of cfg.highlights || []) {
      if (lt < h.from - 0.05 || lt > h.to + 0.5) continue;
      const k = ramp(lt, h.from, 0.45, ease.sine) * (1 - ramp(lt, h.to, 0.45, ease.sine));
      const pulse = 0.5 + 0.5 * Math.sin((lt - h.from) * 3.2);
      const [x, y, w, hh] = h.rect;
      hlHtml += `<div class="hl" style="left:${x * SX - 7}px;top:${y * SY - 7}px;width:${w * SX + 14}px;height:${hh * SY + 14}px;opacity:${k};` +
        `box-shadow:0 0 ${16 + 16 * pulse}px rgba(255,211,105,${0.4 + 0.3 * pulse}), inset 0 0 12px rgba(255,211,105,.18)"></div>`;
    }
    p.hls.innerHTML = hlHtml;

    if (cfg.label) {
      p.label.classList.remove('hidden');
      p.labelText.textContent = cfg.label;
      p.label.style.opacity = String(ramp(lt, (cfg.enterDelay || 0) + 0.5, 0.6, ease.out));
    } else p.label.classList.add('hidden');
  }

  // ---------- لوحة النص ----------
  const panelEl = $('#panel');
  let panelFor = null;
  function renderPanel(scene, lt, dur, prevScene, nextScene) {
    const P = scene.panel;
    if (!P) { panelEl.style.display = 'none'; return; }
    panelEl.style.display = 'flex';
    if (panelFor !== scene.id) {
      panelFor = scene.id;
      panelEl.innerHTML =
        (P.kicker ? `<div class="kicker">${esc(P.kicker)}</div>` : '') +
        (P.step ? `<div class="step">${esc(P.step)}</div>` : '') +
        `<h1>${esc(P.title)}</h1><p>${esc(P.body)}</p><div class="rule"></div>`;
    }
    // يظهر النص أولاً (قبل حركة الهاتف) ويبقى كاملاً حتى نهاية المشهد
    const sameKicker = prevScene && prevScene.panel && P.kicker && prevScene.panel.kicker === P.kicker;
    const nextSameKicker = nextScene && nextScene.panel && P.kicker && nextScene.panel.kicker === P.kicker;
    const exitK = ramp(lt, dur - XF * 0.8, XF * 0.8, ease.sine);
    const kids = panelEl.children;
    for (let i = 0; i < kids.length; i++) {
      const el = kids[i];
      const isKicker = el.classList.contains('kicker');
      const keep = isKicker && sameKicker;
      const k = keep ? 1 : ramp(lt, 0.1 + i * 0.12, 0.8, ease.outQuint);
      const out = isKicker && nextSameKicker ? 0 : exitK;
      el.style.opacity = String(k * (1 - out));
      el.style.transform = `translateX(${-(1 - k) * 36 - out * 16}px)`;
    }
  }

  // ---------- عنوان علوي (مشاهد الهواتف الثلاثة) ----------
  const topEl = $('#toptitle');
  let topFor = null;
  function renderTop(scene, lt, dur) {
    if (!scene.top) { topEl.style.display = 'none'; return; }
    topEl.style.display = 'block';
    if (topFor !== scene.id) { topFor = scene.id; topEl.innerHTML = `<h2>${esc(scene.top.title)}</h2>${scene.top.body ? `<p>${esc(scene.top.body)}</p>` : ''}`; }
    const end = scene.top.until ?? dur;
    const k = ramp(lt, 0.15, 0.8, ease.outQuint) * (1 - ramp(lt, end - XF, XF, ease.sine));
    topEl.style.opacity = String(k);
    topEl.style.transform = `translateY(${(1 - k) * 18}px)`;
  }

  // ---------- الافتتاح والختام ----------
  const brandEl = $('#brand');
  let brandFor = null;
  function renderBrand(scene, lt, dur) {
    const B = scene.brand;
    if (!B) { brandEl.classList.add('hidden'); return; }
    brandEl.classList.remove('hidden');
    const from = B.from ?? 0;
    if (lt < from - 0.01) { brandEl.style.opacity = '0'; return; }
    brandEl.style.opacity = '1';
    if (brandFor !== scene.id) {
      brandFor = scene.id;
      brandEl.innerHTML = `<div class="mark">&#xf6b2;</div><div class="name">Drive<b>Scope</b></div>` +
        B.lines.map((l) => `<div class="line${l.big ? ' big' : ''}">${esc(l.text)}</div>`).join('') +
        (B.stores ? `<div class="stores">${B.stores.map((s) => `<span>${esc(s)}</span>`).join('')}</div>` : '') +
        (B.note ? `<div class="soon">${esc(B.note)}</div>` : '');
    }
    const kids = brandEl.children;
    const llt = lt - from;
    const out = B.fadeOut === false ? 0 : ramp(lt, dur - 1.0, 1.0, ease.sine);
    const starts = B.starts || [0.3, 1.2, 2.4, 3.6, 4.8, 6.0];
    for (let i = 0; i < kids.length; i++) {
      const k = ramp(llt, starts[i] ?? (0.3 + i * 1.0), 1.1, ease.outQuint);
      kids[i].style.opacity = String(k * (1 - out));
      const isMark = kids[i].classList.contains('mark');
      kids[i].style.transform = isMark ? `scale(${0.8 + 0.2 * ease.outBack(k)})` : `translateY(${(1 - k) * 22}px)`;
      if (isMark) kids[i].style.boxShadow = `0 30px 80px rgba(0,0,0,.45), 0 0 ${90 + 40 * Math.sin(lt * 1.2)}px rgba(255,211,105,${0.22 + 0.13 * k})`;
    }
  }

  // ---------- شريط الأقسام ----------
  const partsEl = $('#parts');
  const partNameEl = $('#partname');
  let partsBuilt = false;
  function renderParts(scene, lt, dur) {
    if (!partsBuilt) {
      partsEl.innerHTML = TL.parts.map(() => '<i></i>').join('');
      partsBuilt = true;
    }
    const show = !scene.brand && scene.partIdx != null;
    const k = show ? 1 : 0;
    partsEl.style.opacity = String(k * 0.95);
    partNameEl.style.opacity = String(k * 0.9);
    if (!show) return;
    const dots = partsEl.children;
    for (let i = 0; i < dots.length; i++) dots[i].className = i < scene.partIdx ? 'done' : i === scene.partIdx ? 'cur' : '';
    partNameEl.textContent = TL.parts[scene.partIdx].name;
  }

  window.renderAt = async function (t) {
    TL = TL || window.TIMELINE;
    const i = sceneAt(t);
    const scene = TL.scenes[i];
    const lt = t - scene.start, dur = scene.end - scene.start;
    renderBackground(t);
    const ctx = { dur, global: t };
    for (let k = 0; k < 3; k++) renderPhone(phones[k], scene.phones ? scene.phones[k] : null, lt, ctx);
    renderPanel(scene, lt, dur, TL.scenes[i - 1], TL.scenes[i + 1]);
    renderTop(scene, lt, dur);
    renderBrand(scene, lt, dur);
    renderParts(scene, lt, dur);
    const brandOn = !!scene.brand && lt >= (scene.brand.from ?? 0) - 0.4;
    $('#badge').classList.toggle('hidden', !scene.badge || brandOn);
    $('#brandmark').classList.toggle('hidden', brandOn);
    $('#progress').style.width = `${(t / TL.duration) * 100}%`;
    $('#progress').style.opacity = brandOn ? '0' : '0.85';
    const fin = ramp(t, 0, 1.0, ease.sine);
    const fout = ramp(t, TL.duration - 1.4, 1.4, ease.sine);
    $('#fade').style.opacity = String(Math.max(1 - fin, fout));
    if (pending.length) await Promise.all(pending.splice(0));
    return true;
  };
  window.setTimeline = function (tl) { TL = tl; panelFor = null; brandFor = null; topFor = null; partsBuilt = false; };
})();
