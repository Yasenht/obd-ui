#!/usr/bin/env node
// Checks the server's 3D model catalog the way the DriveScope app reads it.
//
// It calls GET <base>/garage/models/ with a signed-in user's token, applies
// every rule the app applies to each record (lib/models/garage_model.dart,
// lib/data/garage_model_library.dart, lib/services/garage_model_matcher.dart),
// downloads each model file and photo, and says what the app would show.
//
// Usage (Node 18+, no packages):
//   GARAGE_TOKEN=<access token> node tool/garage/check_catalog.mjs \
//     --make Volkswagen --model Golf --year 1999 --bodyType hatchback \
//     [--generationId volkswagen/golf/mk4] [--trim ...] [--market ...]
//
// Optional: GARAGE_API_BASE (default https://backend-obd.onrender.com/api),
// GARAGE_CDN_HOST (comma-separated extra file hosts, as in the app build).
// The token is read from the environment and never printed.

import { createHash } from 'node:crypto';

const base = (process.env.GARAGE_API_BASE ?? 'https://backend-obd.onrender.com/api').replace(/\/$/, '');
const token = process.env.GARAGE_TOKEN?.trim();
const apiHost = new URL(base).host;
const allowedHosts = new Set([apiHost, ...(process.env.GARAGE_CDN_HOST ?? '')
  .split(',').map((h) => h.trim().toLowerCase()).filter(Boolean)]);

const args = Object.fromEntries(process.argv.slice(2).reduce((pairs, value, i, all) =>
  value.startsWith('--') ? [...pairs, [value.slice(2), all[i + 1]]] : pairs, []));
const QUERY_KEYS = ['make', 'model', 'year', 'generationId', 'trim', 'bodyType', 'market'];
const query = Object.fromEntries(QUERY_KEYS.filter((k) => args[k]).map((k) => [k, args[k]]));

let failures = 0;
let warnings = 0;
const ok = (text) => console.log(`  PASS  ${text}`);
const fail = (text) => { failures++; console.log(`  FAIL  ${text}`); };
const warn = (text) => { warnings++; console.log(`  WARN  ${text}`); };
const info = (text) => console.log(`        ${text}`);

// Same as catalogSearchKey in lib/models/vehicle_catalog_data.dart (Latin part).
const key = (value) => String(value ?? '').toLowerCase().normalize('NFD')
  .replace(/[\u0300-\u036f]/g, '').replaceAll('&', 'and')
  .replace(/[\u064B-\u0652\u0640]/g, '').replace(/[^a-z0-9\u0621-\u064A]+/g, '');
const text = (v) => (typeof v === 'string' && v.trim() ? v.trim() : null);
const SAFE_ID = /^[A-Za-z0-9_-]{1,80}$/;
const SAFE_VERSION = /^[A-Za-z0-9_.-]{1,32}$/;
const SHA = /^[0-9a-f]{64}$/;
const PROVIDER_ID = /^[a-z0-9_-]{1,40}$/;
const PAINTS = ['silver', 'black', 'grey', 'blue', 'red', 'white'];
const BODY_TYPES = ['sedan', 'hatchback', 'liftback', 'wagon', 'coupe', 'convertible', 'roadster',
  'suv', 'crossover', 'pickup', 'van', 'minivan', 'truck', 'bus'];
const MAX_BYTES = 24 * 1024 * 1024;
const MAX_TRIANGLES = 400000;
const REFUSED_EXTENSIONS = ['KHR_draco_mesh_compression', 'KHR_texture_basisu'];

const absolute = (value) => (typeof value === 'string' && value.startsWith('/')
  ? new URL(value, base).toString() : value);

/** Mirrors GarageModelInfo.problem in lib/models/garage_model.dart. */
function problem(raw) {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return 'not an object';
  if (raw.format !== 'glb') return 'format must be "glb"';
  if (!text(raw.id) || !SAFE_ID.test(text(raw.id))) return 'id missing or not [A-Za-z0-9_-]{1,80}';
  if (!text(raw.version) || !SAFE_VERSION.test(text(raw.version))) return 'version missing or not [A-Za-z0-9_.-]{1,32}';
  const c = raw.coverage;
  const body = BODY_TYPES.includes(c?.bodyType);
  if (!c || typeof c !== 'object'
    || (c.kind === 'bodyType' ? !body : !(text(c.make) && text(c.model)))) {
    return 'coverage missing: needs kind + make + model, or kind "bodyType" + bodyType';
  }
  if (!(typeof raw.sizeBytes === 'number' && raw.sizeBytes > 0)) return 'sizeBytes missing';
  if (!SHA.test(String(raw.sha256 ?? '').toLowerCase())) return 'sha256 missing or not 64 hex characters';
  if (!text(raw.license?.name)) return 'license.name missing';
  if (!text(raw.source)) return 'source missing';
  let url;
  try { url = new URL(raw.url); } catch { url = null; }
  if (!url || url.protocol !== 'https:' || !url.host) return 'url missing or not https://';
  if (raw.provider != null && !PROVIDER_ID.test(text(raw.provider?.id) ?? '')) {
    return 'provider invalid: needs id [a-z0-9_-]';
  }
  return null;
}

