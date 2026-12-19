// Bundles the engine into one self-contained page: the app loads it from its
// own assets and the page itself may not open any network connection.
import { createHash } from 'node:crypto';
import { readFile, writeFile } from 'node:fs/promises';
import { build } from 'esbuild';

const output = new URL('../../../assets/virtual_garage/engine.html', import.meta.url);
const result = await build({
  entryPoints: [new URL('src/main.js', import.meta.url).pathname],
  bundle: true,
  minify: true,
  format: 'iife',
  target: ['safari15', 'chrome87'],
  legalComments: 'none',
  write: false,
});
const script = result.outputFiles[0].text.trim().replaceAll('</script', '<\\/script');
const hash = createHash('sha256').update(script).digest('base64');
const page = await readFile(new URL('src/index.html', import.meta.url), 'utf8');
await writeFile(output, page.replace('__HASH__', () => hash).replace('__SCRIPT__', () => script));
const license = await readFile(new URL('node_modules/three/LICENSE', import.meta.url), 'utf8');
await writeFile(new URL('../../../assets/virtual_garage/THREE_LICENSE.txt', import.meta.url), license);
console.log(`engine.html ${(script.length / 1024).toFixed(0)} KB`);
