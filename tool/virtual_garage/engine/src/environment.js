import { loadLight, loadTexture, Place } from './place.js';
import { Road } from './road.js';
import {
  BackSide, BoxGeometry, CanvasTexture, CircleGeometry, Color, CylinderGeometry,
  DirectionalLight, DoubleSide, Group, HemisphereLight, Mesh, MeshBasicMaterial,
  MeshStandardMaterial, PCFSoftShadowMap, PlaneGeometry, PMREMGenerator,
  RepeatWrapping, RingGeometry, Scene, ShaderMaterial, ShadowMaterial, SphereGeometry,
  SRGBColorSpace, TorusGeometry, Vector3,
} from 'three';

// Environments are data (assets/virtual_garage/environments.json). This file
// only knows how to build the pieces a definition asks for, so a new
// environment needs no change here.

function dome(colors, radius, intensity = 1) {
  return new Mesh(
    new SphereGeometry(radius, 32, 24),
    new ShaderMaterial({
      side: BackSide,
      depthWrite: false,
      depthTest: false,
      toneMapped: false,
      uniforms: {
        top: { value: new Color(colors.top) },
        horizon: { value: new Color(colors.horizon) },
        ground: { value: new Color(colors.ground) },
        glow: { value: new Color(colors.glow ?? colors.horizon) },
        glowDirection: { value: new Vector3(...(colors.glowDirection ?? [0, 0.1, 1])).normalize() },
        glowPower: { value: colors.glowPower ?? 0 },
        intensity: { value: intensity },
      },
      vertexShader: `varying vec3 v; void main() {
        v = normalize(position);
        gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }`,
      fragmentShader: `varying vec3 v;
        uniform vec3 top, horizon, ground, glow, glowDirection;
        uniform float intensity, glowPower;
        void main() {
          vec3 d = normalize(v);
          vec3 c = d.y >= 0.0
            ? mix(horizon, top, pow(smoothstep(0.0, 0.75, d.y), 0.6))
            : mix(horizon, ground, smoothstep(0.0, 0.18, -d.y));
          c += glow * glowPower * pow(max(dot(d, glowDirection), 0.0), 6.0);
          gl_FragColor = vec4(c * intensity, 1.0);
          #include <colorspace_fragment>
        }`,
    }),
  );
}

function canvasTexture(size, draw) {
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = size;
  draw(canvas.getContext('2d'), size);
  const texture = new CanvasTexture(canvas);
  texture.colorSpace = SRGBColorSpace;
  return texture;
}

/** Small deterministic noise, so every open looks the same. */
function random(seed) {
  let s = seed;
  return () => {
    s = (s * 16807) % 2147483647;
    return s / 2147483647;
  };
}

function grain(base, spread, seed) {
  const next = random(seed);
  const color = new Color(base);
  return canvasTexture(256, (ctx, size) => {
    const image = ctx.createImageData(size, size);
    for (let i = 0; i < size * size; i++) {
      const n = 1 + (next() - 0.5) * spread;
      const [r, g, b] = color.toArray().map((v) => Math.min(1, v * n) ** (1 / 2.2) * 255);
      image.data.set([r, g, b, 255], i * 4);
    }
    ctx.putImageData(image, 0, 0);
  });
}