/** The app's match kind for this record (GarageModelMatcher), with reasons. */
function predict(raw) {
  const c = raw.coverage;
  if (raw.provider?.placeholder === true) return ['dropped (provider placeholder)', []];
  if (c.kind === 'bodyType') return ['approximate (generic body type; needs the user\'s approval)', ['genericShape']];
  if (key(c.make) !== key(query.make) || key(c.model) !== key(query.model)) {
    return [`not a candidate: make/model "${c.make} ${c.model}" ≠ "${query.make} ${query.model}" after normalising`, []];
  }
  const diff = [];
  let sameGeneration = true;
  const year = Number(query.year) || null;
  const inRange = year != null && (c.yearFrom == null || year >= c.yearFrom) && (c.yearTo == null || year <= c.yearTo);
  if (query.generationId && c.generationId) {
    if (query.generationId !== c.generationId) { diff.push('generationDiffers'); sameGeneration = false; }
  } else {
    diff.push('generationUnknown');
    if (!inRange) sameGeneration = false;
  }
  if (year == null) diff.push('yearUnknown'); else if (!inRange) diff.push('yearOutside');
  if (!query.bodyType || !c.bodyType) diff.push('bodyTypeUnknown');
  else if (query.bodyType !== c.bodyType) { diff.push('bodyTypeDiffers'); sameGeneration = false; }
  if (!query.trim || !(c.trims?.length)) diff.push('trimUnknown');
  else if (!c.trims.some((t) => key(t) === key(query.trim))) diff.push('trimDiffers');
  if (raw.provider?.generatedFromImage) diff.push('generatedFromPhoto');
  if (query.market && c.markets?.length && !c.markets.includes(query.market)) diff.push('marketDiffers');
  const kind = diff.length === 0 ? 'exact' : sameGeneration ? 'generation' : 'approximate (needs the user\'s approval)';
  return [kind, diff];
}

async function fetchChecked(url, accept) {
  const target = new URL(url);
  const headers = { Accept: accept };
  // The app sends the token to the API host only.
  if (token && target.host === apiHost) headers.Authorization = `Bearer ${token}`;
  return fetch(target, { headers, redirect: 'manual', signal: AbortSignal.timeout(30000) });
}

function inspectGlb(bytes) {
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  if (bytes.length < 20 || view.getUint32(0, true) !== 0x46546c67) return { error: 'not a GLB (no "glTF" magic)' };
  if (view.getUint32(4, true) !== 2) return { error: `glTF version ${view.getUint32(4, true)}, needs 2` };
  const jsonLength = view.getUint32(12, true);
  if (view.getUint32(16, true) !== 0x4e4f534a) return { error: 'first chunk is not JSON' };
  const json = JSON.parse(new TextDecoder().decode(bytes.subarray(20, 20 + jsonLength)));
  let triangles = 0;
  for (const mesh of json.meshes ?? []) {
    for (const p of mesh.primitives ?? []) {
      const count = p.indices != null ? json.accessors?.[p.indices]?.count : json.accessors?.[p.attributes?.POSITION]?.count;
      triangles += Math.floor((count ?? 0) / 3);
    }
  }
  const external = [...(json.buffers ?? []), ...(json.images ?? [])].some((item) => item.uri && !item.uri.startsWith('data:'));
  const names = (json.nodes ?? []).map((n) => n.name).filter(Boolean);
  return {
    triangles,
    external,
    required: json.extensionsRequired ?? [],
    nodes: json.nodes?.length ?? 0,
    meshes: json.meshes?.length ?? 0,
    materials: (json.materials ?? []).map((m) => m.name ?? '(unnamed)'),
    wheels: ['wheel_front_left', 'wheel_front_right', 'wheel_rear_left', 'wheel_rear_right'].filter((n) => names.includes(n)).length,
    spin: names.some((n) => /^spin(_\d+)?$/.test(n)),
    normals: (json.meshes ?? []).every((m) => (m.primitives ?? []).every((p) => p.attributes?.NORMAL != null)),
  };
}

