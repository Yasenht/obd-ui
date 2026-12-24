// Turns CC0 panoramas and ground photos into the garage's places:
//
//     node places.mjs <folder with hdri/ and tex/>
//
// For every place: a picture of the surroundings, and a small high-range copy
// of the same place that lights the car and shows in its paint. Sources:
// ATTRIBUTION.md.
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { HDRLoader } from 'three/examples/jsm/loaders/HDRLoader.js';
import { FloatType } from 'three';
import { decode, encode } from './image.mjs';

const source = process.argv[2];
const output = new URL('../../../assets/virtual_garage/places/', import.meta.url).pathname;
mkdirSync(output, { recursive: true });

// turn: part of a full circle the place is rotated by, so its best side is
// behind the car (garage) or ahead of it (road).
const PLACES = {
  showroom: { from: 'autoshop_01', turn: -0.53 },
  industrial: { from: 'parking_garage', turn: 0 },
  home_garage: { from: 'hangar_interior', turn: -0.42 },
  coast_sunset: { from: 'umhlanga_sunrise', turn: -0.34 },
  night_city: { from: 'rathaus', turn: -0.38 },
  desert: { from: 'goegap', turn: -0.22 },
  drive_coast: { from: 'spiaggia_di_mondello', turn: -0.13, road: true },
  drive_highway: { from: 'rural_asphalt_road', turn: 0.24, road: true },
  drive_night_city: { from: 'shanghai_bund', turn: 0.2, road: true },
  drive_desert: { from: 'goegap', turn: 0.38, road: true },
  drive_mountain: { from: 'alps_field', turn: 0.2, road: true },
};
// A road shows only the sky and the horizon; the ground there is real 3D.
const LOW = -12;
const HIGH = 62;

const hdr = (file) => {
  const bytes = readFileSync(file);
  const image = new HDRLoader().setDataType(FloatType).parse(
    bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength));
  return image;
};

/** Moves the columns of an image round the circle. */
function roll({ width, height, data }, turn, stride = 4) {
  const shift = ((Math.round(turn * width) % width) + width) % width;
  if (!shift) return { width, height, data };
  const out = new data.constructor(data.length);
  for (let y = 0; y < height; y++) {
    const row = y * width * stride;
    out.set(data.subarray(row, row + (width - shift) * stride), row + shift * stride);
    out.set(data.subarray(row + (width - shift) * stride, row + width * stride), row);
  }
  return { width, height, data: out };
}

function developed(file, width, exposure) {
  // Photographic print of a high-range picture: soft shoulder, sRGB.
  const image = hdr(file);
  const height = width / 2;
  const out = Buffer.alloc(width * height * 4, 255);
  const step = image.width / width;
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const at = (Math.min(image.height - 1, Math.floor(y * step)) * image.width + Math.floor(x * step)) * 4;
      for (let k = 0; k < 3; k++) {
        const v = image.data[at + k] * exposure;
        const c = (v * (2.51 * v + 0.03)) / (v * (2.43 * v + 0.59) + 0.14);
        const s = Math.min(1, Math.max(0, c));
        out[(y * width + x) * 4 + k] = Math.round((s <= 0.0031308 ? s * 12.92 : 1.055 * s ** (1 / 2.4) - 0.055) * 255);
      }
    }
  }
  return { width, height, data: out };
}

/** 256 x 128 average of the place, with the sun itself taken out: the sun is
 * a light of its own, with a sharp shadow. */
function light(name, turn) {
  const image = hdr(join(source, 'hdri', `${name}_1k.hdr`));
  const width = 256;
  const height = 128;
  const step = image.width / width;
  const small = new Float32Array(width * height * 4);
  let sun = { value: 0, x: 0, y: 0 };
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const sum = [0, 0, 0];
      let peak = 0;
      for (let j = 0; j < step; j++) {
        for (let i = 0; i < step; i++) {
          const at = ((y * step + j) * image.width + x * step + i) * 4;
          for (let k = 0; k < 3; k++) sum[k] += image.data[at + k];
          peak = Math.max(peak, image.data[at] + image.data[at + 1] + image.data[at + 2]);
        }
      }
      if (peak > sun.value && y < height * 0.52) sun = { value: peak, x: x + 0.5, y: y + 0.5 };
      for (let k = 0; k < 3; k++) small[(y * width + x) * 4 + k] = sum[k] / (step * step);
    }
  }
  let mean = 0;
  for (let i = 0; i < small.length; i += 4) mean += (small[i] + small[i + 1] + small[i + 2]) / 3;
  mean /= width * height;
  for (let i = 0; i < small.length; i += 4) {
    const top = Math.max(small[i], small[i + 1], small[i + 2]);
    const limit = mean * 28;
    if (top > limit) for (let k = 0; k < 3; k++) small[i + k] *= limit / top;
  }
  const turned = roll({ width, height, data: small }, turn);
  // Radiance file, one plain RGBE pixel after another.
  const pixels = Buffer.alloc(width * height * 4);
  for (let i = 0; i < width * height; i++) {
    const rgb = [0, 1, 2].map((k) => turned.data[i * 4 + k]);
    const top = Math.max(...rgb);
    if (top < 1e-9) continue;
    const exponent = Math.ceil(Math.log2(top) + 1e-9);
    const scale = 256 / 2 ** exponent;
    for (let k = 0; k < 3; k++) pixels[i * 4 + k] = Math.min(255, Math.floor(rgb[k] * scale));
    pixels[i * 4 + 3] = exponent + 128;
  }
  const header = Buffer.from(`#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y ${height} +X ${width}\n`);
  const u = ((sun.x / width + turn) % 1 + 1) % 1;
  const azimuth = (u - 0.5) * 2 * Math.PI;
  const elevation = (0.5 - sun.y / height) * Math.PI;
  return {
    bytes: Buffer.concat([header, pixels]),
    mean,
    sun: [Math.cos(azimuth) * Math.cos(elevation), Math.sin(elevation), Math.sin(azimuth) * Math.cos(elevation)]
      .map((v) => Math.round(v * 100) / 100),
  };
}

