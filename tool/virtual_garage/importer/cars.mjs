// Converts the licensed source cars into the garage's own layout:
//
//     node cars.mjs <folder with the four source .glb files>
//
// Sources and licences: ATTRIBUTION.md. Every model ends up in metres, facing
// +Z, with named parts (doors, hood, wheels), named materials and no logos or
// number plates.
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { Document } from '@gltf-transform/core';
import {
  EXTMeshoptCompression, EXTTextureWebP, KHRMaterialsClearcoat, KHRMeshQuantization,
} from '@gltf-transform/extensions';
import { dedup, meshopt, prune, weld } from '@gltf-transform/functions';
import { MeshoptEncoder } from 'meshoptimizer';
import { decode, encode, paint } from './image.mjs';
import {
  append, bounds, empty, filter, io, lining, map, move, read, regions, simplify, split,
} from './mesh.mjs';

const source = process.argv[2];
const output = new URL('../../../assets/virtual_garage/models/', import.meta.url).pathname;
const load = async (name, frame) => {
  const document = await io.read(join(source, `${name}.glb`));
  return { parts: read(document, frame), images: document.getRoot().listTextures().map((t) => t.getImage()) };
};

const sedan = await load('sedan', ([x, y, z]) => [z * 0.01, y * 0.01, -x * 0.01]);
const coupe = await load('coupe');
const hatch = await load('hatch');
const suv = await load('suv');
const V = (degrees) => Math.PI * degrees / 180;

// ---------------- textures ----------------

const textures = {
  occlusion: encode(decode(coupe.images[2], 1024, 1024), 60),
  tireside: encode(decode(coupe.images[11], 512, 512), 85),
  tiretread: encode(decode(coupe.images[12], 256, 64), 85),
  disc: encode(decode(coupe.images[8], 64, 64), 80),
  dash: encode(decode(coupe.images[6], 512, 128), 80),
  // The body colour comes from the app: the atlas keeps only shade and gaps.
  hatch: encode(paint(decode(hatch.images[2], 1024, 1024), (r, g, b) => {
    const light = Math.max(r, g, b);
    if (b > r * 1.35 && b > 0.3) { const v = Math.min(1, light / 0.83); return [v, v, v]; }
    return b > r * 1.6 ? [0.015, 0.015, 0.018] : [r, g, b];
  }), 82),
  suv: encode(paint(decode(suv.images[0], 1024, 1024), (r, g, b, x, y) =>
    {
    if (x > 0.83 && y > 0.645 && y < 0.7) return [0.05, 0.05, 0.055]; // number plate
    if ((x > 0.84 && x < 0.945 && y < 0.085) || (x > 0.945 && y > 0.05 && y < 0.125)) return [r * 0.12, g * 0.12, b * 0.12]; // plain dark grille
    return [r, g, b];
  }), 82),
  suvNormal: encode(decode(suv.images[2], 1024, 1024), 80),
};

// ---------------- materials ----------------
// Names are the engine's slots: paint, glass, rim, seat, interior, headlight…

const MATERIALS = {
  paint: { color: [0.5, 0.5, 0.52], metal: 0.4, rough: 0.35, coat: 1, double: true },
  paint_hatch: { like: 'paint', map: 'hatch' },
  paint_suv: { like: 'paint', map: 'suv', normal: 'suvNormal' },
  paint_shaded: { like: 'paint', occlusion: 'occlusion' },
  trim_paint: { color: [0.012, 0.012, 0.014], metal: 0.2, rough: 0.28, coat: 1, occlusion: 'occlusion', double: true },
  glass: { color: [0.02, 0.024, 0.028], rough: 0.03, alpha: 0.55 },
  lens: { color: [0.9, 0.93, 0.95], rough: 0.02, alpha: 0.1 },
  lens_red: { color: [0.35, 0.004, 0.004], rough: 0.03, alpha: 0.42 },
  gloss_black: { color: [0.006, 0.006, 0.007], rough: 0.12, coat: 1 },
  black_trim: { color: [0.012, 0.012, 0.013], rough: 0.6, double: true },
  black_shaded: { color: [0.008, 0.008, 0.009], rough: 0.75, occlusion: 'occlusion', double: true },
  chrome: { color: [0.78, 0.79, 0.8], metal: 1, rough: 0.14 },
  mirror: { color: [0.86, 0.87, 0.88], metal: 1, rough: 0.02 },
  lamp_housing: { color: [0.22, 0.225, 0.23], metal: 0.9, rough: 0.25 },
  lamp_red: { color: [0.16, 0.002, 0.002], rough: 0.2 },
  headlight: { color: [0.82, 0.85, 0.88], rough: 0.08 },
  taillight: { color: [0.42, 0.006, 0.006], rough: 0.15 },
  turn_left: { color: [0.3, 0.29, 0.28], rough: 0.15 },
  turn_right: { color: [0.3, 0.29, 0.28], rough: 0.15 },
  headlight_lens: { like: 'headlight', alpha: 0.12, rough: 0.02 },
  taillight_lens: { color: [0.5, 0.01, 0.01], rough: 0.04, alpha: 0.35 },
  rim: { color: [0.6, 0.61, 0.63], metal: 0.9, rough: 0.28 },
  rim_accent: { color: [0.75, 0.76, 0.78], metal: 1, rough: 0.12 },
  rim_inner: { color: [0.02, 0.02, 0.022], metal: 0.5, rough: 0.6, double: true },
  rubber_side: { color: [0.016, 0.016, 0.017], rough: 0.72, normal: 'tireside' },
  rubber_tread: { color: [0.014, 0.014, 0.015], rough: 0.9, normal: 'tiretread' },
  disc: { color: [0.55, 0.55, 0.56], metal: 1, rough: 0.35 },
  caliper: { color: [0.45, 0.01, 0.008], rough: 0.25, coat: 1 },
  interior: { color: [0.03, 0.031, 0.034], rough: 0.7, double: true },
  interior_shaded: { like: 'interior', occlusion: 'occlusion' },
  seat: { color: [0.06, 0.058, 0.056], rough: 0.55 },
  seat_shaded: { like: 'seat', occlusion: 'occlusion' },
  dashboard: { color: [0.016, 0.016, 0.018], rough: 0.65, double: true },
  display: { color: [0.004, 0.004, 0.005], rough: 0.2, emissive: [0.35, 0.75, 1], emissiveMap: 'dash' },
  atlas: { color: [1, 1, 1], metal: 0.1, rough: 0.5, map: 'hatch', double: true },
  atlas_suv: { color: [1, 1, 1], metal: 0.15, rough: 0.35, map: 'suv', normal: 'suvNormal', double: true },
  plate: { color: [0.05, 0.05, 0.055], rough: 0.4 },
  underbody: { color: [0.006, 0.006, 0.007], rough: 0.95, double: true },
};
const material = (name) => {
  const { like, ...own } = MATERIALS[name];
  return like ? { ...MATERIALS[like], ...own } : own;
};
// The engine finds slots by name; variants share their slot's name.
const SLOT = {
  paint_hatch: 'paint', paint_suv: 'paint', paint_shaded: 'paint',
  interior_shaded: 'interior', seat_shaded: 'seat',
  headlight_lens: 'headlight', taillight_lens: 'taillight',
};

