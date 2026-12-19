import {
  BoxGeometry, CanvasTexture, CircleGeometry, Color, ConeGeometry, CylinderGeometry,
  DoubleSide, Fog, Group, IcosahedronGeometry, InstancedMesh, Matrix4, Mesh,
  MeshBasicMaterial, MeshStandardMaterial, PlaneGeometry, PointLight, Quaternion,
  RepeatWrapping, SRGBColorSpace, Vector3,
} from 'three';

// The road under a car that never leaves the centre of the view: the world
// moves backwards by the distance travelled. Nothing here knows about time,
// only about metres, so it cannot move unless the car does.

const LENGTH = 320;
const TILE = 12; // metres of road per texture repeat: 3 m dash, 9 m gap.
const GRAIN = 6; // metres of asphalt per photo.

function random(seed) {
  let s = seed;
  return () => {
    s = (s * 16807) % 2147483647;
    return s / 2147483647;
  };
}

function texture(width, height, draw) {
  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = height;
  draw(canvas.getContext('2d'), width, height);
  const map = new CanvasTexture(canvas);
  map.wrapS = map.wrapT = RepeatWrapping;
  map.colorSpace = SRGBColorSpace;
  map.anisotropy = 8;
  return map;
}

/** Road markings, with the asphalt under them unless a photo of it exists. */
function asphalt({ color, line, width, lanes, bare }) {
  return texture(512, 1024, (ctx, w, h) => {
    const next = random(9);
    if (!bare) {
      const base = new Color(color);
      const image = ctx.createImageData(w, h);
      for (let i = 0; i < w * h; i++) {
        const n = 0.82 + next() * 0.36;
        const at = [base.r, base.g, base.b].map((v) => Math.min(1, v * n) ** (1 / 2.2) * 255);
        image.data.set([at[0], at[1], at[2], 255], i * 4);
      }
      ctx.putImageData(image, 0, 0);
    }
    const metre = w / width;
    const mark = (x, from, to) => {
      ctx.fillStyle = line;
      ctx.globalAlpha = 0.9;
      ctx.fillRect(x - metre * 0.07, from, metre * 0.14, to - from);
      ctx.globalAlpha = 1;
    };
    mark(metre * 0.35, 0, h);
    mark(w - metre * 0.35, 0, h);
    for (let i = 1; i < lanes; i++) {
      mark(metre * 0.35 + ((w - metre * 0.7) * i) / lanes, 0, h * (3 / TILE));
    }
    if (bare) {
      // Worn paint: the asphalt shows through in specks.
      ctx.globalCompositeOperation = 'destination-out';
      for (let i = 0; i < 9000; i++) {
        ctx.globalAlpha = 0.25 + next() * 0.5;
        ctx.fillRect(next() * w, next() * h, 1 + next() * 2, 1 + next() * 4);
      }
    }
  });
}

/** Faint streaks that fade in with speed: motion blur of the surface only. */
function streaks() {
  return texture(256, 64, (ctx, w, h) => {
    const next = random(23);
    for (let i = 0; i < 90; i++) {
      ctx.fillStyle = `rgba(${next() < 0.5 ? '255,255,255' : '0,0,0'},${next() * 0.16})`;
      ctx.fillRect(next() * w, 0, 1 + next() * 2, h);
    }
  });
}

const standard = (color, more = {}) => new MeshStandardMaterial({ color, roughness: 0.85, ...more });
const at = (geometry, x, y, z) => geometry.translate(x, y, z);

