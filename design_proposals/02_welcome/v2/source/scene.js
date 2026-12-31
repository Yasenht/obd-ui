import * as T from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { MeshoptDecoder } from 'three/addons/libs/meshopt_decoder.module.js';
import { RectAreaLightUniformsLib } from 'three/addons/lights/RectAreaLightUniformsLib.js';
RectAreaLightUniformsLib.init();
window.T=T;
let R,car,slots={},root;
window.boot=async(w,h,glb,opts={})=>{
  R=new T.WebGLRenderer({antialias:true,alpha:!!opts.alpha,preserveDrawingBuffer:true});
  R.setPixelRatio(1);R.setSize(w,h);R.toneMapping=T.ACESFilmicToneMapping;R.toneMappingExposure=1.55;
  document.body.appendChild(R.domElement);window.R=R;
  const l=new GLTFLoader();l.setMeshoptDecoder(MeshoptDecoder);
  const bin=Uint8Array.from(atob(glb),c=>c.charCodeAt(0));
  const g=await l.parseAsync(bin.buffer,'');
  car=root=g.scene;window.car=car;
  car.traverse(o=>{const m=/^rim_design_(\d)/.exec(o.name);if(m)o.visible=+m[1]===(opts.rim||3);
    if(o.isMesh){for(const x of [o.material].flat()){(slots[x.name]??=new Set()).add(x)}}});
  window.slots=slots;return Object.keys(slots);
};
// lighting environment built from soft boxes; moves with the sweep
const envScene=new T.Scene();const boxes=[];
window.setEnv=(list,amb=0.002)=>{
  envScene.clear();envScene.background=new T.Color(amb,amb*1.05,amb*1.2);
  for(const b of list){const m=new T.Mesh(new T.PlaneGeometry(b.w,b.h),new T.MeshBasicMaterial({color:new T.Color(b.c||'#ffffff').multiplyScalar(b.i),side:T.DoubleSide}));
    m.position.set(...b.p);m.lookAt(...(b.t||[0,0.6,0]));if(b.r)m.rotateZ(b.r);envScene.add(m);}
  window.pm??=new T.PMREMGenerator(R);
  window.rt?.dispose();window.rt=pm.fromScene(envScene,b_blur,0.1,100);return rt.texture;
};
let b_blur=0.0;
// ---- design A: night studio. off pass (soft boxes only) + on pass (lamps lit)
const V=(...a)=>new T.Vector3(...a);
const SC=new T.Scene();window.SC=SC;
const cam=new T.PerspectiveCamera(26,390/844,0.05,60);window.cam=cam;
let floor,mirrorRT,glows=[];
const lampTex=()=>{const c=document.createElement('canvas');c.width=c.height=256;const x=c.getContext('2d');const g=x.createRadialGradient(128,128,0,128,128,128);
 g.addColorStop(0,'rgba(255,255,255,1)');g.addColorStop(.08,'rgba(255,246,228,.75)');g.addColorStop(.25,'rgba(255,226,170,.14)');g.addColorStop(.6,'rgba(255,211,105,.025)');g.addColorStop(1,'rgba(255,211,105,0)');x.fillStyle=g;x.fillRect(0,0,256,256);return new T.CanvasTexture(c)};