// ---------------- building ----------------

class Car {
  constructor() {
    this.nodes = { body: { at: [0, 0, 0], meshes: {} } };
    this.hinges = [];
    this.extras = {};
  }

  /** A node of its own, turning about [at] when [angle] is given. */
  node(name, at = [0, 0, 0], { axis, angle, extras, parent } = {}) {
    this.nodes[name] = { at, meshes: {}, extras, parent };
    if (angle) this.hinges.push({ name, axis, angle });
    return this;
  }

  add(node, slot, part) {
    if (!part?.i.length) return this;
    const target = this.nodes[node];
    const local = move(part, target.at.map((v) => -v));
    target.meshes[slot] = append(target.meshes[slot] ?? empty(), local);
    return this;
  }

  /** Where a point belongs: opens with a door, or stays on the body. */
  wheel(name, centre, radius, width, kit, design) {
    const right = centre[0] < 0;
    const hub = `wheel_${name}`;
    const fit = (part) => map(part, ([x, y, z]) => [x * width / 2, y * radius, z * radius]);
    this.nodes[hub] = { at: centre, meshes: {}, extras: { radius }, turn: right ? Math.PI : 0 };
    this.nodes[`brake|${name}`] = { name: 'brake', parent: hub, at: [0, 0, 0], meshes: {} };
    this.nodes[`spin|${name}`] = { name: 'spin', parent: hub, at: [0, 0, 0], meshes: {} };
    this.nodes[`tire|${name}`] = { name: 'tire', parent: `spin|${name}`, at: [0, 0, 0], meshes: {} };
    for (const [slot, part] of Object.entries(kit.tire)) this.add(`tire|${name}`, slot, fit(part));
    for (const [slot, part] of Object.entries(kit.brake)) this.add(`brake|${name}`, slot, fit(part));
    const order = [design, ...Object.keys(kit.rims).filter((d) => d !== design)];
    order.forEach((d, i) => {
      const key = `rim${i}|${name}`;
      this.nodes[key] = { name: `rim_design_${i + 1}`, parent: `spin|${name}`, at: [0, 0, 0], meshes: {} };
      for (const [slot, part] of Object.entries(kit.rims[d])) this.add(key, slot, fit(part));
    });
    return this;
  }

  wheels(front, rear, side, radius, width, kit, design) {
    for (const [axle, z] of [['front', front], ['rear', rear]]) {
      for (const [hand, sign] of [['left', 1], ['right', -1]]) {
        this.wheel(`${axle}_${hand}`, [sign * side, radius, z], radius, width, kit, design);
      }
    }
    return this;
  }

  anchors({ eye, ...spots }) {
    for (const [name, at] of Object.entries(spots)) this.nodes[`hotspot_${name}`] = { at, meshes: {} };
    if (eye) this.nodes.camera_driver = { at: eye, meshes: {} };
    return this;
  }

  async write(name, credit) {
    const document = new Document();
    document.getRoot().getAsset().copyright = credit;
    const root = document.createNode('vehicle');
    document.createScene().addChild(root);
    return emit(document, root, this, name);
  }
}

