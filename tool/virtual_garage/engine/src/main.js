import {
  ACESFilmicToneMapping, AnimationMixer, Box3, Clock, LoopOnce, NeutralToneMapping,
  Scene, SpotLight, SRGBColorSpace, Vector3, WebGLRenderer,
} from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import { MeshoptDecoder } from 'three/examples/jsm/libs/meshopt_decoder.module.js';
import { GarageCamera } from './camera.js';
import { Drive } from './drive.js';
import { detectCapabilities, mapMaterials } from './capabilities.js';
import { GarageEnvironment } from './environment.js';
import { Files } from './files.js';
import { Hotspots } from './hotspots.js';
import { applyCustomization, applyLamps, normalizeProviderModel, upgradeMaterials } from './materials.js';

// Quality tiers: pixel ratio cap, shadow map, mirrored floor.
const QUALITY = {
  low: { ratio: 1, shadow: 512, mirror: false },
  medium: { ratio: 1.5, shadow: 1024, mirror: false },
  high: { ratio: 2, shadow: 2048, mirror: true },
};

const post = (type, data = {}) =>
  globalThis.GarageBridge?.postMessage(JSON.stringify({ type, ...data }));

class Garage {
  constructor() {
    this.canvas = document.getElementById('stage');
    this.renderer = new WebGLRenderer({
      canvas: this.canvas, antialias: true, powerPreference: 'high-performance',
    });
    this.renderer.outputColorSpace = SRGBColorSpace;
    this.renderer.toneMapping = NeutralToneMapping ?? ACESFilmicToneMapping;
    this.renderer.shadowMap.enabled = true;
    this.renderer.shadowMap.autoUpdate = false;
    this.renderer.autoClear = false;
    this.renderer.info.autoReset = false;
    this.scene = new Scene();
    this.files = new Files((file) => post('need', { file }));
    this.environment = new GarageEnvironment(this.scene, this.renderer, this.files);
    this.camera = new GarageCamera(this.canvas, () => this.invalidate());
    this.hotspots = new Hotspots(document.getElementById('spots'),
      (id) => post('hotspot', { id }));
    this.drive = new Drive();
    this.veil = document.getElementById('veil');
    this.clock = new Clock();
    this.size = new Vector3(1.85, 1.46, 4.72);
    this.center = new Vector3(0, 0.6, 0);
    this.quality = QUALITY.medium;
    this.lamps = {};
    this.frameTimes = [];
    this.spin = false;
    this.paused = false;
    this.ratioScale = 1;

    this.canvas.addEventListener('webglcontextlost', (event) => {
      event.preventDefault();
      this.lost = true;
      post('contextLost');
    });
    this.canvas.addEventListener('webglcontextrestored', () => {
      this.lost = false;
      post('contextRestored');
      this.#arrange();
    });
    document.addEventListener('visibilitychange', () => {
      if (!document.hidden) this.invalidate();
    });
    new ResizeObserver(() => this.resize()).observe(document.body);
    this.resize();
  }

  // ---- frame loop: runs only while something moves ----

  invalidate() {
    // Inside a frame the loop decides about the next one by itself; asking
    // here too would start a second loop and draw everything twice.
    if (this.ticking) { this.again = true; return; }
    if (this.frame || this.paused || this.lost) return;
    this.clock.getDelta();
    this.frame = requestAnimationFrame(() => this.tick());
  }

  get active() {
    return this.camera.isMoving || this.spin || this.mixing || this.drive.active
      || this.lamps.left || this.lamps.right || this.lamps.hazard;
  }

  tick() {
    this.frame = 0;
    if (this.paused || this.lost) return;
    this.ticking = true;
    this.again = false;
    try {
      this.step(this.clock.getDelta());
    } finally {
      // One failed frame must not stop the view for good.
      this.ticking = false;
    }
    if ((this.active || this.again) && !this.paused) {
      this.frame = requestAnimationFrame(() => this.tick());
    }
  }

