import {open,glb,grab} from './lib.mjs';
const {b,p}=await open(720,346);await p.addScriptTag({path:'scene.bundle.js'});
await p.evaluate(g=>boot(720,346,g,{alpha:true}),glb('modern_sedan'));await p.evaluate(()=>setupA());
for(const [n,c] of [['black','#000000'],['white','#ffffff']]){await p.evaluate(c=>sprite(c),c);await grab(p,`car_${n}.png`)}
await b.close();