const file = new URL('../../../assets/virtual_garage/environments.json', import.meta.url).pathname;
const environments = JSON.parse(readFileSync(file, 'utf8'));
const byId = Object.fromEntries([...environments.environments, ...environments.driving].map((e) => [e.id, e]));
let total = 0;
const save = (name, bytes) => { writeFileSync(join(output, name), bytes); total += bytes.length; return bytes.length; };

for (const [id, { from, turn, road }] of Object.entries(PLACES)) {
  const width = road ? 6144 : 4096;
  const big = join(source, 'hdri', `${from}_4k.hdr`);
  const wide = from === 'rural_asphalt_road' || from === 'alps_field'
    ? (() => {
      const print = developed(big, 4096, from === 'alps_field' ? 0.62 : 0.6);
      return roll(print, turn);
    })()
    : roll(decode(readFileSync(join(source, 'hdri', `${from}.jpg`)), width, width / 2), turn);
  let picture = wide;
  if (road) {
    const top = Math.round(((90 - HIGH) / 180) * wide.height);
    const bottom = Math.round(((90 - LOW) / 180) * wide.height);
    picture = { width: wide.width, height: bottom - top, data: wide.data.subarray(top * wide.width * 4, bottom * wide.width * 4) };
  }
  const size = save(`${id}.webp`, encode(picture, road ? 74 : 78));
  // A small picture of it for the list of places.
  const w = Math.round(wide.width * 0.15);
  const h = Math.round(w * 0.56);
  const left = Math.round(wide.width * (road ? 0.75 : 0.17) - w / 2);
  const up = Math.round(wide.height * 0.5 - h * 0.66);
  const crop = Buffer.alloc(w * h * 4);
  for (let y = 0; y < h; y++) {
    const at = ((up + y) * wide.width + left) * 4;
    crop.set(wide.data.subarray(at, at + w * 4), y * w * 4);
  }
  save(`${id}_thumb.webp`, encode(decode(encode({ width: w, height: h, data: crop }, 95), 288, 162), 76));
  const { bytes, sun, mean } = light(from, turn);
  save(`${id}.hdr`, bytes);
  const entry = byId[id];
  entry.place = {
    ...entry.place,
    picture: `places/${id}.webp`, light: `places/${id}.hdr`,
    ...(road ? { low: LOW, high: HIGH } : { low: -90, high: 90 }),
    brightness: Math.round((0.5 / mean) * 1000) / 1000,
  };
  // A sun at the horizon, or a street lamp, is set by hand in the file.
  if (!entry.sun.fixed) entry.sun.direction = sun;
  console.log(id.padEnd(18), `${(size / 1024).toFixed(0)} KB`, 'sun', sun.join(' '), 'mean', mean.toFixed(3));
}
const studio = light('studio_small_09', 0.1);
save('studio.hdr', studio.bytes);
for (const id of ['black_studio', 'white_studio', 'minimal']) {
  byId[id].place = { light: 'places/studio.hdr', brightness: Math.round((0.5 / studio.mean) * 1000) / 1000 };
}
for (const [name, from] of Object.entries({ asphalt: 'asphalt_02', sand: 'coast_sand_01', gravel: 'sandy_gravel_02', grass: 'leafy_grass' })) {
  for (const kind of ['diff', 'nor']) {
    save(`${name}_${kind}.webp`, encode(decode(readFileSync(join(source, 'tex', `${from}_${kind}.jpg`)), 1024, 1024), kind === 'nor' ? 70 : 76));
  }
}
writeFileSync(file, `${JSON.stringify(environments, null, 2)}\n`);
console.log('total', (total / 1024 / 1024).toFixed(1), 'MB');