window.setupA=(paint='#0b0d10')=>{
  SC.add(car);
  for(const m of slots.paint){m.color.set(paint);m.metalness=.55;m.roughness=.32;m.clearcoat=1;m.clearcoatRoughness=.03;}
  for(const n of ['trim_paint'])for(const m of slots[n]||[]){m.color.set(paint);m.metalness=.4;m.roughness=.3}
  for(const m of slots.glass){m.color.set('#030405');m.transparent=true;m.opacity=.82;m.roughness=.02;m.metalness=0;m.depthWrite=false}
  for(const m of slots.rim||[]){m.color.set('#2a2d31');m.metalness=.9;m.roughness=.3}
  for(const n of ['plate','seat','interior','display'])for(const m of slots[n]||[]){m.color.set('#050506')}
  car.updateMatrixWorld(true);
  // lamp world boxes
  window.lamps={};
  car.traverse(o=>{if(!o.isMesh)return;const mats=[o.material].flat();mats.forEach((m,mi)=>{if(!/^(headlight|taillight)$/.test(m.name))return;
    const g=o.geometry,pos=g.attributes.position,idx=g.index;const grs=g.groups.length?g.groups.filter(x=>x.materialIndex===mi):[{start:0,count:idx?idx.count:pos.count}];
    const v=V();for(const gr of grs)for(let i=gr.start;i<gr.start+gr.count;i++){v.fromBufferAttribute(pos,idx?idx.getX(i):i).applyMatrix4(o.matrixWorld);const k=m.name+(v.x>0?'_L':'_R');(lamps[k]??=new T.Box3()).expandByPoint(v)}})});
  // wet dark floor: mirrored copy of the car below a translucent plane
  const mir=car.clone(true);mir.scale.y*=-1;mir.traverse(o=>{if(o.isMesh){o.material=[o.material].flat().map(m=>{const c=m.clone();c.side=T.DoubleSide;c.userData.src=m;return c});if(o.material.length===1)o.material=o.material[0]}});
  window.mir=mir;SC.add(mir);
  const fm=new T.ShaderMaterial({transparent:true,uniforms:{},vertexShader:'varying vec3 w;void main(){w=(modelMatrix*vec4(position,1.)).xyz;gl_Position=projectionMatrix*viewMatrix*vec4(w,1.);}',
    fragmentShader:'varying vec3 w;void main(){vec3 d=normalize(cameraPosition-w);float f=pow(1.-max(d.y,0.),3.);float a=mix(.97,.62,f);gl_FragColor=vec4(vec3(.0016,.0019,.0025),a);}'});
  floor=new T.Mesh(new T.PlaneGeometry(60,60),fm);floor.rotation.x=-Math.PI/2;floor.position.y=.001;floor.renderOrder=-1;SC.add(floor);
  // contact shadow
  const c=document.createElement('canvas');c.width=128;c.height=256;const x=c.getContext('2d');x.filter='blur(12px)';x.fillStyle='#000';x.fillRect(24,24,80,208);
  const sh=new T.Mesh(new T.PlaneGeometry(2.9,5.4),new T.MeshBasicMaterial({map:new T.CanvasTexture(c),transparent:true,depthWrite:false}));sh.rotation.x=-Math.PI/2;sh.position.y=.004;SC.add(sh);
  const tex=lampTex();
  for(const [k,b] of Object.entries(lamps)){const head=k.startsWith('head');const sx=k.endsWith('_L')?1:-1;const p=head?V(sx*.66,.628,2.16):V(sx*.7,.737,-2.2);
    const s=new T.Sprite(new T.SpriteMaterial({map:tex,color:head?'#fff3d6':'#ff2010',blending:T.AdditiveBlending,depthTest:true,transparent:true}));
    p.z+=head?.22:-.18;s.position.copy(p);s.userData={head,k};SC.add(s);glows.push(s);
    const r=s.clone();r.position.y*=-1;r.material=s.material.clone();r.material.depthTest=false;r.userData={head,k,refl:true};SC.add(r);glows.push(r);
    if(head){const l=new T.SpotLight('#ffe9bd',0,26,.5,.8,1.4);l.position.copy(p);l.target.position.set(p.x*1.15,.0,p.z+7);SC.add(l,l.target);l.userData.head=true;glows.push(l)}
  }
  // floor that receives the beam
  const hx=lamps.headlight_L.getCenter(V()).x,hz=lamps.headlight_L.max.z;
  const beam=new T.Mesh(new T.PlaneGeometry(40,40),new T.ShaderMaterial({transparent:true,blending:T.AdditiveBlending,depthWrite:false,uniforms:{k:{value:0},hx:{value:hx},hz:{value:hz}},
   vertexShader:'varying vec3 w;void main(){w=(modelMatrix*vec4(position,1.)).xyz;gl_Position=projectionMatrix*viewMatrix*vec4(w,1.);}',
   fragmentShader:'varying vec3 w;uniform float k,hx,hz;float b(float x){float z=w.z-hz;float s=.22+max(z,0.)*.26;float l=exp(-pow((w.x-x)/s,2.));return l*smoothstep(.0,1.3,z)*exp(-max(z-1.,0.)*.42);}void main(){float v=b(hx*1.05)+b(-hx*1.05);gl_FragColor=vec4(vec3(1.,.86,.62)*v*.085*k,1.);}'}));
  beam.rotation.x=-Math.PI/2;beam.position.y=.006;beam.userData.beam=true;SC.add(beam);glows.push(beam);
  // faint haze behind the car so the silhouette separates from the dark
  const hz2=new T.Sprite(new T.SpriteMaterial({map:hazeTex(),transparent:true,depthWrite:false,opacity:1}));hz2.renderOrder=-5;window.haze=hz2;SC.add(hz2);
  return JSON.stringify(Object.fromEntries(Object.entries(lamps).map(([k,b])=>[k,[b.min.toArray(),b.max.toArray()]])));
};
function hazeTex(){const c=document.createElement('canvas');c.width=c.height=256;const x=c.getContext('2d');const g=x.createRadialGradient(128,128,0,128,128,128);
 g.addColorStop(0,'rgba(92,92,96,.30)');g.addColorStop(.5,'rgba(64,64,68,.12)');g.addColorStop(1,'rgba(40,40,44,0)');x.fillStyle=g;x.fillRect(0,0,256,256);const t=new T.CanvasTexture(c);t.colorSpace=T.SRGBColorSpace;return t}
