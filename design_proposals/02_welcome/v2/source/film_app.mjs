// one frame = four 540x1170 panels: lamps off | lamps on / body lines | mechanical parts. Shots dissolve into each other.
import {open,glb} from './lib.mjs';import fs from 'node:fs';
const W=1080,H=2340,N=165,X=28,i=+process.argv[2];fs.mkdirSync('slow',{recursive:true});
const {b,p}=await open(W,H);await p.addScriptTag({path:'scene.bundle.js'});
await p.evaluate(([w,h,g])=>boot(w,h,g),[W,H,glb('modern_sedan')]);
await p.evaluate(([N,X])=>{setupMix();const c=document.createElement('canvas');c.width=1080;c.height=2340;const x=c.getContext('2d');x.imageSmoothingQuality='high';
 const put=a=>k=>{x.globalAlpha=a;x.drawImage(R.domElement,(k%2)*540,(k>>1)*1170,540,1170)};
 window.out=(i,k)=>{if(k<X)passes((i+3)%4,(N+k)/(N+X-1),put(1));const a=k<X?(k+1)/(X+1):1;const o=passes(i,k/(N+X-1),put(a*a*(3-2*a)));return [c.toDataURL('image/jpeg',.96),o]}},[N,X]);
const pos=[];for(let k=0;k<N;k++){const [d,o]=await p.evaluate(([i,k])=>out(i,k),[i,k]);fs.writeFileSync(`slow/${String(i*N+k).padStart(4,'0')}.jpg`,Buffer.from(d.split(',')[1],'base64'));if(k%4===0||k===N-1)pos.push(o)}
fs.writeFileSync(`slowpos${i}.json`,JSON.stringify(pos));await b.close();