// Each kind: parts in local metres, standing on the ground, facing the road.
const KINDS = {
  post: () => [
    [at(new BoxGeometry(0.1, 0.95, 0.06), 0, 0.47, 0), standard('#e9e9e6')],
    [at(new BoxGeometry(0.11, 0.14, 0.07), 0, 0.78, 0), new MeshBasicMaterial({ color: '#d8452e' })],
  ],
  rail: () => [
    [at(new BoxGeometry(0.06, 0.3, 4.02), 0, 0.62, 0), standard('#9aa1a7', { metalness: 0.6, roughness: 0.45 })],
    [at(new BoxGeometry(0.1, 0.75, 0.1), 0, 0.37, 0), standard('#7b8288')],
  ],
  lamp: ({ light = '#ffe2b0' }) => [
    [at(new CylinderGeometry(0.06, 0.1, 8, 8), 0, 4, 0), standard('#4a5058', { metalness: 0.5 })],
    [at(new BoxGeometry(2.2, 0.08, 0.12), -1, 7.95, 0), standard('#4a5058', { metalness: 0.5 })],
    [at(new BoxGeometry(0.75, 0.07, 0.26), -1.9, 7.88, 0), new MeshBasicMaterial({ color: light, toneMapped: false })],
  ],
  palm: () => {
    const leaves = [];
    for (let i = 0; i < 7; i++) {
      const leaf = new ConeGeometry(0.42, 3, 4, 1, true);
      leaf.scale(1, 1, 0.18);
      leaf.translate(0, 1.5, 0);
      leaf.rotateX(1.95);
      leaf.rotateY((i / 7) * Math.PI * 2);
      leaf.translate(0, 6.1, 0);
      leaves.push([leaf, standard('#3f6b3a', { side: DoubleSide })]);
    }
    return [[at(new CylinderGeometry(0.11, 0.2, 6.2, 7), 0, 3.1, 0), standard('#7d6348')], ...leaves];
  },
  pine: () => [
    [at(new CylinderGeometry(0.14, 0.2, 1.6, 6), 0, 0.8, 0), standard('#5a4433')],
    [at(new ConeGeometry(1.7, 3.2, 8), 0, 2.7, 0), standard('#2c4a36')],
    [at(new ConeGeometry(1.25, 2.8, 8), 0, 4.6, 0), standard('#33543d')],
    [at(new ConeGeometry(0.8, 2.2, 8), 0, 6.2, 0), standard('#3a5d44')],
  ],
  cactus: () => [
    [at(new CylinderGeometry(0.2, 0.24, 2.8, 8), 0, 1.4, 0), standard('#56744a')],
    [at(new CylinderGeometry(0.12, 0.12, 1.1, 8), 0.5, 1.75, 0), standard('#56744a')],
    [at(new BoxGeometry(0.5, 0.2, 0.2), 0.3, 1.3, 0), standard('#56744a')],
  ],
  rock: ({ color = '#9b7a55' }) => [
    [at(new IcosahedronGeometry(1, 1).scale(1.2, 0.75, 1), 0, 0.35, 0), standard(color, { flatShading: true })],
  ],
  tower: ({ color = '#0c101b', windows = ['#ffd58a', '#fff2cf', '#8fc7ff'] }) => {
    const next = random(31);
    const map = texture(128, 256, (ctx, w, h) => {
      ctx.fillStyle = color;
      ctx.fillRect(0, 0, w, h);
      for (let y = 6; y < h; y += 14) {
        for (let x = 6; x < w; x += 13) {
          if (next() < 0.5) continue;
          ctx.globalAlpha = 0.35 + next() * 0.65;
          ctx.fillStyle = windows[Math.floor(next() * windows.length)];
          ctx.fillRect(x, y, 7, 7);
        }
      }
    });
    return [[at(new BoxGeometry(9, 22, 9), 0, 11, 0), new MeshBasicMaterial({ map })]];
  },
};

export class Road {
  constructor(scene, definition, photo = null) {
    this.scene = scene;
    this.group = new Group();
    this.group.name = 'road';
    scene.add(this.group);
    const { road, fog } = definition;
    scene.fog = new Fog(fog.color, fog.near, fog.far);
    this.travel = 0;

    const width = road.width ?? 8.6;
    // The car drives in the lane on its right.
    const center = width / 2 - width / (2 * road.lanes);
    this.rolled = 0;
    const finish = { roughness: road.roughness ?? 0.85, metalness: road.metalness ?? 0 };
    const marks = asphalt({ ...road, width, bare: Boolean(photo) });
    marks.repeat.set(1, LENGTH / TILE);
    this.surface = new Mesh(new PlaneGeometry(width, LENGTH), new MeshStandardMaterial(
      photo ? { ...photo, color: road.tint ?? '#ffffff', ...finish } : { map: marks, ...finish },
    ));
    this.tiles = [[marks, TILE]];
    if (photo) {
      for (const map of Object.values(photo).filter(Boolean)) {
        map.repeat.set(width / GRAIN, LENGTH / GRAIN);
        this.tiles.push([map, GRAIN]);
      }
      const lines = new Mesh(new PlaneGeometry(width, LENGTH), new MeshStandardMaterial({
        map: marks, transparent: true, depthWrite: false, roughness: 0.6,
      }));
      lines.rotation.x = -Math.PI / 2;
      lines.position.set(center, 0.003, 0);
      lines.receiveShadow = true;
      this.group.add(lines);
    }
    this.surface.rotation.x = -Math.PI / 2;
    this.surface.position.set(center, 0.002, 0);
    this.surface.receiveShadow = true;
    this.group.add(this.surface);

    this.blur = new Mesh(
      new PlaneGeometry(width, LENGTH),
      new MeshBasicMaterial({ map: streaks(), transparent: true, opacity: 0, depthWrite: false }),
    );
    this.blur.material.map.repeat.set(3, 1);
    this.blur.rotation.x = -Math.PI / 2;
    this.blur.position.set(center, 0.004, 0);
    this.group.add(this.blur);

    if (definition.water) {
      const { color, side, from } = definition.water;
      const water = new Mesh(
        new PlaneGeometry(260, LENGTH),
        new MeshStandardMaterial({ color, roughness: 0.16, metalness: 0.4 }),
      );
      water.rotation.x = -Math.PI / 2;
      water.position.set(side * (from + 130), 0.001, 0);
      this.group.add(water);
    }

    this.sets = (definition.roadside ?? []).map((item, index) => this.#scatter(item, index, center, width));

    // Two lamps' light passes over the paint at night.
    const lamps = definition.roadside?.find((item) => item.kind === 'lamp' && item.glow);
    this.glow = lamps && {
      spacing: lamps.spacing,
      lights: [0, 1].map(() => {
        const light = new PointLight(lamps.light ?? '#ffe2b0', lamps.glow, 24, 1.6);
        this.group.add(light);
        return light;
      }),
      x: center + (lamps.side ?? 1) * (width / 2 + lamps.offset - 1.9),
    };
    this.place(new Vector3(0, 2, 12));
  }

  #scatter(item, index, center, width) {
    const next = random(101 + index * 37);
    const sides = item.side ? [item.side] : [-1, 1];
    const count = Math.floor(LENGTH / item.spacing);
    const items = [];
    for (const side of sides) {
      for (let i = 0; i < count; i++) {
        const jitter = item.jitter ?? 0;
        const size = 1 + (next() - 0.5) * 2 * (item.vary ?? 0);
        items.push({
          x: center + side * (width / 2 + item.offset + next() * jitter),
          z: i * item.spacing + (side > 0 ? item.spacing / 2 : 0) * (item.stagger ? 1 : 0)
            + (next() - 0.5) * jitter * 0.6,
          turn: side > 0 ? 0 : Math.PI,
          spin: item.jitter ? next() * Math.PI * 2 * (item.kind === 'tower' ? 0 : 1) : 0,
          size: size * (item.scale ?? 1),
          tall: (item.height ?? 1) * (item.kind === 'tower' ? 0.5 + next() : 1),
        });
      }
    }
    const meshes = KINDS[item.kind](item).map(([geometry, material]) => {
      const mesh = new InstancedMesh(geometry, material, items.length);
      mesh.frustumCulled = false;
      this.group.add(mesh);
      return mesh;
    });
    return { items, meshes, low: item.kind === 'post' || item.kind === 'rail' };
  }