/** Adds the car's nodes under [root], then compresses and saves the file. */
async function emit(document, root, car, name) {
  document.getRoot().getAsset().generator = 'DriveScope tool/virtual_garage/importer';
  const buffer = document.getRoot().listBuffers()[0] ?? document.createBuffer();
  const coat = document.createExtension(KHRMaterialsClearcoat);
  const made = {};
  const texture = (key) => {
    document.createExtension(EXTTextureWebP).setRequired(true);
    return (made[`t:${key}`] ??= document.createTexture(key).setImage(textures[key]).setMimeType('image/webp'));
  };
  const use = (key) => {
    if (made[key]) return made[key];
    const m = material(key);
    const out = document.createMaterial(SLOT[key] ?? key)
      .setBaseColorFactor([...m.color, m.alpha ?? 1])
      .setMetallicFactor(m.metal ?? 0).setRoughnessFactor(m.rough)
      .setDoubleSided(Boolean(m.double));
    if (m.alpha) out.setAlphaMode('BLEND');
    if (m.coat) {
      out.setExtension('KHR_materials_clearcoat',
        coat.createClearcoat().setClearcoatFactor(m.coat).setClearcoatRoughnessFactor(0.03));
    }
    if (m.map) out.setBaseColorTexture(texture(m.map));
    if (m.normal) out.setNormalTexture(texture(m.normal));
    if (m.occlusion) {
      out.setOcclusionTexture(texture(m.occlusion));
      out.getOcclusionTextureInfo().setTexCoord(1);
    }
    if (m.emissive) out.setEmissiveFactor(m.emissive);
    if (m.emissiveMap) out.setEmissiveTexture(texture(m.emissiveMap));
    return (made[key] = out);
  };
  const accessor = (type, array) => document.createAccessor().setType(type).setArray(array).setBuffer(buffer);
  const nodes = {};
  const shared = new Map();
  for (const [key, { name: label, at, meshes, extras, parent, turn }] of Object.entries(car.nodes)) {
    const node = document.createNode(label ?? key).setTranslation(at);
    if (turn) node.setRotation([0, Math.sin(turn / 2), 0, Math.cos(turn / 2)]);
    if (extras) node.setExtras(extras);
    nodes[key] = node;
    (parent ? nodes[parent] : root).addChild(node);
    const slots = Object.entries(meshes);
    if (!slots.length) continue;
    // Wheels repeat: four corners, one geometry.
    const print = slots.map(([slot, part]) =>
      `${slot}:${part.p.length}:${part.p.slice(0, 30).map((x) => x.toFixed(4))}`).join('|');
    if (shared.has(print)) { node.setMesh(shared.get(print)); continue; }
    const mesh = document.createMesh(label ?? key);
    for (const [slot, part] of slots) {
      const m = material(slot);
      const primitive = document.createPrimitive().setMaterial(use(slot))
        .setIndices(accessor('SCALAR', new Uint32Array(part.i)))
        .setAttribute('POSITION', accessor('VEC3', new Float32Array(part.p)))
        .setAttribute('NORMAL', accessor('VEC3', new Float32Array(part.n)));
      if (m.map || m.normal || m.emissiveMap || m.occlusion) {
        primitive.setAttribute('TEXCOORD_0', accessor('VEC2', new Float32Array(part.uv)));
      }
      if (m.occlusion) primitive.setAttribute('TEXCOORD_1', accessor('VEC2', new Float32Array(part.uv1)));
      mesh.addPrimitive(primitive);
    }
    shared.set(print, mesh);
    node.setMesh(mesh);
  }
  for (const { name: part, axis, angle } of car.hinges) {
    const steps = 12;
    const times = new Float32Array(steps + 1);
    const turns = new Float32Array((steps + 1) * 4);
    for (let i = 0; i <= steps; i++) {
      const t = i / steps;
      const a = angle * (t * t * (3 - 2 * t)) / 2;
      times[i] = t * 0.7;
      turns.set([...axis.map((v) => v * Math.sin(a)), Math.cos(a)], i * 4);
    }
    const sampler = document.createAnimationSampler()
      .setInput(accessor('SCALAR', times)).setOutput(accessor('VEC4', turns));
    document.createAnimation(`${part}_open`).addSampler(sampler).addChannel(document.createAnimationChannel()
      .setTargetNode(nodes[part]).setTargetPath('rotation').setSampler(sampler));
  }
  await document.transform(
    // Materials stay apart even when they look the same: the name is the slot.
    weld(), dedup({ keepUniqueNames: true }), prune({ keepLeaves: true, keepAttributes: true }),
    meshopt({ encoder: MeshoptEncoder, level: 'high', quantizePosition: 14, quantizeNormal: 10, quantizeTexcoord: 12 }),
  );
  const bytes = await io.writeBinary(document);
  const file = `${name}.glb`;
  writeFileSync(join(output, file), bytes);
  let triangles = 0;
  for (const node of document.getRoot().listNodes()) {
    for (const p of node.getMesh()?.listPrimitives() ?? []) triangles += p.getIndices().getCount() / 3;
  }
  const size = bounds({ p: read(await io.readBinary(bytes)).flatMap((part) => part.p) }).size;
  console.log(name.padEnd(20), `${(bytes.length / 1024).toFixed(0)} KB`, triangles, 'triangles', size.map((v) => v.toFixed(2)).join(' x '));
  return {
    asset: `assets/virtual_garage/models/${file}`,
    sizeBytes: bytes.length,
    sha256: createHash('sha256').update(bytes).digest('hex'),
    dimensions: { length: round(size[2]), width: round(size[0]), height: round(size[1]) },
    triangles,
  };
}

const round = (v) => Math.round(v * 100) / 100;
const all = (parts, test) => parts.filter(test).reduce(append, empty());
const where = (part, test) => filter(part, test);

/** A closed, low-drag wheel, as on recent electric cars: ten vanes, a rim and
 * a cap. Radius 1 is the tyre. */