  step(elapsed) {
    const dt = Math.min(0.05, elapsed);
    const rush = this.drive.effects && !this.camera.reducedMotion && !this.camera.inside
      ? Math.min(1, Math.max(0, (this.drive.speed - 8) / 28)) : 0;
    this.camera.rushTarget = rush;
    this.camera.update(dt);
    if (this.drive.active) {
      const metres = this.drive.update(dt);
      this.environment.travel(metres, this.drive.speed, this.drive.effects);
    }
    if (this.mixer && this.mixing) {
      this.mixer.update(dt);
      this.mixing = this.actions.some((a) => a.isRunning());
      this.shadowDirty = true;
    }
    if (this.spin) {
      for (const wheel of this.spinNodes) wheel.rotation.x += dt * 5 * wheel.userData.side;
    }
    this.blink();
    this.render();
    this.measure(elapsed);
  }

  blink() {
    const on = Math.floor(performance.now() / 380) % 2 === 0;
    const blinking = this.lamps.left || this.lamps.right || this.lamps.hazard;
    if (this.slots && (blinking || this.lampsDirty) && (on !== this.blinkState || this.lampsDirty)) {
      applyLamps(this.slots, this.lamps, on);
      this.blinkState = on;
      this.lampsDirty = false;
    }
  }

  render() {
    const { renderer, scene, environment, vehicle } = this;
    const camera = this.camera.camera;
    renderer.info.reset();
    environment.clearView(camera);
    if (this.shadowDirty) {
      renderer.shadowMap.needsUpdate = true;
      this.shadowDirty = false;
    }
    renderer.clear();
    // Inside the cabin the roof hides the lights: brighten, as the eye does.
    scene.environmentIntensity = (environment.brightness ?? 1) * (this.camera.inside ? 1.7 : 1);
    const mirror = this.quality.mirror && vehicle && !this.camera.inside
      && (environment.mirror ?? 0) > 0;
    if (mirror) {
      // The car upside down under a slightly transparent floor: a real
      // reflection for one extra draw of the car.
      environment.floorGroup.visible = false;
      vehicle.scale.y = -1;
      vehicle.updateMatrixWorld(true);
      renderer.render(scene, camera);
      vehicle.scale.y = 1;
      vehicle.updateMatrixWorld(true);
      environment.floorGroup.visible = true;
      environment.group.visible = false;
      renderer.clearDepth();
      renderer.render(scene, camera);
      environment.group.visible = true;
    } else {
      renderer.render(scene, camera);
    }
    this.hotspots.update(camera, this.width, this.height, this.center, !this.camera.inside);
  }

  /** Adaptive quality: if the device cannot keep up, draw fewer pixels. */
  measure(dt) {
    // One long gap is a pause, not a slow device.
    if (!this.active || dt > 0.25) return;
    this.frameTimes.push(dt);
    if (this.frameTimes.length < 45) return;
    const sorted = [...this.frameTimes].sort((a, b) => a - b);
    const typical = sorted[Math.floor(sorted.length / 2)];
    this.lastFps = 1 / typical;
    this.frameTimes = [];
    if (typical > 1 / 38 && this.ratioScale > 0.55) {
      this.ratioScale *= 0.82;
      this.resize();
      post('quality', { scale: this.ratioScale });
    }
  }

  resize() {
    const width = Math.max(1, document.body.clientWidth);
    const height = Math.max(1, document.body.clientHeight);
    this.width = width;
    this.height = height;
    this.renderer.setPixelRatio(
      Math.min(devicePixelRatio || 1, this.quality.ratio) * this.ratioScale);
    this.renderer.setSize(width, height, false);
    this.camera.resize(width, height);
    this.invalidate();
  }

  // ---- commands from the app ----