window.lampsOn=k=>{ // k 0..1
  for(const m of slots.headlight){m.emissive.set('#fff1d2');m.emissiveIntensity=.06+k*9}
  for(const m of slots.taillight){m.emissive.set('#ff1206');m.emissiveIntensity=.04+k*4.5}
  mir.traverse(o=>{if(o.isMesh)for(const m of [o.material].flat()){const s=m.userData.src;if(s&&/light$/.test(m.name)){m.emissive.copy(s.emissive);m.emissiveIntensity=s.emissiveIntensity*.6}}});
  for(const g of glows){const u=g.userData;
    if(u.beam)g.material.uniforms.k.value=k;
    else if(g.isSpotLight)g.intensity=0;
    else{const face=u.head?1:-1;const d=cam.position.clone().sub(g.position).normalize();const dot=Math.max(0,d.z*face);const pw=Math.pow(dot,1.5);
      const z=(u.head?2.1:1.25)*(.35+.65*pw);g.scale.set(z,z,1);g.material.opacity=k*(u.refl?.28:1)*Math.min(1,pw*1.6);}}
};
window.frame=(p,t,fov,boxes,on,amb)=>{cam.position.set(...p);cam.fov=fov;cam.lookAt(...t);cam.updateProjectionMatrix();
  const e=setEnv(boxes,amb);{const d=V(...t).sub(cam.position).normalize();haze.position.copy(cam.position).addScaledVector(d,cam.position.length()+5);haze.position.y=1.0;haze.scale.set(9,6,1)}SC.environment=e;SC.background=new T.Color(.0016,.0019,.0025);SC.environmentIntensity=1;R.toneMappingExposure=1.55+on*(window.wash??.5);lampsOn(on);R.render(SC,cam);return true};

const ease=x=>x*x*(3-2*x),L=(a,b,t)=>a+(b-a)*t,L3=(a,b,t)=>a.map((v,i)=>L(v,b[i],t));
const roof=(z,w,i)=>({p:[0,4.4,z],w,h:6.5,i,t:[0,0,z]});
window.SHOTS=[
 // lamp macro
 {p0:[2.35,.98,5.3],p1:[1.75,.86,5.0],t0:[.62,.3,1.7],t1:[.5,.3,1.8],f0:24,f1:23,b:t=>[roof(L(4.2,-1.2,t),.9,8),{p:[5,L(1.2,3.2,t),4],w:.4,h:3,i:7}]},
 // beside the engine: a slow drift. Above ~4 px per film frame a 30 fps film reads as stutter on a phone
 {p0:[7.5,1.0,.92],p1:[7.4,.95,1.52],t0:[0,.1,.96],t1:[0,.1,1.32],f0:25,f1:25,b:t=>[roof(L(-4,4,t),.8,10),{p:[8,2.5,0],w:8,h:.3,i:7},{p:[9,.6,L(-7,7,t)],w:.9,h:3,i:6}]},
 // rear three-quarter
 {p0:[-4.6,1.45,-11.2],p1:[-2.5,1.3,-11.9],t0:[0,-.32,0],t1:[0,-.32,0],f0:23,f1:22,b:t=>[roof(L(-5,2.5,t),1.1,8),{p:[6,1.4,-3],w:.5,h:2.6,i:8},{p:[-7,2.4,L(-4,1,t)],w:.3,h:5,i:6}]},
 // the whole face
 {p0:[3.6,1.3,13.2],p1:[5.0,1.4,12.2],t0:[-.2,-.75,0],t1:[-.1,-.75,0],f0:29,f1:27.5,b:t=>[roof(L(5,-2.5,t),1.2,8),{p:[-6,1.4,3],w:.5,h:2.6,i:9},{p:[7,2.4,L(4,-1,t)],w:.3,h:5,i:6}]},
];
window.at=(i,t,on)=>{window.wash=i===1?1.7:.5;const s=SHOTS[i];const e=L(t,ease(t),.35);return frame(L3(s.p0,s.p1,e),L3(s.t0,s.t1,e),L(s.f0,s.f1,e),s.b(e),on,.004)};