function aero() {
  const face = empty();
  const inner = empty();
  const patch = (out, rows, columns, at) => {
    const base = out.p.length / 3;
    for (let i = 0; i <= rows; i++) {
      for (let j = 0; j <= columns; j++) {
        const e = 1e-3;
        const p = at(i / rows, j / columns);
        const du = at(Math.min(1, i / rows + e), j / columns).map((v, k) => v - at(Math.max(0, i / rows - e), j / columns)[k]);
        const dv = at(i / rows, Math.min(1, j / columns + e)).map((v, k) => v - at(i / rows, Math.max(0, j / columns - e))[k]);
        let n = [du[1] * dv[2] - du[2] * dv[1], du[2] * dv[0] - du[0] * dv[2], du[0] * dv[1] - du[1] * dv[0]];
        const l = Math.hypot(...n) || 1;
        n = n.map((v) => v / l);
        if (n[0] < 0) n = n.map((v) => -v);
        out.p.push(...p);
        out.n.push(...n);
        out.uv.push(0, 0);
        out.uv1.push(0, 0);
      }
    }
    for (let i = 0; i < rows; i++) {
      for (let j = 0; j < columns; j++) {
        const q = base + i * (columns + 1) + j;
        const tri = [[q, q + 1, q + columns + 1], [q + 1, q + columns + 2, q + columns + 1]];
        for (const t of tri) {
          const [u, v, w] = t.map((k) => out.p.slice(k * 3, k * 3 + 3));
          const x = (v[1] - u[1]) * (w[2] - u[2]) - (v[2] - u[2]) * (w[1] - u[1]);
          out.i.push(...(x >= 0 ? t : [t[0], t[2], t[1]]));
        }
      }
    }
  };
  const ring = (r, turn, x) => [x, Math.sin(turn) * r, Math.cos(turn) * r];
  const vanes = 10;
  for (let k = 0; k < vanes; k++) {
    const from = (k / vanes) * Math.PI * 2;
    const step = (Math.PI * 2) / vanes;
    patch(face, 8, 6, (u, v) => {
      const r = 0.2 + u * 0.5;
      const gap = 0.055 / Math.max(r, 0.25);
      const turn = from + gap / 2 + v * (step - gap) + u * 0.28;
      return ring(r, turn, 0.9 - u * 0.05 - (1 - v) * 0.07 * u);
    });
  }
  patch(face, 3, 72, (u, v) => ring(0.7 + u * 0.1, v * Math.PI * 2, 0.86 + Math.sin(u * Math.PI) * 0.05));
  patch(face, 4, 36, (u, v) => ring(0.001 + u * 0.2, v * Math.PI * 2, 0.93 - u * u * 0.03));
  patch(inner, 1, 48, (u, v) => ring(0.18 + u * 0.6, v * Math.PI * 2, 0.72));
  return { rim: face, rim_inner: inner };
}

// ---------------- shared wheels ----------------
// One modern kit for every car: the coupe's tyre and brakes, three rims.
// Normalized: radius 1, half width 1, +X faces outwards.

const kit = (() => {
  const unitise = (part, centre, radius, half) =>
    map(part, ([x, y, z]) => [(x - centre[0]) / half, (y - centre[1]) / radius, (z - centre[2]) / radius]);
  const inner = (part) => {
    let low = 9;
    let high = 0;
    for (let v = 0; v < part.p.length; v += 3) {
      const r = Math.hypot(part.p[v + 1], part.p[v + 2]);
      low = Math.min(low, r);
      high = Math.max(high, r);
    }
    return [low, high];
  };
  const left = coupe.parts.filter((p) => p.path.includes('WheelRearL'));
  const side = all(left, (p) => p.material === 'Tireside');
  const tread = all(left, (p) => p.material === 'Tiretread');
  const tyre = bounds(append(append(empty(), side), tread));
  const c = tyre.centre;
  const radius = tyre.size[1] / 2;
  const half = tyre.size[0] / 2;
  const tire = { rubber_side: unitise(side, c, radius, half), rubber_tread: unitise(tread, c, radius, half) };
  const hole = inner(tire.rubber_side)[0];
  const rim = (parts, centre) => {
    const whole = Object.values(parts).reduce(append, empty());
    const b = bounds(whole);
    const middle = centre ?? b.centre;
    const flat = map(whole, (p) => p.map((v, k) => v - middle[k]));
    const reach = inner(flat)[1];
    const scale = (hole * 1.03) / reach;
    const face = b.hi[0] - middle[0];
    return Object.fromEntries(Object.entries(parts).map(([slot, part]) => [slot, map(part, ([x, y, z]) =>
      [0.93 - (face - (x - middle[0])) * scale * 1.9, (y - middle[1]) * scale, (z - middle[2]) * scale])]));
  };
  const front = (parts, material) => all(parts, (p) => p.material === material && bounds(p).lo[0] > 0.5 && bounds(p).lo[2] > 0.3);
  const brake = {
    disc: unitise(simplify(all(left, (p) => p.material === 'Disc'), 0.6), c, radius, half),
    caliper: unitise(simplify(all(left, (p) => p.material === 'Brake'), 0.16, 0.02), c, radius, half),
  };
  return {
    tire,
    brake,
    rims: {
      multi: rim({ rim: simplify(front(sedan.parts, 'Alloy_Wheel'), 0.85), rim_accent: sedan.parts.filter((p) => p.material === 'Chrome_Trim' && p.i.length === 240)[0] }),
      star: rim({ rim: simplify(all(left, (p) => p.material === 'Rim1'), 0.28, 0.01), rim_accent: simplify(all(left, (p) => p.material === 'Rim2'), 0.4, 0.01) }),
      aero: aero(),
    },
  };
})();

// ---------------- sedan ----------------