/** true when the app would download and accept the file. */
async function checkFile(raw) {
  const before = failures;
  const url = raw.url;
  const host = new URL(url).host;
  if (!allowedHosts.has(host)) {
    fail(`file host ${host} is not allowed in the app (allowed: ${[...allowedHosts].join(', ')}). Serve it from ${apiHost} or add the host to GARAGE_CDN_HOST at build time`);
    return;
  }
  const expires = raw.provider?.urlExpiresAt ? Date.parse(raw.provider.urlExpiresAt) : null;
  if (expires != null && expires - Date.now() < 10000) {
    fail('provider.urlExpiresAt is already past (or within 10 s): the app will not even try to download');
    return;
  }
  let response;
  try { response = await fetchChecked(url, 'model/gltf-binary,application/octet-stream'); } catch (e) {
    fail(`download failed: ${e.message}`);
    return;
  }
  if (response.status >= 300 && response.status < 400) {
    fail(`file answered ${response.status} redirect to ${response.headers.get('location') ? new URL(response.headers.get('location'), url).host : '?'}: the app follows no redirects. Serve the bytes directly`);
    return;
  }
  if (response.status !== 200) {
    const meaning = { 401: 'app shows «رُفض تنزيل المجسّم»', 403: 'app treats it as an expired link, renews once, then «انتهت صلاحية رابط المجسّم»', 404: 'app shows «الخادم لم يقدّم المجسّم»', 410: 'treated as expired', 429: 'app shows «بلغ المزوّد حد الطلبات»' }[response.status] ?? 'app shows «الخادم لم يقدّم المجسّم»';
    fail(`file answered HTTP ${response.status} (${meaning})${host === apiHost ? '. The app sends the user\'s Bearer token here' : '. The app sends no token to this host'}`);
    return;
  }
  ok(`file answers 200${host === apiHost ? ' with the user\'s token' : ' without a token'}`);
  const bytes = new Uint8Array(await response.arrayBuffer());
  if (bytes.length > MAX_BYTES) fail(`file is ${bytes.length} bytes; the app's limit is ${MAX_BYTES}`);
  if (bytes.length !== raw.sizeBytes) fail(`size: served ${bytes.length} bytes, record says sizeBytes ${raw.sizeBytes} → app rejects («ملف المجسّم غير سليم»)`);
  else ok(`size ${bytes.length} = sizeBytes`);
  const sha = createHash('sha256').update(bytes).digest('hex');
  if (sha !== String(raw.sha256).toLowerCase()) fail('sha256 of the served bytes differs from the record → app rejects («ملف المجسّم غير سليم»)');
  else ok('sha256 matches');
  const glb = inspectGlb(bytes);
  if (glb.error) { fail(glb.error); return; }
  const refused = glb.required.filter((e) => REFUSED_EXTENSIONS.includes(e));
  if (refused.length) fail(`uses ${refused.join(', ')}: the engine refuses Draco and KTX2`);
  if (glb.external) fail('buffers or images point to external files: the app refuses them');
  if (glb.triangles > MAX_TRIANGLES) fail(`${glb.triangles} triangles; limit ${MAX_TRIANGLES}`);
  if (!refused.length && !glb.external && glb.triangles <= MAX_TRIANGLES) ok(`GLB 2.0, ${glb.triangles} triangles, ${glb.meshes} mesh(es), ${glb.nodes} node(s)`);
  info(`materials: ${glb.materials.join(', ') || 'none'}; separate wheels: ${glb.wheels}/4${glb.spin ? ' with spin nodes' : ''}; normals: ${glb.normals ? 'yes' : 'no (the engine computes them for provider files)'}`);
  if (raw.provider && glb.wheels === 0 && raw.provider.generatedFromImage !== true) {
    warn('one-piece model but provider.generatedFromImage is not true: the app may call it an exact match and expect parts');
  }
  return failures === before;
}

async function checkImage(url, label) {
  const host = new URL(url).host;
  if (!allowedHosts.has(host)) { fail(`${label}: host ${host} not allowed in the app`); return; }
  try {
    const response = await fetchChecked(url, 'image/webp,image/png,image/jpeg');
    const type = response.headers.get('content-type') ?? '';
    if (response.status === 200 && type.startsWith('image/')) ok(`${label}: 200 ${type}`);
    else fail(`${label}: HTTP ${response.status} ${type}`);
  } catch (e) { fail(`${label}: ${e.message}`); }
}