// ---- design C: plan view. painted pass + x-ray pass, same camera
window.setupC=()=>{setupA('#1b222b');mir.visible=false;for(const g of glows)g.visible=false;haze.visible=false;
 for(const m of slots.glass){m.opacity=.9}
};
window.topView=(mode)=>{cam.position.set(0,17,-1.12);cam.up.set(0,0,1);cam.fov=28.5;cam.lookAt(0,0,-1.12);cam.updateProjectionMatrix();
 if(mode==='paint'){SC.environment=setEnv([{p:[-1.6,5,0],w:.5,h:9,i:7,t:[-1.6,0,0]},{p:[1.9,5,0],w:.25,h:9,i:5,t:[1.9,0,0]},{p:[-8,2,0],w:1.2,h:9,i:6},{p:[8,2,0],w:.7,h:9,i:7}],.03);
  SC.background=new T.Color(0,0,0);R.toneMappingExposure=1.5;floor.visible=false;R.render(SC,cam);return}
 const X=new T.Scene();X.background=new T.Color(0,0,0);
 const mk=(col,pw,k,base)=>new T.ShaderMaterial({transparent:true,depthWrite:false,depthTest:false,blending:T.AdditiveBlending,side:T.DoubleSide,uniforms:{c:{value:new T.Color(col)},p:{value:pw},k:{value:k},b:{value:base}},
  vertexShader:'varying vec3 n,v;void main(){vec4 m=modelViewMatrix*vec4(position,1.);n=normalize(normalMatrix*normal);v=normalize(-m.xyz);gl_Position=projectionMatrix*m;}',
  fragmentShader:'varying vec3 n,v;uniform vec3 c;uniform float p,k,b;void main(){float f=pow(1.-abs(dot(normalize(n),normalize(v))),p);gl_FragColor=vec4(c*(f*k+b),1.);}'});
 const M={shell:mk('#7f9fc4',2.6,.34,.006),glass:mk('#9fc0e4',2.2,.16,.008),mech:mk('#ffd369',1.35,.55,.035),wheel:mk('#a9c1dd',1.8,.3,.012),cabin:mk('#8fb0d6',1.6,.13,.006)};
 const c=car.clone(true);c.traverse(o=>{if(!o.isMesh)return;let q=o,path='';while(q){path+=q.name+'/';q=q.parent}const n=[o.material].flat()[0].name;
  o.material=/engine|brake/.test(path)?M.mech:/wheel_/.test(path)&&!/steering/.test(path)?M.wheel:/interior|steering/.test(path)||/seat|dashboard|interior/.test(n)?M.cabin:n==='glass'?M.glass:M.shell});
 X.add(c);R.toneMappingExposure=1.25;R.render(X,cam)};

// ---- merged design: same camera, four passes (lamps off, lamps on, body lines, mechanical parts)
const V3=(...a)=>new T.Vector3(...a);
window.MIX=[
 SHOTS[0],
 SHOTS[1],
 {top:true,h0:23.2,h1:21.6,r0:.10,r1:-.07,b:t=>[{p:[L(-3.4,1.2,t),5,0],w:.5,h:9,i:4.2,t:[L(-3.4,1.2,t),0,0]},{p:[-8,2,0],w:1.2,h:9,i:6},{p:[8,2,0],w:.7,h:9,i:7}]},
 SHOTS[3],
];
const lineMat=(pw,k,base)=>new T.ShaderMaterial({transparent:true,depthWrite:false,depthTest:false,blending:T.AdditiveBlending,side:T.DoubleSide,uniforms:{p:{value:pw},k:{value:k},b:{value:base}},
 vertexShader:'varying vec3 n,v;void main(){vec4 m=modelViewMatrix*vec4(position,1.);n=normalize(normalMatrix*normal);v=normalize(-m.xyz);gl_Position=projectionMatrix*m;}',
 fragmentShader:'varying vec3 n,v;uniform float p,k,b;void main(){float f=pow(1.-abs(dot(normalize(n),normalize(v))),p);gl_FragColor=vec4(vec3(f*k+b),1.);}'});