const PROPS = {
  // Back wall with vertical panels and light strips.
  studio_wall(group, { color, light }) {
    const wall = new MeshStandardMaterial({ color, roughness: 0.7 });
    for (let i = -13; i < 13; i++) {
      const panel = new Mesh(new BoxGeometry(2.1, 5.4, 0.2), wall);
      const a = i * 0.24;
      panel.position.set(Math.sin(a) * 11, 2.6, -Math.cos(a) * 11);
      panel.rotation.y = -a;
      group.add(panel);
      if (light && i % 2 === 0 && Math.abs(i) < 5) {
        const strip = new Mesh(new BoxGeometry(0.06, 4.6, 0.06), new MeshBasicMaterial({ color: light }));
        strip.position.set(Math.sin(a + 0.12) * 10.8, 2.5, -Math.cos(a + 0.12) * 10.8);
        group.add(strip);
      }
    }
  },
  ceiling_lights(group, { color, count = 3, length = 7, height = 4.6 }) {
    const material = new MeshBasicMaterial({ color });
    for (let i = 0; i < count; i++) {
      const tube = new Mesh(new BoxGeometry(0.16, 0.05, length), material);
      tube.position.set((i - (count - 1) / 2) * 2.4, height, -1);
      group.add(tube);
    }
  },
  columns(group, { color, trim }) {
    const concrete = new MeshStandardMaterial({ color, roughness: 0.92 });
    const band = new MeshStandardMaterial({ color: trim, roughness: 0.6 });
    for (const x of [-6.4, 6.4]) {
      for (const z of [-8.5, -2.5]) {
        const column = new Mesh(new BoxGeometry(0.75, 5.2, 0.75), concrete);
        column.position.set(x, 2.6, z);
        const stripe = new Mesh(new BoxGeometry(0.78, 0.5, 0.78), band);
        stripe.position.set(x, 1.1, z);
        group.add(column, stripe);
      }
    }
    for (const turn of [0, 1, 2, 3]) {
      const wall = new Mesh(new PlaneGeometry(26, 5.2), concrete);
      const a = (turn * Math.PI) / 2;
      wall.position.set(Math.sin(a) * -13, 2.6, Math.cos(a) * -13);
      wall.rotation.y = a;
      group.add(wall);
    }
  },
  garage_door(group, { color, frame }) {
    const panel = new MeshStandardMaterial({ color, roughness: 0.55 });
    const dark = new MeshStandardMaterial({ color: frame, roughness: 0.6 });
    for (let i = 0; i < 5; i++) {
      const slat = new Mesh(new BoxGeometry(6, 0.56, 0.08), panel);
      slat.position.set(0, 0.3 + i * 0.6, -6.9);
      group.add(slat);
    }
    const wall = new Mesh(new BoxGeometry(17, 4.4, 0.2), dark);
    wall.position.set(0, 2.2, -7.1);
    group.add(wall);
    for (const x of [-5.6, 5.6]) {
      for (let i = 0; i < 4; i++) {
        const shelf = new Mesh(new BoxGeometry(2.6, 0.06, 0.6), panel);
        shelf.position.set(x, 0.5 + i * 0.7, -6.6);
        group.add(shelf);
      }
    }
  },
  road(group, { line }) {
    const paint = new MeshBasicMaterial({ color: line });
    for (let i = -9; i <= 9; i++) {
      const dash = new Mesh(new PlaneGeometry(0.16, 2.4), paint);
      dash.rotation.x = -Math.PI / 2;
      dash.position.set(3.1, 0.006, i * 5);
      group.add(dash);
    }
    const edge = new Mesh(new PlaneGeometry(0.14, 110), paint);
    edge.rotation.x = -Math.PI / 2;
    edge.position.set(-3.3, 0.006, 0);
    group.add(edge);
  },
  sea(group, { color, sun }) {
    const water = new Mesh(new PlaneGeometry(220, 90),
      new MeshStandardMaterial({ color, roughness: 0.22, metalness: 0.35 }));
    water.rotation.x = -Math.PI / 2;
    water.position.set(0, -0.5, -62);
    const disc = new Mesh(new CircleGeometry(3.4, 40), new MeshBasicMaterial({ color: sun, toneMapped: false }));
    disc.position.set(-16, 4.2, -78);
    group.add(water, disc);
  },
  hills(group, { color, seed = 7, height = 7, distance = 62 }) {
    const next = random(seed);
    const material = new MeshBasicMaterial({ color, fog: false });
    for (let i = 0; i < 16; i++) {
      const a = (i / 16) * Math.PI * 2;
      const h = height * (0.45 + next());
      const hill = new Mesh(new SphereGeometry(1, 20, 10), material);
      hill.scale.set(16 + next() * 14, h, 10);
      hill.position.set(Math.sin(a) * distance, -0.6, Math.cos(a) * distance);
      hill.lookAt(0, -0.6, 0);
      group.add(hill);
    }
  },
  skyline(group, { color, windows, seed = 11 }) {
    const next = random(seed);
    const facade = canvasTexture(256, (ctx, size) => {
      ctx.fillStyle = color;
      ctx.fillRect(0, 0, size, size);
      for (let y = 6; y < size; y += 16) {
        for (let x = 6; x < size; x += 14) {
          const r = next();
          if (r < 0.52) continue;
          ctx.globalAlpha = 0.35 + next() * 0.65;
          ctx.fillStyle = windows[Math.floor(next() * windows.length)];
          ctx.fillRect(x, y, 7, 8);
        }
      }
    });
    facade.wrapS = facade.wrapT = RepeatWrapping;
    for (let i = 0; i < 34; i++) {
      const a = (i / 34) * Math.PI * 2;
      const w = 5 + next() * 6;
      const h = 8 + next() * 24;
      const map = facade.clone();
      map.repeat.set(w / 8, h / 8);
      const tower = new Mesh(new BoxGeometry(w, h, 5), new MeshBasicMaterial({ map }));
      const r = 40 + next() * 22;
      tower.position.set(Math.sin(a) * r, h / 2 - 0.5, Math.cos(a) * r);
      tower.lookAt(0, h / 2 - 0.5, 0);
      group.add(tower);
    }
  },
};