  /** [metres] since the last frame; [speed] in m/s only sets the blur. */
  advance(metres, speed, effects) {
    this.travel = (this.travel + metres) % LENGTH;
    this.rolled = (this.rolled + metres) % TILE;
    for (const [map, length] of this.tiles) map.offset.y = -(this.rolled / length) % 1;
    this.blur.material.opacity = effects ? Math.min(0.42, Math.max(0, (speed - 6) / 45)) : 0;
  }

  place(eye) {
    const matrix = new Matrix4();
    const position = new Vector3();
    const rotation = new Quaternion();
    const scale = new Vector3();
    const up = new Vector3(0, 1, 0);
    const reach = Math.hypot(eye.x, eye.z) || 1;
    for (const { items, meshes, low } of this.sets) {
      items.forEach((item, i) => {
        const z = ((((item.z - this.travel) % LENGTH) + LENGTH) % LENGTH) - LENGTH / 2;
        // An object between the camera and the car would flash across it.
        const towards = (item.x * eye.x + z * eye.z) / reach;
        const aside = Math.abs(item.x * eye.z - z * eye.x) / reach;
        const blocks = !low && towards > 2 && towards < reach + 3 && aside < 5;
        position.set(item.x, 0, z);
        rotation.setFromAxisAngle(up, item.turn + item.spin);
        const s = blocks ? 0 : item.size;
        scale.set(s, s * item.tall, s);
        matrix.compose(position, rotation, scale);
        for (const mesh of meshes) mesh.setMatrixAt(i, matrix);
      });
      for (const mesh of meshes) mesh.instanceMatrix.needsUpdate = true;
    }
    if (this.glow) {
      const { spacing, lights, x } = this.glow;
      const phase = (((-this.travel) % spacing) + spacing) % spacing;
      lights[0].position.set(x, 7.6, phase);
      lights[1].position.set(x, 7.6, phase - spacing);
    }
  }

  dispose() {
    this.scene.fog = null;
    this.scene.remove(this.group);
    this.group.traverse((object) => {
      object.geometry?.dispose();
      object.dispose?.();
      for (const material of [object.material].flat().filter(Boolean)) {
        material.map?.dispose();
        material.normalMap?.dispose();
        material.dispose();
      }
    });
  }
}

/** Spokes turning faster than the screen refreshes look as if they run
 * backwards. A soft disc fades in over them, as the eye sees a fast wheel. */
export function wheelBlur(radius) {
  const map = texture(128, 128, (ctx, w) => {
    const c = w / 2;
    const gradient = ctx.createRadialGradient(c, c, 0, c, c, c);
    gradient.addColorStop(0, 'rgba(255,255,255,0.95)');
    gradient.addColorStop(0.16, 'rgba(255,255,255,0.8)');
    gradient.addColorStop(0.22, 'rgba(110,110,110,0.75)');
    gradient.addColorStop(0.6, 'rgba(150,150,150,0.8)');
    gradient.addColorStop(0.9, 'rgba(225,225,225,0.9)');
    gradient.addColorStop(1, 'rgba(255,255,255,0)');
    ctx.fillStyle = gradient;
    ctx.fillRect(0, 0, w, w);
  });
  const disc = new Mesh(
    new CircleGeometry(radius * 0.73, 40),
    new MeshStandardMaterial({ map, transparent: true, opacity: 0, roughness: 0.35, metalness: 0.7, depthWrite: false }),
  );
  disc.name = 'wheel_blur';
  return disc;
}
