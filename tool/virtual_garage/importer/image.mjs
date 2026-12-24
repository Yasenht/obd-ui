// Texture work through ffmpeg and cwebp: no image library needed.
import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const dir = mkdtempSync(join(tmpdir(), 'garage-'));
let serial = 0;
const temp = (extension) => join(dir, `${serial++}.${extension}`);

/** Decodes to RGBA, scaled to width x height. */
export function decode(bytes, width, height) {
  const source = temp('img');
  const raw = temp('raw');
  writeFileSync(source, bytes);
  execFileSync('ffmpeg', ['-v', 'error', '-y', '-i', source, '-vf',
    `scale=${width}:${height}:flags=lanczos`, '-frames:v', '1', '-f', 'rawvideo', '-pix_fmt', 'rgba', raw]);
  return { width, height, data: readFileSync(raw) };
}

export function encode({ width, height, data }, quality = 80, lossless = false) {
  const raw = temp('raw');
  const png = temp('png');
  const webp = temp('webp');
  writeFileSync(raw, data);
  execFileSync('ffmpeg', ['-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgba',
    '-s', `${width}x${height}`, '-i', raw, png]);
  execFileSync('cwebp', ['-quiet', '-m', '6', ...(lossless ? ['-lossless'] : ['-q', `${quality}`]), png, '-o', webp]);
  return readFileSync(webp);
}

/** [change] gets (r, g, b, x, y) in 0..1 and returns the new colour. */
export function paint(image, change) {
  const { width, height, data } = image;
  for (let i = 0; i < width * height; i++) {
    const rgb = change(data[i * 4] / 255, data[i * 4 + 1] / 255, data[i * 4 + 2] / 255,
      (i % width) / width, Math.floor(i / width) / height);
    for (let k = 0; k < 3; k++) data[i * 4 + k] = Math.round(Math.min(1, Math.max(0, rgb[k])) * 255);
  }
  return image;
}