function buildSedan() {
  const car = new Car();
  const part = (name, test = () => true) => all(sedan.parts, (p) => p.material === name && test(bounds(p)));
  const FRONT = [-0.168, 0.815];
  const REAR = [-1.105, -0.168];
  const doorOf = ([x, , z]) => {
    const hand = x > 0 ? 'left' : 'right';
    if (z > FRONT[0] && z < FRONT[1]) return `door_front_${hand}`;
    if (z > REAR[0] && z < REAR[1]) return `door_rear_${hand}`;
    return 'body';
  };
  for (const [hand, sign] of [['left', 1], ['right', -1]]) {
    car.node(`door_front_${hand}`, [sign * 0.97, 0.5, FRONT[1]], { axis: [0, 1, 0], angle: -sign * 1.05 });
    car.node(`door_rear_${hand}`, [sign * 0.97, 0.5, REAR[1] + 0.09], { axis: [0, 1, 0], angle: -sign * 1.05 });
  }
  car.node('hood', [0, 0.95, 0.93], { axis: [1, 0, 0], angle: -0.95 });

  // Panels: smooth regions between the modelled gaps.
  const body = part('grey_car_paint');
  const region = regions(body, 25);
  const info = new Map();
  filter(body, (c, n, corners, t) => {
    const r = info.get(region[t]) ?? info.set(region[t], { lo: [9, 9, 9], hi: [-9, -9, -9], y: 0, count: 0 }).get(region[t]);
    for (const v of corners) for (let k = 0; k < 3; k++) { r.lo[k] = Math.min(r.lo[k], v[k]); r.hi[k] = Math.max(r.hi[k], v[k]); }
    r.y += n[1];
    r.count++;
    return false;
  });
  const panel = (r) => {
    const { lo, hi } = info.get(r);
    const within = (a, b) => lo[2] >= a - 0.012 && hi[2] <= b + 0.012;
    if (within(0.9, 2.215) && lo[1] > 0.69 && hi[1] < 0.97 && lo[0] > -0.89 && hi[0] < 0.89) return 'hood';
    const side = Math.sign(lo[0] + hi[0]);
    if (Math.min(Math.abs(lo[0]), Math.abs(hi[0])) > 0.84 && lo[1] > 0.2 && hi[1] < 1.06) {
      const hand = side > 0 ? 'left' : 'right';
      if (within(...FRONT)) return `door_front_${hand}`;
      // The gap between the doors leans: the rear skin reaches further forward.
      if (within(REAR[0], -0.06)) return `door_rear_${hand}`;
      // Mirrors stay with the front doors.
      if (hi[2] < 0.72 && lo[2] > 0.45 && lo[1] > 0.85) return `door_front_${hand}`;
    }
    return 'body';
  };
  const places = new Map([...info.keys()].map((r) => [r, panel(r)]));
  let t = 0;
  for (const [node, piece] of Object.entries(split(body, () => places.get(region[t++])))) {
    car.add(node, 'paint', piece);
    if (node.startsWith('door')) {
      // Inside of the door: trim, armrest and the thickness at its edges.
      const skin = filter(piece, (c, n) => Math.abs(n[0]) > 0.8 && c[1] < 0.92 && Math.abs(c[0]) < 1.06);
      car.add(node, 'interior', lining(skin, 0.07));
      if (!skin.i.length) throw new Error(`no skin for ${node}`);
      const b = bounds(skin);
      const x = Math.sign(b.centre[0]);
      car.add(node, 'seat', box([x * 0.925, 0.66, b.centre[2]], [0.05, 0.05, b.size[2] * 0.5], 0.02));
      car.add(node, 'dashboard', frameOf(b, x));
    }
  }
  // Roof lining and cabin sides, so paint is never seen from the seats.
  car.add('body', 'interior', lining(filter(body, (c, n) => n[1] > 0.7 && c[1] > 1.2), 0.03));

  const loose = (name, slot, test) => {
    for (const [node, piece] of Object.entries(split(part(name, test), (c) => {
      if (c[1] < 0.7 || Math.abs(c[0]) < 0.62) return 'body';
      return doorOf(c);
    }))) car.add(node, slot, piece);
  };
  const whole = (b) => b.size[2] > 1;
  loose('Chrome_Trim', 'chrome', whole);
  loose('Matte_plastic', 'black_trim');
  loose('Glass_Black_Edge', 'gloss_black');
  loose('Mirror_Material', 'mirror');
  const glass = split(part('Main_Glass'), (c) => {
    if (c[2] > 1.7) return 'body|lens';
    if (c[1] < 0.9 && c[2] < -2) return 'body|lens_red';
    return `${Math.abs(c[0]) > 0.7 ? doorOf(c) : 'body'}|glass`;
  });
  for (const [key, piece] of Object.entries(glass)) car.add(...key.split('|'), piece);
  car.add('body', 'lamp_red', part('Rear_light_casing'));
  const tail = split(part('Rear_light_led'), (c) => (Math.abs(c[0]) < 0.5 ? (c[0] > 0 ? 'turn_left' : 'turn_right') : 'taillight'));
  for (const [slot, piece] of Object.entries(tail)) car.add('body', slot, piece);
  car.add('body', 'lamp_housing', part('Light_Casing'));
  car.add('body', 'headlight', part('Headlight'));
  for (const [slot, piece] of Object.entries(split(part('Led_light'), (c) => (c[0] > 0 ? 'turn_left' : 'turn_right')))) car.add('body', slot, piece);
  car.add('body', 'gloss_black', part('FrontColor'));
  engineBay(car, { from: 1.02, to: 2.1, width: 1.45, low: 0.32, high: 0.74 });
  cabin(car, { scale: [1.16, 0.93, 1.04], shift: [0, 0.06, -0.17], roof: (z) => (z > 0.1 ? 1.22 : z > -1.2 ? 1.2 : 1.2 + (z + 1.2) * 0.35) });
  floor(car, { width: 1.72, from: -2.15, to: 2.2, y: 0.17 });
  car.wheels(1.445, -1.435, 0.885, 0.355, 0.3, kit, 'multi');
  car.anchors({
    eye: [0.42, 1.11, -0.44],
    engine: [0, 1.0, 1.6], cooling: [0, 0.5, 2.46], battery: [0.5, 0.99, 1.15],
    brakes: [1.1, 0.36, 1.445], transmission: [1.08, 0.18, 0.4],
    fuel: [-1.08, 0.8, -1.6], exhaust: [-0.72, 0.24, -2.45],
  });
  return car;
}

// ---------------- small built parts ----------------

