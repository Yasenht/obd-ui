import {open,glb} from './lib.mjs';import fs from 'node:fs';
const W=1248,H=2704,N=108; fs.mkdirSync('fa',{recursive:true});
const only=+process.argv[2];
const {b,p}=await open(W,H);await p.addScriptTag({path:'scene.bundle.js'});
await p.evaluate(([w,h,g])=>boot(w,h,g),[W,H,glb('modern_sedan')]);await p.evaluate(()=>{setupA();
 // both passes in one half-size sheet: left = lamps off, right = lamps on
 const c=document.createElement('canvas');c.width=1248;c.height=1352;const x=c.getContext('2d');x.imageSmoothingQuality='high';
 window.pair=(i,t)=>{const k=Math.min(1,t/.11,(1-t)/.11);const a=Math.max(0,k);for(const on of [0,1]){at(i,t,on);x.globalAlpha=1;x.fillStyle='#000';x.fillRect(on*624,0,624,1352);x.globalAlpha=a*a*(3-2*a);x.drawImage(R.domElement,on*624,0,624,1352)}return c.toDataURL('image/jpeg',.97)}});
for(let f=0;f<N;f++){const d=await p.evaluate(([i,t])=>pair(i,t),[only,f/(N-1)]);fs.writeFileSync(`fa/f_${String(only*N+f).padStart(4,'0')}.jpg`,Buffer.from(d.split(',')[1],'base64'))}
await b.close();
