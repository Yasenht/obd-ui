// Small mesh helpers shared by the car importer. Geometry is plain arrays in
// metres: +Z is the front of the car, +Y is up, +X is the car's left side.
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { MeshoptDecoder, MeshoptEncoder, MeshoptSimplifier } from 'meshoptimizer';

await Promise.all([MeshoptDecoder.ready, MeshoptEncoder.ready, MeshoptSimplifier.ready]);

export const io = new NodeIO()
  .registerExtensions(ALL_EXTENSIONS)
  .registerDependencies({ 'meshopt.decoder': MeshoptDecoder, 'meshopt.encoder': MeshoptEncoder });

export const sub = (a, b) => a.map((v, i) => v - b[i]);
export const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
export const cross = (a, b) => [
  a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
export const unit = (a) => { const l = Math.hypot(...a) || 1; return a.map((v) => v / l); };

/** Every primitive of a document, baked into the car's frame.
 * [frame] maps a source point and direction to ours. */
export function read(document, frame = (p) => p) {
  const origin = frame([0, 0, 0]);
  const turn = (d) => sub(frame(d), origin);
  const out = [];
  for (const node of document.getRoot().listNodes()) {
    const mesh = node.getMesh();
    if (!mesh) continue;
    const m = node.getWorldMatrix();
    for (const primitive of mesh.listPrimitives()) {
      const position = primitive.getAttribute('POSITION');
      const normal = primitive.getAttribute('NORMAL');
      const uv = primitive.getAttribute('TEXCOORD_0');
      const uv1 = primitive.getAttribute('TEXCOORD_1');
      const count = position.getCount();
      const part = { p: [], n: [], uv: [], uv1: [], i: [] };
      for (let v = 0; v < count; v++) {
        const a = position.getElement(v, []);
        const b = normal.getElement(v, []);
        part.p.push(...frame([0, 1, 2].map((r) => m[r] * a[0] + m[4 + r] * a[1] + m[8 + r] * a[2] + m[12 + r])));
        part.n.push(...unit(turn([0, 1, 2].map((r) => m[r] * b[0] + m[4 + r] * b[1] + m[8 + r] * b[2]))));
        part.uv.push(...(uv?.getElement(v, []) ?? [0, 0]));
        part.uv1.push(...(uv1?.getElement(v, []) ?? [0, 0]));
      }
      part.i = [...(primitive.getIndices()?.getArray() ?? Array(count).keys())];
      let parent = node;
      const path = [];
      while (parent) { path.push(parent.getName()); parent = parent.getParentNode(); }
      out.push({ name: node.getName(), path, material: primitive.getMaterial()?.getName() ?? '', ...part });
    }
  }
  return out;
}

export const empty = () => ({ p: [], n: [], uv: [], uv1: [], i: [] });

export function append(to, from) {
  const base = to.p.length / 3;
  for (const key of ['p', 'n', 'uv', 'uv1']) for (const v of from[key]) to[key].push(v);
  for (const v of from.i) to.i.push(v + base);
  return to;
}

/** Keeps the triangles for which [test] holds (centre, face normal, corners). */
export function filter(part, test) {
  const map = new Map();
  const out = empty();
  for (let t = 0; t < part.i.length; t += 3) {
    const tri = [part.i[t], part.i[t + 1], part.i[t + 2]];
    const c = tri.map((v) => part.p.slice(v * 3, v * 3 + 3));
    const centre = [0, 1, 2].map((k) => (c[0][k] + c[1][k] + c[2][k]) / 3);
    if (!test(centre, unit(cross(sub(c[1], c[0]), sub(c[2], c[0]))), c, t / 3)) continue;
    for (const v of tri) {
      if (!map.has(v)) {
        map.set(v, out.p.length / 3);
        out.p.push(...part.p.slice(v * 3, v * 3 + 3));
        out.n.push(...part.n.slice(v * 3, v * 3 + 3));
        out.uv.push(...part.uv.slice(v * 2, v * 2 + 2));
        out.uv1.push(...part.uv1.slice(v * 2, v * 2 + 2));
      }
      out.i.push(map.get(v));
    }
  }
  return out;
}

/** Splits a part in buckets named by [key]. */
export function split(part, key) {
  const names = [];
  filter(part, (c, n, corners, t) => { names[t] = key(c, n, corners); return false; });
  return Object.fromEntries([...new Set(names)].map((name) =>
    [name, filter(part, (c, n, corners, t) => names[t] === name)]));
}

/** Number of the smooth region each triangle belongs to: neighbours joined
 * when they meet at less than [angle] degrees. Panel gaps are creases. */
export function regions(part, angle) {
  const key = new Map();
  const id = [];
  for (let v = 0; v < part.p.length / 3; v++) {
    const k = part.p.slice(v * 3, v * 3 + 3).map((x) => x.toFixed(4)).join();
    if (!key.has(k)) key.set(k, key.size);
    id.push(key.get(k));
  }
  const faces = [];
  const normals = [];
  filter(part, (c, n, corners, t) => {
    faces.push([0, 1, 2].map((k) => id[part.i[t * 3 + k]]));
    normals.push(n);
    return false;
  });
  const edges = new Map();
  faces.forEach((face, f) => {
    for (let k = 0; k < 3; k++) {
      const a = Math.min(face[k], face[(k + 1) % 3]);
      const b = Math.max(face[k], face[(k + 1) % 3]);
      const e = a * 1e6 + b;
      if (!edges.has(e)) edges.set(e, []);
      edges.get(e).push(f);
    }
  });
  const parent = faces.map((_, f) => f);
  const find = (x) => { while (parent[x] !== x) x = parent[x] = parent[parent[x]]; return x; };
  const limit = Math.cos((angle * Math.PI) / 180);
  for (const list of edges.values()) {
    if (list.length === 2 && dot(normals[list[0]], normals[list[1]]) > limit) {
      parent[find(list[0])] = find(list[1]);
    }
  }
  return faces.map((_, f) => find(f));
}

export function bounds(part) {
  const lo = [1e9, 1e9, 1e9];
  const hi = [-1e9, -1e9, -1e9];
  for (let v = 0; v < part.p.length; v++) {
    lo[v % 3] = Math.min(lo[v % 3], part.p[v]);
    hi[v % 3] = Math.max(hi[v % 3], part.p[v]);
  }
  return { lo, hi, centre: lo.map((v, k) => (v + hi[k]) / 2), size: hi.map((v, k) => v - lo[k]) };
}

/** [point] moves positions, [direction] normals. Mirroring flips the faces. */
export function map(part, point, direction = null, flip = false) {
  const out = { p: [], n: [], uv: [...part.uv], uv1: [...part.uv1], i: [...part.i] };
  for (let v = 0; v < part.p.length; v += 3) {
    out.p.push(...point(part.p.slice(v, v + 3), part.n.slice(v, v + 3)));
    const n = part.n.slice(v, v + 3);
    out.n.push(...unit(direction ? direction(n) : n));
  }
  if (flip) {
    for (let t = 0; t < out.i.length; t += 3) [out.i[t + 1], out.i[t + 2]] = [out.i[t + 2], out.i[t + 1]];
  }
  return out;
}

export const move = (part, d) => map(part, (p) => p.map((v, k) => v + d[k]));

/** The same surface seen from inside, pulled in by [depth]. */
export const lining = (part, depth) =>
  map(part, (p, n) => p.map((v, k) => v - n[k] * depth), (n) => n.map((v) => -v), true);

/** Fewer triangles, keeping the outline within [error] (fraction of size).
 * [textured] keeps texture seams where they are. */
export function simplify(part, ratio, error = 0.01, textured = false) {
  const key = new Map();
  const remap = [];
  const welded = empty();
  for (let v = 0; v < part.p.length / 3; v++) {
    const k = [...part.p.slice(v * 3, v * 3 + 3).map((x) => x.toFixed(4)),
      ...part.n.slice(v * 3, v * 3 + 3).map((x) => x.toFixed(1)),
      ...(textured ? [...part.uv.slice(v * 2, v * 2 + 2), ...part.uv1.slice(v * 2, v * 2 + 2)].map((x) => x.toFixed(4)) : [])].join();
    if (!key.has(k)) {
      key.set(k, welded.p.length / 3);
      welded.p.push(...part.p.slice(v * 3, v * 3 + 3));
      welded.n.push(...part.n.slice(v * 3, v * 3 + 3));
      welded.uv.push(...part.uv.slice(v * 2, v * 2 + 2));
      welded.uv1.push(...part.uv1.slice(v * 2, v * 2 + 2));
    }
    remap.push(key.get(k));
  }
  welded.i = part.i.map((v) => remap[v]);
  const target = Math.floor((welded.i.length * ratio) / 3) * 3;
  const [indices] = MeshoptSimplifier.simplify(
    new Uint32Array(welded.i), new Float32Array(welded.p), 3, target, error, textured ? ['LockBorder'] : ['Permissive']);
  welded.i = [...indices];
  return filter(welded, () => true);
}