/** A box with bevelled edges. */
function box([x, y, z], [w, h, d], r = 0.02) {
  const out = empty();
  for (let axis = 0; axis < 3; axis++) {
    for (const sign of [1, -1]) {
      const size = [w, h, d].map((v) => v / 2);
      const u = (axis + 1) % 3;
      const v = (axis + 2) % 3;
      const base = out.p.length / 3;
      for (const a of [-1, 1]) {
        for (const b of [-1, 1]) {
          const p = [0, 0, 0];
          p[axis] = sign * size[axis];
          p[u] = a * (size[u] - r);
          p[v] = b * (size[v] - r);
          const n = [0, 0, 0];
          n[axis] = sign;
          out.p.push(x + p[0], y + p[1], z + p[2]);
          out.n.push(...n);
          out.uv.push(0, 0);
          out.uv1.push(0, 0);
        }
      }
      out.i.push(...(sign > 0 ? [0, 2, 1, 1, 2, 3] : [0, 1, 2, 1, 3, 2]).map((k) => base + k));
    }
  }
  return out;
}

/** The thickness of a door, seen when it is open. */
function frameOf({ lo, hi }, side) {
  const out = empty();
  const x = side * 0.965;
  const w = 0.07;
  const edges = [
    [[x, (lo[1] + 0.9) / 2, lo[2] + 0.006], [w, 0.9 - lo[1], 0.012]],
    [[x, (lo[1] + 0.9) / 2, hi[2] - 0.006], [w, 0.9 - lo[1], 0.012]],
    [[x, lo[1] + 0.006, (lo[2] + hi[2]) / 2], [w, 0.012, hi[2] - lo[2]]],
  ];
  for (const [at, size] of edges) append(out, box(at, size, 0.001));
  return out;
}

function floor(car, { width, from, to, y }) {
  car.add('body', 'underbody', box([0, y, (from + to) / 2], [width, 0.02, to - from], 0.005));
}

function engineBay(car, { from, to, width, low, high }) {
  const z = (from + to) / 2;
  const h = high - low;
  car.node('engine');
  car.add('engine', 'underbody', box([0, low, z], [width, 0.02, to - from], 0.002));
  for (const s of [1, -1]) car.add('engine', 'black_trim', box([s * width / 2, low + h * 0.45, z], [0.03, h * 0.9, to - from], 0.002));
  car.add('engine', 'black_trim', box([0, low + h * 0.5, from], [width, h, 0.03], 0.002));
  car.add('engine', 'black_trim', box([0, low + h * 0.42, to - 0.05], [width, h * 0.84, 0.05], 0.01));
  car.add('engine', 'lamp_housing', box([0, low + h * 0.42, z], [width * 0.46, h * 0.7, (to - from) * 0.5], 0.05));
  car.add('engine', 'gloss_black', box([0, low + h * 0.83, z], [width * 0.42, 0.06, (to - from) * 0.44], 0.02));
  for (let i = -2; i <= 2; i++) {
    car.add('engine', 'chrome', box([i * width * 0.075, low + h * 0.83 + 0.034, z], [0.012, 0.008, (to - from) * 0.36], 0.002));
  }
  car.add('engine', 'black_trim', box([width * 0.36, low + h * 0.6, from + 0.2], [0.18, 0.2, 0.26], 0.015));
  car.add('engine', 'taillight', box([width * 0.40, low + h * 0.6 + 0.108, from + 0.11], [0.025, 0.016, 0.03], 0.002));
  car.add('engine', 'lamp_housing', box([width * 0.32, low + h * 0.6 + 0.108, from + 0.11], [0.025, 0.016, 0.03], 0.002));
  car.add('engine', 'headlight', box([-width * 0.37, low + h * 0.6, from + 0.2], [0.14, 0.15, 0.16], 0.03));
}

/** The hatchback's real cabin, fitted to a car that came without one. */
function cabin(car, { scale = [1, 1, 1], shift = [0, 0, 0], roof = null }) {
  const fit = (p) => p.map((v, k) => v * scale[k] + shift[k]);
  const take = (name) => map(hatch.parts.find((p) => p.path.includes(name)), fit);
  car.node('interior');
  car.add('interior', 'seat', take('Yukon_Seats_11'));
  // A lower roofline: that car has its own roof lining.
  car.add('interior', 'interior', filter(take('Yukon_Interior_12'), (c, n, corners) =>
    !roof || corners.every((v) => v[1] < roof(v[2]))));
  const wheel = take('Yukon_Steer_10');
  steering(car, wheel);
}

/** Splits the steering wheel from its column and gives it its own axis. */
function steering(car, part) {
  const b = bounds(part);
  const centre = [b.centre[0], (b.lo[1] + b.hi[1]) / 2, b.lo[2] + b.size[2] * 0.35];
  const tilt = 0.42;
  car.node('steering_wheel', centre, { extras: { axis: [0, Math.sin(tilt), -Math.cos(tilt)] } });
  car.add('steering_wheel', 'dashboard', part);
}

// ---------------- coupe ----------------