let XS,XM;
window.setupMix=()=>{setupA();
 const make=pick=>{const S=new T.Scene();S.background=new T.Color(0,0,0);const c=car.clone(true);const drop=[],edges=[];
  c.traverse(o=>{if(!o.isMesh)return;let q=o,path='';while(q){path+=q.name+'/';q=q.parent}const n=[o.material].flat()[0].name;
   const kind=/engine|brake/.test(path)?'mech':/wheel_/.test(path)&&!/steering/.test(path)?'wheel':/interior|steering/.test(path)||/seat|dashboard|interior/.test(n)?'cabin':n==='glass'?'glass':/underbody|black_trim/.test(n)?'under':'shell';
   if((kind==='mech')!==(pick==='mech'))drop.push(o);else{o.material=MAT[kind];if(kind==='mech')edges.push(o)}});
  for(const o of edges)o.add(new T.LineSegments(new T.EdgesGeometry(o.geometry,24),new T.LineBasicMaterial({color:'#ffffff',transparent:true,opacity:.95,blending:T.AdditiveBlending,depthTest:false,depthWrite:false})));
  drop.forEach(o=>o.visible=false);S.add(c);return S};
 const MAT={shell:lineMat(2.7,.42,.004),glass:lineMat(2.2,.2,.006),mech:lineMat(2.2,.16,.05),under:lineMat(3,.05,0),wheel:lineMat(1.7,.36,.012),cabin:lineMat(1.6,.2,.006)};
 XS=make('shell');XM=make('mech');
};
// parts the labels point at
window.PARTS={engine:[0,.72,1.5],cooling:[.45,.55,2.2],gearbox:[0,.45,.55],brakeF:[.93,.355,1.445],brakeR:[.93,.355,-1.435],exhaust:[-.5,.3,-2.15],lamp:[.7,.62,2.2]};
window.pose=(i,t)=>{const s=MIX[i],e=L(t,ease(t),.35);
 if(s.top){const h=L(s.h0,s.h1,e),a=L(s.r0,s.r1,e);cam.up.set(Math.sin(a),0,Math.cos(a));cam.position.set(0,h,-1.0);cam.fov=25;cam.lookAt(0,0,-1.0)}
 else{cam.up.set(0,1,0);cam.position.set(...L3(s.p0,s.p1,e));cam.fov=L(s.f0,s.f1,e);cam.lookAt(...L3(s.t0,s.t1,e))}
 cam.updateProjectionMatrix();cam.updateMatrixWorld();return [s,e]};
window.passes=(i,t,draw)=>{const [s,e]=pose(i,t);SC.environment=setEnv(s.b(e),.004);SC.background=new T.Color(.0018,.0018,.002);SC.environmentIntensity=1;
 haze.visible=!s.top;if(!s.top){const d=V3();cam.getWorldDirection(d);haze.position.copy(cam.position).addScaledVector(d,cam.position.length()+5);haze.position.y=1;haze.scale.set(9,6,1)}
 for(const on of [0,1]){R.toneMappingExposure=1.55+on*(i===1?1.7:.5);lampsOn(on);if(s.top)for(const g of glows){if(g.isSprite){const b=on*(g.userData.refl?0:.55);g.scale.set(1.3,1.3,1);g.material.opacity=b}if(g.userData.beam)g.material.uniforms.k.value=on*4}R.render(SC,cam);draw(on)}
 const tm=R.toneMapping;R.toneMapping=T.NoToneMapping;R.render(XS,cam);draw(2);R.render(XM,cam);draw(3);R.toneMapping=tm;
 const o={};for(const [k,p] of Object.entries(PARTS)){const v=V3(...p).project(cam);o[k]=[+(v.x*.5+.5).toFixed(4),+(.5-v.y*.5).toFixed(4)]}return o};

// ---- the button: the same car from above, nose to the left, paint split so the app colour can be applied
window.sprite=(paint)=>{SC.background=null;R.setClearColor(0,0);for(const o of [mir,floor,haze,...glows])o.visible=false;SC.children.forEach(o=>{if(o!==car)o.visible=false});
 for(const n of ['paint','trim_paint'])for(const m of slots[n]||[]){m.color.set(paint);m.metalness=0;m.roughness=.42;m.clearcoat=1;m.clearcoatRoughness=.06}
 for(const m of slots.glass){m.color.set('#05070a');m.opacity=.96}
 for(const m of slots.headlight){m.emissive.set('#fff6df');m.emissiveIntensity=2.5}for(const m of slots.taillight){m.emissive.set('#ff1206');m.emissiveIntensity=1}
 const c=new T.OrthographicCamera(-2.5,2.5,1.2,-1.2,.1,30);c.up.set(-1,0,0);c.position.set(0,10,.02);c.up.set(-1,0,0);c.lookAt(0,0,.02);
 SC.environment=setEnv([{p:[-1.1,5,0],w:.5,h:9,i:9,t:[-1.1,0,0]},{p:[0,8,0],w:5,h:12,i:.42},{p:[-8,2,0],w:2,h:9,i:4},{p:[8,2,0],w:1.4,h:9,i:3}],.06);R.toneMappingExposure=1.2;R.render(SC,c)};