  config({ quality, reducedMotion, freeOrbit, spotsLabel }) {
    if (quality && QUALITY[quality]) {
      this.quality = QUALITY[quality];
      this.ratioScale = 1;
      this.environment.setShadowSize(this.quality.shadow);
      this.shadowDirty = true;
    }
    if (reducedMotion !== undefined) {
      this.camera.reducedMotion = reducedMotion;
      if (reducedMotion) { this.camera.autoRotate = false; this.spin = false; }
    }
    if (freeOrbit !== undefined) this.camera.free = freeOrbit;
    if (spotsLabel) this.hotspots.layer.setAttribute('aria-label', spotsLabel);
    this.resize();
  }

  beginLoad({ token }) {
    this.loadToken = token;
    this.chunks = [];
  }

  chunk({ token, data }) {
    if (token === this.loadToken) this.chunks.push(data);
  }

  async endLoad({ token, mapping, fit }) {
    if (token !== this.loadToken) return;
    const started = performance.now();
    const text = this.chunks;
    this.chunks = [];
    let gltf;
    try {
      const parts = text.map((part) => Uint8Array.from(atob(part), (c) => c.charCodeAt(0)));
      const bytes = new Uint8Array(parts.reduce((n, p) => n + p.length, 0));
      let offset = 0;
      for (const part of parts) { bytes.set(part, offset); offset += part.length; }
      const loader = new GLTFLoader();
      loader.setMeshoptDecoder(MeshoptDecoder);
      gltf = await loader.parseAsync(bytes.buffer, '');
    } catch (error) {
      if (token === this.loadToken) post('loadFailed', { token, message: String(error?.message ?? error) });
      return;
    }
    if (token !== this.loadToken) { this.release(gltf.scene); return; }
    this.install(gltf, mapping, fit);
    // The car appears in its place, not before it.
    await Promise.race([this.arranged, new Promise((done) => { setTimeout(done, 5000); })]);
    if (token !== this.loadToken) return;
    post('loaded', {
      token,
      milliseconds: Math.round(performance.now() - started),
      capabilities: this.capabilities,
      stats: this.stats(),
    });
  }

  install(gltf, mapping, fit) {
    this.clearVehicle();
    const root = gltf.scene;
    if (fit?.normalize) normalizeProviderModel(root);
    this.slots = mapMaterials(root, mapping);
    upgradeMaterials(root, this.slots);
    this.capabilities = detectCapabilities(gltf, this.slots);

    // Any licensed model: metres, centred, standing on the floor.
    const box = new Box3().setFromObject(root);
    const raw = box.getSize(new Vector3());
    const length = Number(fit?.length);
    if (length >= 2 && length <= 20) {
      // Provider files have no real units (about 1 long): the app gives the length.
      root.scale.setScalar(length / Math.max(raw.x, raw.z));
    } else if (raw.z > 30 || raw.z < 1) {
      root.scale.setScalar(4.7 / Math.max(raw.x, raw.z));
    }
    box.setFromObject(root);
    const middle = box.getCenter(new Vector3());
    root.position.sub(new Vector3(middle.x, box.min.y, middle.z));
    box.setFromObject(root);
    box.getSize(this.size);
    this.center.set(0, this.size.y * 0.45, 0);

    root.traverse((object) => {
      if (!object.isMesh) return;
      const glass = [object.material].flat().every((m) => m.transparent);
      object.castShadow = !glass;
      object.receiveShadow = !glass;
      if (glass) object.renderOrder = 2;
    });
    // Right wheels are the left wheel turned round, so they spin the other way.
    this.spinNodes = [];
    root.traverse((object) => {
      if (!/^spin(_\d+)?$/.test(object.name)) return;
      object.userData.side = object.parent.name.includes('right') ? -1 : 1;
      this.spinNodes.push(object);
    });
    this.frontWheels = ['wheel_front_left', 'wheel_front_right']
      .map((name) => root.getObjectByName(name)).filter(Boolean)
      .map((node) => ({ node, rest: node.rotation.y }));
    this.steeringWheel = root.getObjectByName('steering_wheel');

    this.vehicle = root;
    this.mixer = new AnimationMixer(root);
    this.actions = gltf.animations.map((clip) => {
      const action = this.mixer.clipAction(clip);
      action.setLoop(LoopOnce);
      action.clampWhenFinished = true;
      return action;
    });
    this.scene.add(root);
    this.drive.setVehicle(root);
    root.updateMatrixWorld(true);
    const seat = root.getObjectByName('camera_driver')?.getWorldPosition(new Vector3());
    this.camera.setModel(this.size, seat ?? null);
    this.#beams();
    if (this.definition) this.#arrange();
    if (this.look) applyCustomization(root, this.slots, this.look);
    this.lampsDirty = true;
    this.shadowDirty = true;
    if (this.spotList) this.hotspots.set(this.spotList, root);
    this.invalidate();
  }