export class GarageEnvironment {
  constructor(scene, renderer, files) {
    this.scene = scene;
    this.renderer = renderer;
    this.files = files;
    this.pmrem = new PMREMGenerator(renderer);
    this.group = new Group();
    this.group.name = 'environment';
    this.floorGroup = new Group();
    scene.add(this.group, this.floorGroup);
    this.sun = new DirectionalLight('#ffffff', 1);
    this.sun.castShadow = true;
    this.sun.shadow.bias = -0.0004;
    this.sun.shadow.normalBias = 0.02;
    this.fill = new HemisphereLight('#ffffff', '#222222', 0.3);
    scene.add(this.sun, this.sun.target, this.fill);
    renderer.shadowMap.type = PCFSoftShadowMap;
    this.shadowSize = 1024;
  }

  #clear() {
    for (const group of [this.group, this.floorGroup]) {
      group.traverse((object) => {
        object.geometry?.dispose();
        for (const material of [object.material].flat().filter(Boolean)) {
          material.map?.dispose();
          material.normalMap?.dispose();
          material.alphaMap?.dispose();
          material.dispose();
        }
      });
      group.clear();
    }
    this.road?.dispose();
    this.road = null;
    this.place?.dispose();
    this.place = null;
    this.target?.dispose();
    this.target = null;
  }

  /** Reads the photos a place needs. Nothing on screen changes meanwhile. */
  async prepare(definition) {
    const { place, ground, road } = definition;
    const get = (name, options) => (name ? loadTexture(this.files, name, options) : null);
    const pair = async (name) => {
      if (!name) return null;
      const [map, normalMap] = await Promise.all([
        get(`places/${name}_diff.webp`, { repeat: true }),
        get(`places/${name}_nor.webp`, { repeat: true, photo: false }),
      ]);
      return map && { map, normalMap };
    };
    const [picture, light, soil, asphalt] = await Promise.all([
      get(place?.picture), place?.light ? loadLight(this.files, place.light) : null,
      pair(ground?.texture), pair(road?.texture),
    ]);
    return { picture, light, soil, asphalt };
  }

  apply(definition, size, photos = {}) {
    this.definition = definition;
    this.#clear();
    const d = definition;
    const { picture, light: baked } = photos;
    if (picture) {
      this.place = new Place(picture, d.place, Boolean(d.road));
      this.sky = this.place.dome;
      this.group.add(this.sky);
    } else {
      this.sky = dome(d.sky, 110);
      // Behind everything, however far the road runs.
      this.sky.renderOrder = -10;
      this.group.add(this.sky);
      for (const prop of d.props ?? []) PROPS[prop.type]?.(this.group, prop);
    }
    // Standing props close to the car step aside when the camera is behind them.
    this.standing = this.group.children.filter((o) => o !== this.sky
      && o.position.y > 0.2 && Math.hypot(o.position.x, o.position.z) < 24);

    if (baked) {
      this.target = this.pmrem.fromEquirectangular(baked);
      baked.dispose();
    } else {
      this.target = this.#panels(d);
    }
    this.scene.environment = this.target.texture;
    this.brightness = (d.environmentIntensity ?? 1) * (baked ? d.place.brightness ?? 1 : 1);
    this.scene.environmentIntensity = this.brightness;
    this.mirror = this.place ? d.place.mirror ?? 0 : d.floor.mirror ?? 0;
    this.renderer.toneMappingExposure = d.exposure ?? 1;

    this.sun.color.set(d.sun.color);
    this.sun.intensity = d.sun.intensity;
    this.fill.color.set(d.sky.top);
    this.fill.groundColor.set(d.floor.color);
    this.fill.intensity = d.ambient ?? 0.2;
    this.#floor(d, size, photos.soil);
    if (d.road) this.road = new Road(this.scene, d, photos.asphalt);
    if (this.place && d.road) {
      for (const root of [this.group, this.floorGroup, this.road.group]) {
        root.traverse((o) => [o.material].flat().filter(Boolean).forEach((m) => this.place.fade(m)));
      }
    }
    this.fit(size);
  }

  /** Light for a drawn studio, from its own panels. */
  #panels(d) {
    const light = new Scene();
    light.add(dome(d.sky, 40, d.sky.reflection ?? 1));
    for (const panel of d.panels ?? []) {
      const mesh = new Mesh(new PlaneGeometry(...panel.size), new MeshBasicMaterial({
        color: new Color(panel.color).multiplyScalar(panel.intensity),
        side: DoubleSide,
        toneMapped: false,
      }));
      mesh.position.set(...panel.position);
      mesh.lookAt(0, 0.6, 0);
      light.add(mesh);
    }
    const target = this.pmrem.fromScene(light, 0.015);
    light.traverse((o) => { o.geometry?.dispose(); o.material?.dispose?.(); });
    return target;
  }

  #floor(d, size, soil) {
    this.floor = null;
    if (this.place?.ground) {
      // The photo is the floor; only the car's shadow is added to it.
      const shadow = new Mesh(new CircleGeometry(9, 48),
        new ShadowMaterial({ color: '#000000', opacity: d.place.shadow ?? 0.42, depthWrite: false }));
      shadow.rotation.x = -Math.PI / 2;
      shadow.position.y = 0.002;
      shadow.receiveShadow = true;
      shadow.renderOrder = 1;
      this.floorGroup.add(this.place.ground, shadow);
      this.#contact(d, size);
      return;
    }
    const radius = d.floor.radius ?? 60;
    const tiled = soil && Object.entries(soil).filter(([, t]) => t).map(([name, texture]) => {
      texture.repeat.setScalar((radius * 2) / (d.ground.size ?? 4));
      return [name, texture];
    });
    const floor = new Mesh(
      new CircleGeometry(radius, 72),
      new MeshStandardMaterial({
        ...(tiled ? { ...Object.fromEntries(tiled), color: d.ground.tint ?? '#ffffff' } : {
          map: (() => {
            const map = grain(d.floor.color, d.floor.grain ?? 0.12, 5);
            map.wrapS = map.wrapT = RepeatWrapping;
            map.repeat.setScalar(radius * 0.9);
            map.anisotropy = 4;
            return map;
          })(),
        }),
        roughness: d.floor.roughness,
        metalness: d.floor.metalness ?? 0,
        transparent: true,
        opacity: 1 - (d.floor.mirror ?? 0),
      }),
    );
    floor.rotation.x = -Math.PI / 2;
    floor.receiveShadow = true;
    floor.name = 'floor';
    if (d.road) floor.position.y = -0.006;
    this.floor = floor;
    this.floorGroup.add(floor);

    if (d.platform) {
      const radius = Math.hypot(size.x, size.z) * 0.56;
      const platform = new Mesh(
        new CylinderGeometry(radius, radius + 0.05, 0.05, 96),
        new MeshStandardMaterial({
          color: d.platform.color,
          roughness: d.platform.roughness ?? 0.35,
          metalness: d.platform.metalness ?? 0.3,
          transparent: true,
          opacity: 1 - (d.floor.mirror ?? 0),
        }),
      );
      platform.position.y = -0.026;
      platform.receiveShadow = true;
      const ring = new Mesh(new TorusGeometry(radius + 0.03, 0.012, 8, 120),
        new MeshBasicMaterial({ color: d.platform.ring }));
      ring.rotation.x = Math.PI / 2;
      ring.position.y = 0.004;
      const inner = new Mesh(new RingGeometry(radius * 0.965, radius * 0.972, 120),
        new MeshBasicMaterial({ color: d.platform.ring, transparent: true, opacity: 0.35 }));
      inner.rotation.x = -Math.PI / 2;
      inner.position.y = 0.003;
      floor.position.y = -0.03;
      this.floorGroup.add(platform, ring, inner);
    }

    this.#contact(d, size);
  }

  /** The soft darkness right under the body. */
  #contact(d, size) {
    const contact = new Mesh(
      new PlaneGeometry(size.x * 1.5, size.z * 1.22),
      new MeshBasicMaterial({
        color: '#000000',
        transparent: true,
        depthWrite: false,
        opacity: d.contact ?? 0.75,
        alphaMap: canvasTexture(256, (ctx, s) => {
          ctx.fillStyle = '#000';
          ctx.fillRect(0, 0, s, s);
          // Drawn off-canvas: only its blurred shadow lands here. (Canvas
          // filters are missing in WKWebView.)
          ctx.shadowColor = '#fff';
          ctx.shadowBlur = s * 0.14;
          ctx.shadowOffsetX = s * 2;
          ctx.fillStyle = '#fff';
          ctx.fillRect(s * 0.23 - s * 2, s * 0.13, s * 0.54, s * 0.74);
        }),
      }),
    );
    contact.rotation.x = -Math.PI / 2;
    contact.position.y = 0.007;
    contact.name = 'contact';
    this.floorGroup.add(contact);
  }

  /** Moves the world back by the metres the car has travelled. */
  travel(metres, speed, effects) {
    if (!this.road) return;
    this.road.advance(metres, speed, effects);
    if (!this.floor) return;
    const { map, normalMap } = this.floor.material;
    const radius = this.definition.floor.radius ?? 60;
    map.offset.y = (map.offset.y - (metres * map.repeat.y) / (2 * radius)) % 1;
    normalMap?.offset.copy(map.offset);
  }

  clearView(camera) {
    this.place?.follow(camera);
    this.road?.place(camera.position);
    const length = Math.hypot(camera.position.x, camera.position.z) || 1;
    for (const object of this.standing ?? []) {
      const towards = (object.position.x * camera.position.x
        + object.position.z * camera.position.z) / length;
      object.visible = towards < 2;
    }
  }

  /** Shadow frustum tight around the car: sharper shadow for less memory. */
  fit(size) {
    const d = this.definition;
    const reach = Math.hypot(size.x, size.z) * 0.75 + 0.6;
    this.sun.position.set(...d.sun.direction).normalize().multiplyScalar(14);
    const camera = this.sun.shadow.camera;
    Object.assign(camera, {
      left: -reach, right: reach, top: reach, bottom: -reach, near: 2, far: 30,
    });
    camera.updateProjectionMatrix();
    this.sun.shadow.radius = d.sun.softness ?? 5;
    this.setShadowSize(this.shadowSize);
  }

  setShadowSize(size) {
    this.shadowSize = size;
    const shadow = this.sun.shadow;
    if (shadow.mapSize.x !== size) {
      shadow.mapSize.set(size, size);
      shadow.map?.dispose();
      shadow.map = null;
    }
  }

  dispose() {
    this.#clear();
    this.sun.shadow.map?.dispose();
    this.pmrem.dispose();
  }
}