function buildCoupe({ open = false } = {}) {
  const car = new Car();
  const slotOf = (p) => {
    if (p.name === 'License Plate') return 'plate';
    return {
      Mechanical: 'underbody', Glass: 'glass', '': 'black_shaded', 'Interior 1': 'interior_shaded',
      Floormat: 'black_shaded', Hardware: 'chrome', 'Interior 3 Carmine': 'seat_shaded',
      'Interior 2': 'seat_shaded', Dashboard: 'display', 'Panel Sides': 'interior_shaded',
      'Paint 1 Carmine': 'paint_shaded', 'Paint 2 Carmine': 'trim_paint', Brakelight: 'taillight',
      Headlight: 'headlight', Mirror: 'mirror',
    }[p.material];
  };
  for (const [hand, sign] of [['left', 1], ['right', -1]]) {
    car.node(`door_front_${hand}`, [sign * 1.06, 0.5, 0.93], { axis: [0, 1, 0], angle: -sign * 1.0 });
  }
  // This hood carries the nose and tilts forwards, as on many sports cars.
  car.node('hood', [0, 0.2, 2.34], { axis: [1, 0, 0], angle: 0.6 });
  car.node('trunk', [0, 0.98, -0.45], { axis: [1, 0, 0], angle: 0.42 });
  car.node('interior');
  car.node('engine');
  const heavy = { BodyWindshieldWipers: 0.06, InteriorSeatsFrame1: 0.35, InteriorSeatsFrame2: 0.4, BodyHoodInterior01: 0.4, InteriorPillar: 0.6 };
  for (const p of coupe.parts) {
    if (p.path.some((n) => n.startsWith('Wheel')) || p.name === 'InteriorSteeringEmblem') continue;
    if (p.path.includes('InteriorSteeringCylinder')) continue;
    if (open && ['BodyRoofPanel', 'BodyRearwindow', 'InteriorRearHatch', 'BodyWindowsRearSides'].includes(p.name)) continue;
    const node = p.path.includes('BodyDoorLColor1') ? 'door_front_left'
      : p.path.includes('BodyDoorRColor1') ? 'door_front_right'
        : p.path.includes('BodyHood') ? 'hood'
          : p.path.includes('BodyRearPanelsColor1') ? 'trunk'
            : p.name === 'Engine' ? 'engine'
              : p.name.startsWith('Interior') ? 'interior' : 'body';
    const dense = /Paint/.test(p.material) ? 0.5 : p.material === 'Glass' ? 0.25 : 1;
    const ratio = heavy[p.name] ?? dense;
    const part = ratio < 1 && p.i.length > 900 ? simplify(p, ratio, 0.004, true) : p;
    if (p.material === 'Signallight') {
      for (const [slot, piece] of Object.entries(split(part, (c) => (c[0] > 0 ? 'turn_left' : 'turn_right')))) car.add(node, slot, piece);
    } else car.add(node, slotOf(p), part);
  }
  const hub = all(coupe.parts, (p) => p.path.includes('InteriorSteeringCylinder') && p.name !== 'InteriorSteeringEmblem');
  const tilt = 0.38;
  car.node('steering_wheel', [0, 0.645, 0.95], { extras: { axis: [0, Math.sin(tilt), -Math.cos(tilt)] } });
  car.add('steering_wheel', 'interior_shaded', hub);
  engineBay(car, { from: 1.5, to: 2.15, width: 1.1, low: 0.3, high: 0.62 });
  car.wheels(1.49, -1.315, 0.975, 0.385, 0.28, kit, 'star');
  car.anchors({
    // The source car seats its driver in the middle.
    eye: [0, 0.98, 0.35],
    engine: [0, 0.86, 1.8], cooling: [0, 0.45, 2.5], battery: [0.45, 0.86, 1.5],
    brakes: [1.16, 0.39, 1.49], transmission: [1.14, 0.2, 0.2],
    fuel: [-1.14, 0.8, -1.0], exhaust: [-0.5, 0.25, -1.98],
  });
  return car;
}

// ---------------- hatchback ----------------

function buildHatch() {
  const car = new Car();
  const part = (name) => all(hatch.parts, (p) => p.path.includes(name));
  // Fog lamps are separate shells: they blink as indicators.
  const body = split(part('Yukon_Body_5'), (c) => {
    if (Math.hypot(Math.abs(c[0]) - 0.545, c[1] - 0.41) < 0.045 && c[2] > 1.8) return c[0] > 0 ? 'turn_left' : 'turn_right';
    return 'paint_hatch';
  });
  for (const [slot, piece] of Object.entries(body)) car.add('body', slot, piece);
  const details = hatch.parts.filter((p) => p.path.includes('Yukon_Body_Details_6'));
  for (const p of details) car.add('body', p.material === 'Mirror' ? 'mirror' : 'paint_hatch', p);
  car.add('body', 'glass', part('Yukon_Windows_7'));
  for (const [slot, piece] of Object.entries(split(part('Yukon_LCover_8'), (c) => (c[2] > 0 ? 'headlight_lens' : 'taillight_lens')))) car.add('body', slot, piece);
  car.add('body', 'atlas', simplify(part('Yukon_Lights_9'), 0.7, 0.01));
  car.add('body', 'underbody', part('Yukon_Chassis_14'));
  car.add('body', 'underbody', simplify(part('Yukon_Susp_13'), 0.5, 0.02));
  cabin(car, {});
  car.wheels(1.165, -1.365, 0.735, 0.318, 0.23, kit, 'multi');
  car.anchors({
    eye: [0.385, 1.13, -0.22],
    engine: [0, 0.98, 1.35], cooling: [0, 0.5, 2.08], battery: [0.45, 0.98, 0.95],
    brakes: [0.94, 0.32, 1.165], transmission: [0.92, 0.22, 0.35],
    fuel: [-0.92, 0.78, -1.45], exhaust: [-0.45, 0.27, -2.14],
  });
  return car;
}

// ---------------- SUV ----------------

