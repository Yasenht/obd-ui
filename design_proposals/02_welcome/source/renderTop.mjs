import {open,glb,grab} from './lib.mjs';
const {b,p}=await open(1170,2532);await p.addScriptTag({path:'scene.bundle.js'});
await p.evaluate(g=>boot(1170,2532,g),glb('modern_sedan'));await p.evaluate(()=>setupC());
for(const m of ['paint','xray']){await p.evaluate(m=>topView(m),m);await grab(p,`top_${m}.png`)}
await b.close();