async function main() {
  console.log(`DriveScope garage catalog check — ${new Date().toISOString()}`);
  console.log(`API ${base}; file hosts allowed: ${[...allowedHosts].join(', ')}`);
  console.log(`Query: ${JSON.stringify(query)}`);
  if (!query.make || !query.model) { console.log('Give at least --make and --model.'); process.exit(2); }
  if (!token) console.log('No GARAGE_TOKEN: the endpoint needs a signed-in user, so expect 401.');

  console.log('\n1. Catalog request');
  const url = new URL(`${base}/garage/models/`);
  for (const [k, v] of Object.entries(query)) url.searchParams.set(k, v);
  let response;
  try {
    response = await fetch(url, { headers: { Accept: 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) }, signal: AbortSignal.timeout(60000) });
  } catch (e) { fail(`request failed: ${e.message}`); return finish(); }
  const body = await response.json().catch(() => null);
  if (response.status !== 200) {
    fail(`GET /garage/models/ answered HTTP ${response.status}: ${JSON.stringify(body?.messages ?? body)?.slice(0, 300)}`);
    return finish();
  }
  ok('HTTP 200');
  if (body?.status !== true) fail('envelope: "status" is not true');
  const data = body?.data;
  const list = Array.isArray(data) ? data : data?.models ?? data?.items ?? data?.results;
  if (!Array.isArray(list)) { fail('no list in data.models (or data, items, results)'); return finish(); }
  ok(`${list.length} record(s) in ${Array.isArray(data) ? 'data' : 'data.models'}`);
  if (list.length === 0) {
    fail('empty list: the app shows the bundled body-type shape. If CarImagesAPI has this car, the backend did not return it (keys, CARIMAGES_ENABLED, make/model mapping)');
  }
  if (list.length > 20) warn(`${list.length} records; the contract says at most 20`);

  let providerAccepted = 0;
  for (const [index, item] of list.entries()) {
    const raw = item && typeof item === 'object' ? { ...item, url: absolute(item.url) } : item;
    if (raw?.provider && typeof raw.provider === 'object') {
      raw.provider = { ...raw.provider, previewUrl: absolute(raw.provider.previewUrl),
        previewUrls: Object.fromEntries(Object.entries(raw.provider.previewUrls ?? {}).map(([k, v]) => [k, absolute(v)])) };
    }
    console.log(`\n2.${index + 1} Record ${raw?.id ?? '(no id)'}${raw?.provider ? ` — provider ${raw.provider.id}` : ' — not from a provider'}`);
    const why = problem(raw);
    if (why) { fail(`the app drops this record: ${why}`); continue; }
    ok('the app reads the record');
    if (raw.verification !== 'approved' || raw.publication !== 'published') {
      warn(`verification "${raw.verification}", publication "${raw.publication}": the app only shows approved + published (others count as «under review»)`);
    }
    const [kind, diff] = predict(raw);
    info(`app match: ${kind}${diff.length ? ` — differences: ${diff.join(', ')}` : ''}`);
    if (kind.startsWith('not a candidate')) fail(kind);
    if (raw.provider) {
      const p = raw.provider;
      if (p.placeholder === true) warn('placeholder: true — the app never shows it; better not to return it');
      if (p.watermarked !== true && p.watermarked !== false) warn('provider.watermarked missing');
      if (p.generatedFromImage !== true) warn('provider.generatedFromImage is not true (CarImagesAPI 3D is generated from a photo)');
      if (!raw.lengthMetres) warn('lengthMetres missing: the app uses a typical length for the body type');
      else if (raw.lengthMetres < 2 || raw.lengthMetres > 20) fail(`lengthMetres ${raw.lengthMetres} outside 2–20: ignored`);
      if (!raw.coverage.generationId) warn('coverage.generationId missing: the app can at best say «تطابق الجيل» only if the year is in range, else «تقريبي»');
      if (p.cacheUntil && Number.isNaN(Date.parse(p.cacheUntil))) fail('provider.cacheUntil is not an ISO date');
      if (p.urlExpiresAt && Number.isNaN(Date.parse(p.urlExpiresAt))) fail('provider.urlExpiresAt is not an ISO date');
      const bad = Object.keys(p.previewUrls ?? {}).filter((k) => !PAINTS.includes(k));
      if (bad.length) warn(`previewUrls keys ignored by the app: ${bad.join(', ')}`);
      if (p.previewUrl) await checkImage(p.previewUrl, 'previewUrl');
      for (const [colour, link] of Object.entries(p.previewUrls ?? {})) {
        if (PAINTS.includes(colour)) await checkImage(link, `previewUrls.${colour}`);
      }
    }
    const fileOk = await checkFile(raw);
    if (raw.provider && fileOk && !kind.startsWith('not') && !kind.startsWith('dropped')) providerAccepted++;
  }

  console.log('\n3. What the app will show');
  if (providerAccepted === 0) {
    fail('no CarImagesAPI model reaches the screen for this vehicle: Driving Mode keeps the bundled body-type shape');
  } else {
    ok(`${providerAccepted} CarImagesAPI model(s) pass every check and can reach the screen`);
  }
  finish();
}

function finish() {
  console.log(`\nResult: ${failures} FAIL, ${warnings} WARN`);
  process.exit(failures ? 1 : 0);
}

await main();