function buildSuv() {
  const car = new Car();
  const take = (name) => all(suv.parts, (p) => p.name === name);
  car.add('body', 'paint_suv', take('Body_Body_0'));
  car.add('body', 'atlas_suv', take('Body_Texture_0'));
  // One plain dark grille, so the front is nobody's trademark.
  for (const [slot, piece] of Object.entries(split(take('Details_Texture_0'), ([x, y, z]) =>
    (Math.abs(x) < 0.42 && y > 0.66 && y < 1.02 && z > 2.05 ? 'gloss_black' : 'atlas_suv')))) car.add('body', slot, piece);
  car.add('body', 'gloss_black', box([0, 0.845, 2.315], [0.62, 0.16, 0.05], 0.015));
  for (const y of [0.8, 0.845, 0.89]) car.add('body', 'chrome', box([0, y, 2.342], [0.56, 0.006, 0.006], 0.001));
  for (const [slot, piece] of Object.entries(split(take('Glass_Glass_0'), ([x, y, z]) => {
    const hand = x > 0 ? 'turn_left' : 'turn_right';
    if (z > 1.8) return y > 0.72 ? 'headlight_lens' : hand;
    if (z < -1.75 && y < 1.16 && Math.abs(x) > 0.4) return y > 0.85 ? 'taillight_lens' : hand;
    return 'glass';
  }))) car.add('body', slot, piece);
  const inside = take('Interior_Interior_0');
  car.node('interior');
  car.add('interior', 'interior', inside);
  seats(car, { rows: [[-0.2, 0.43], [-1.02, 0.43]], floor: 0.5, width: 0.54 });
  const ring = map(hatch.parts.find((p) => p.path.includes('Yukon_Steer_10')), ([x, y, z]) => [x, y + 0.14, z + 0.04]);
  steering(car, ring);
  car.wheels(1.47, -1.39, 0.8, 0.38, 0.28, kit, 'star');
  car.anchors({
    eye: [0.39, 1.36, -0.12],
    engine: [0, 1.16, 1.55], cooling: [0, 0.7, 2.46], battery: [0.5, 1.15, 1.1],
    brakes: [1.02, 0.38, 1.47], transmission: [1.0, 0.28, 0.35],
    fuel: [-1.0, 0.95, -1.65], exhaust: [-0.6, 0.36, -2.46],
  });
  return car;
}

/** Plain seats for a car whose own cabin has none. */
function seats(car, { rows, floor: low, width }) {
  const source = map(hatch.parts.find((p) => p.path.includes('Yukon_Seats_11')), (p) => p);
  const b = bounds(source);
  const grow = [1.14, 1.05, 1.1];
  car.add('interior', 'seat', map(source, ([x, y, z]) =>
    [x * grow[0], (y - b.lo[1]) * grow[1] + low - 0.08, z * grow[2] + 0.1]));
}

const CREDIT = {
  sedan: 'SHC MC Free Promotion Car by denniswoo1993, CC BY 4.0 (modified). Cabin: Yukon Compact T2 by oakar258, CC BY 4.0 (modified). Wheels include parts of Car Concept, CC BY 4.0 (modified).',
  coupe: 'Car Concept by Eric Chadwick / Darmstadt Graphics Group, CC BY 4.0 (modified, logos removed). Wheels include parts of SHC MC Free Promotion Car and Yukon Compact T2, CC BY 4.0.',
  hatch: 'Yukon Compact T2 by oakar258, CC BY 4.0 (modified). Wheels include parts of Car Concept and SHC MC Free Promotion Car, CC BY 4.0.',
  suv: 'Lowpoly Generic SUV by mk2design, CC BY 4.0 (modified). Seats: Yukon Compact T2 by oakar258, CC BY 4.0. Wheels include parts of Car Concept, CC BY 4.0.',
};

/** A generic body made by build_models.dart, on the same modern wheels. */
async function dress(type, design) {
  const file = join(output, `${type}.glb`);
  const document = await io.read(file);
  const root = document.getRoot().listNodes().find((node) => node.getName() === 'vehicle');
  const car = new Car();
  car.nodes = {};
  for (const hub of root.listChildren().filter((node) => node.getName().startsWith('wheel_'))) {
    const corner = hub.getName().slice('wheel_'.length);
    car.wheel(corner, hub.getTranslation(), hub.getExtras().radius, 0.25, kit, design);
    const drop = (node) => { node.listChildren().forEach(drop); node.dispose(); };
    drop(hub);
  }
  return emit(document, root, car, type);
}

// ---------------- library ----------------

const index = new URL('../../../assets/virtual_garage/library.json', import.meta.url).pathname;
const library = JSON.parse(readFileSync(index, 'utf8'));
const generic = new Map(library.models.filter((m) => m.source === 'DriveScope').map((m) => [m.coverage.bodyType, m]));
const entries = [];
const modern = (id, types, file, credit, source) => {
  for (const type of types) {
    entries.push({
      id: types.length > 1 && type !== types[0] ? `${id}-${type}` : id,
      version: '2.0.0',
      format: 'glb',
      ...file,
      coverage: { kind: 'bodyType', bodyType: type },
      source,
      license: { name: 'CC BY 4.0', attribution: credit, redistributable: true },
      verification: 'approved',
      publication: 'published',
    });
  }
};
modern('modern-sedan', ['sedan', 'wagon', 'liftback'], await buildSedan().write('modern_sedan', CREDIT.sedan), CREDIT.sedan, 'denniswoo1993 (Sketchfab)');
modern('modern-coupe', ['coupe'], await buildCoupe().write('modern_coupe', CREDIT.coupe), CREDIT.coupe, 'Khronos glTF Sample Assets');
modern('modern-convertible', ['convertible', 'roadster'], await buildCoupe({ open: true }).write('modern_convertible', CREDIT.coupe), CREDIT.coupe, 'Khronos glTF Sample Assets');
modern('modern-hatchback', ['hatchback'], await buildHatch().write('modern_hatchback', CREDIT.hatch), CREDIT.hatch, 'oakar258 (Sketchfab)');
modern('modern-suv', ['suv', 'crossover'], await buildSuv().write('modern_suv', CREDIT.suv), CREDIT.suv, 'mk2design (Sketchfab)');
for (const type of ['pickup', 'minivan', 'van', 'bus', 'truck']) {
  const { dimensions, ...file } = await dress(type, type === 'pickup' ? 'star' : 'multi');
  const entry = generic.get(type);
  entries.push({ ...entry, ...file, license: { ...entry.license, name: 'DriveScope original work; wheels CC BY 4.0', attribution: 'Wheels include parts of Car Concept, SHC MC Free Promotion Car and Yukon Compact T2, CC BY 4.0.' } });
}
writeFileSync(index, `${JSON.stringify({ ...library, version: '2.0.0', models: entries }, null, 2)}\n`);
