import { createRequire } from 'node:module';import fs from 'node:fs';
const req=createRequire(process.env.HOME+'/.npm/_npx/9833c18b2d85bc59/node_modules/');
const {chromium}=req('playwright-core');
export const A='/Users/yasentalloua/Documents/obd-ui/assets/virtual_garage/models/';
export async function open(w,h){const b=await chromium.launch({channel:'chrome',headless:true,args:['--use-angle=metal','--enable-gpu','--ignore-gpu-blocklist']});
 const p=await b.newPage({viewport:{width:w,height:h},deviceScaleFactor:1});p.on('console',m=>console.log('>',m.text()));p.on('pageerror',e=>console.log('ERR',e.message));
 await p.setContent('<body style="margin:0;background:#000"></body>');return {b,p}}
export const glb=n=>fs.readFileSync(A+n+'.glb').toString('base64');
export async function grab(p,file,type='image/png',q){const d=await p.evaluate(([t,q])=>R.domElement.toDataURL(t,q),[type,q]);fs.writeFileSync(file,Buffer.from(d.split(',')[1],'base64'))}