  #beams() {
    this.beams = [-1, 1].map((side) => {
      const beam = new SpotLight('#eaf1ff', 0, 16, 0.5, 0.7, 1.4);
      beam.position.set(side * this.size.x * 0.34, this.size.y * 0.42, this.size.z * 0.5 + 0.1);
      beam.target.position.set(side * this.size.x * 0.3, 0, this.size.z * 0.5 + 6);
      this.scene.add(beam, beam.target);
      return beam;
    });
  }

  customize({ look }) {
    this.look = look;
    if (this.vehicle) applyCustomization(this.vehicle, this.slots, look);
    this.invalidate();
  }

  setEnvironment({ definition, fade }) {
    if (definition.id && definition.id === this.definition?.id) return;
    const change = () => {
      this.definition = definition;
      this.#arrange();
    };
    clearTimeout(this.veilTimer);
    if (!fade || this.camera.reducedMotion || !this.vehicle) { change(); return; }
    // The world changes behind a short fade instead of a hard cut.
    this.veil.classList.add('on');
    this.veilTimer = setTimeout(change, 260);
  }

  /** Builds the current place round the current car, once its photos are in. */
  #arrange() {
    const definition = this.definition;
    const turn = (this.arranging = (this.arranging ?? 0) + 1);
    this.arranged = this.environment.prepare(definition).catch(() => ({})).then((photos) => {
      if (turn !== this.arranging) {
        for (const item of Object.values(photos)) {
          item?.dispose?.();
          item?.map?.dispose();
          item?.normalMap?.dispose();
        }
        return;
      }
      this.environment.apply(definition, this.size, photos);
      this.shadowDirty = true;
      this.veil.classList.remove('on');
      this.invalidate();
    });
    return this.arranged;
  }

  fileChunk({ file, data }) { this.files.chunk(file, data); }

  endFile({ file, found }) { this.files.end(file, found); }

  motion(data) {
    this.drive.set(data);
    if (data.steer !== undefined) this.steer({ value: data.steer });
    this.invalidate();
  }

  cinematic({ on }) { this.camera.setCinematic(on); this.invalidate(); }

  view({ name }) {
    if (name === 'interior') { this.camera.enter(); this.invalidate(); } else this.camera.goTo(name);
  }

  frameInset({ bottom }) { this.camera.setInset(bottom); }

  resetCamera() { this.camera.reset(); }

  autoRotate({ on }) {
    this.camera.autoRotate = on && !this.camera.reducedMotion;
    this.invalidate();
  }

  part({ name, open }) {
    const action = this.actions?.find((a) => a.getClip().name === `${name}_open`);
    if (!action) return;
    action.paused = false;
    action.timeScale = open ? 1 : -1;
    if (!open && action.time === 0) action.time = action.getClip().duration;
    if (this.camera.reducedMotion) {
      action.time = open ? action.getClip().duration : 0;
    }
    action.play();
    this.mixing = true;
    this.invalidate();
  }

  setLamps({ lamps }) {
    this.lamps = lamps;
    this.lampsDirty = true;
    for (const beam of this.beams ?? []) beam.intensity = lamps.head ? 60 : 0;
    this.invalidate();
  }

  spinWheels({ on }) {
    this.spin = on && !this.camera.reducedMotion;
    this.invalidate();
  }

  steer({ value }) {
    for (const { node, rest } of this.frontWheels ?? []) node.rotation.y = rest + value * 0.55;
    const wheel = this.steeringWheel;
    if (wheel) {
      const [x, y, z] = wheel.userData.axis ?? [0, 0, 1];
      wheel.quaternion.setFromAxisAngle(new Vector3(x, y, z).normalize(), -value * 2.4);
    }
    this.shadowDirty = true;
    this.invalidate();
  }

  setHotspots({ items }) {
    this.spotList = items;
    if (this.vehicle) this.hotspots.set(items, this.vehicle);
    this.invalidate();
  }

  pause() {
    this.paused = true;
    cancelAnimationFrame(this.frame);
    this.frame = 0;
  }

  resume() {
    this.paused = false;
    this.invalidate();
  }

  enable({ on }) { this.camera.enabled = on; }

  stats() {
    const { memory, render } = this.renderer.info;
    return {
      geometries: memory.geometries,
      textures: memory.textures,
      triangles: render.triangles,
      calls: render.calls,
      fps: this.lastFps ? Math.round(this.lastFps) : null,
      speed: this.drive.speed,
      distance: this.drive.distance,
      scene: this.definition?.id ?? null,
      pixelRatio: this.renderer.getPixelRatio(),
      width: this.width,
      height: this.height,
      running: Boolean(this.frame),
      view: {
        theta: this.camera.theta, phi: this.camera.phi, zoom: this.camera.zoom,
        inside: this.camera.inside,
      },
    };
  }

  requestStats({ id }) { post('stats', { id, stats: this.stats() }); }

  release(root) {
    root.traverse((object) => {
      object.geometry?.dispose();
      for (const material of [object.material].flat().filter(Boolean)) {
        for (const value of Object.values(material)) if (value?.isTexture) value.dispose();
        material.dispose();
      }
    });
  }

  clearVehicle() {
    this.hotspots.clear();
    this.mixer?.stopAllAction();
    for (const beam of this.beams ?? []) {
      this.scene.remove(beam, beam.target);
      beam.dispose();
    }
    this.beams = [];
    if (this.vehicle) {
      this.scene.remove(this.vehicle);
      this.release(this.vehicle);
    }
    this.drive.clear();
    this.vehicle = this.mixer = this.slots = null;
    this.actions = [];
    this.mixing = this.spin = false;
    this.lamps = {};
  }

  dispose() {
    this.pause();
    this.clearVehicle();
    this.environment.dispose();
    this.renderer.dispose();
    this.renderer.forceContextLoss();
  }
}

const COMMANDS = new Set([
  'config', 'beginLoad', 'chunk', 'endLoad', 'customize', 'setEnvironment', 'view',
  'frameInset', 'resetCamera', 'autoRotate', 'part', 'setLamps', 'spinWheels', 'steer',
  'motion', 'cinematic', 'fileChunk', 'endFile', 'setHotspots', 'pause', 'resume', 'enable', 'requestStats', 'dispose',
]);

window.addEventListener('error', (e) => post('error', { message: String(e.message) }));
window.addEventListener('unhandledrejection', (e) => post('error', { message: String(e.reason) }));

try {
  const garage = new Garage();
  // The only entry point. Unknown names are ignored.
  globalThis.garageCommand = (name, data) => {
    if (COMMANDS.has(name)) garage[name](data ?? {});
  };
  post('ready', { renderer: garage.renderer.capabilities.isWebGL2 ? 'webgl2' : 'webgl' });
} catch (error) {
  post('unsupported', { message: String(error?.message ?? error) });
}
