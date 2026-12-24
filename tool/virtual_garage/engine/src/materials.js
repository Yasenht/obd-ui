import { Color, DoubleSide, FrontSide, MeshPhysicalMaterial } from 'three';

// Real-time customization: values change on the existing materials, the model
// is never reloaded.

const PAINT_FINISHES = {
  gloss: { metalness: 0, roughness: 0.38, clearcoat: 1, clearcoatRoughness: 0.03 },
  metallic: { metalness: 0.62, roughness: 0.4, clearcoat: 1, clearcoatRoughness: 0.03 },
  pearl: {
    metalness: 0.32, roughness: 0.34, clearcoat: 1, clearcoatRoughness: 0.02,
    iridescence: 0.85, iridescenceIOR: 1.55,
  },
  satin: { metalness: 0.34, roughness: 0.5, clearcoat: 0.3, clearcoatRoughness: 0.45 },
  matte: { metalness: 0.05, roughness: 0.86, clearcoat: 0, clearcoatRoughness: 1 },
};

const RIM_FINISHES = {
  gloss: { metalness: 0.35, roughness: 0.22, clearcoat: 1 },
  brushed: { metalness: 1, roughness: 0.42, clearcoat: 0 },
  chrome: { metalness: 1, roughness: 0.07, clearcoat: 0 },
  matte: { metalness: 0.25, roughness: 0.75, clearcoat: 0 },
};

const SEAT_MATERIALS = {
  leather: { roughness: 0.46, sheen: 0 },
  fabric: { roughness: 0.95, sheen: 0.35 },
  suede: { roughness: 1, sheen: 1 },
};

export const PAINT_FINISH_IDS = Object.keys(PAINT_FINISHES);

/** glTF gives MeshStandardMaterial when no extension is used; paint, rims and
 * seats need the physical model. */
export function upgradeMaterials(root, slots) {
  const replaced = new Map();
  for (const slot of ['paint', 'rim', 'seat', 'glass']) {
    slots[slot] = slots[slot]?.map((material) => {
      if (material.isMeshPhysicalMaterial) return material;
      const physical = new MeshPhysicalMaterial({
        name: material.name,
        color: material.color,
        map: material.map,
        normalMap: material.normalMap,
        metalness: material.metalness,
        roughness: material.roughness,
        transparent: material.transparent,
        opacity: material.opacity,
        side: material.side,
      });
      replaced.set(material, physical);
      return physical;
    });
    if (!slots[slot]) delete slots[slot];
  }
  if (!replaced.size) return;
  root.traverse((object) => {
    if (!object.isMesh) return;
    const swap = (material) => replaced.get(material) ?? material;
    object.material = Array.isArray(object.material)
      ? object.material.map(swap) : swap(object.material);
  });
  for (const material of replaced.keys()) material.dispose();
}

const each = (slots, slot, change) => {
  for (const material of slots[slot] ?? []) change(material);
};

/** Compressed models keep their real size in the node's own scale. */
function resize(object, factor) {
  const base = (object.userData.baseScale ??= object.scale.clone());
  object.scale.set(base.x, base.y * factor, base.z * factor);
}

export function applyCustomization(root, slots, look) {
  const { paint, wheels, glass, interior } = look;
  if (paint) {
    each(slots, 'paint', (m) => {
      const finish = PAINT_FINISHES[paint.finish] ?? PAINT_FINISHES.gloss;
      m.color.set(paint.color);
      m.iridescence = 0;
      Object.assign(m, finish);
      m.needsUpdate = true;
    });
  }
  if (wheels) {
    each(slots, 'rim', (m) => {
      m.color.set(wheels.color);
      Object.assign(m, RIM_FINISHES[wheels.finish] ?? RIM_FINISHES.gloss);
      m.needsUpdate = true;
    });
    root.traverse((object) => {
      const match = /^rim_design_(\d+)/.exec(object.name);
      if (match) {
        object.visible = Number(match[1]) === (wheels.design ?? 1);
        resize(object, wheels.scale ?? 1);
      } else if (object.name.startsWith('brake')) {
        resize(object, wheels.scale ?? 1);
      }
    });
  }
  if (glass) {
    each(slots, 'glass', (m) => {
      m.color.set(glass.color ?? '#0a0c0e');
      m.transparent = true;
      m.opacity = glass.opacity;
      m.roughness = 0.03;
      m.metalness = 0;
      m.side = FrontSide;
      m.depthWrite = false;
    });
  }
  if (interior) {
    each(slots, 'interior', (m) => { m.color.set(interior.color); });
    each(slots, 'seat', (m) => {
      const kind = SEAT_MATERIALS[interior.seatMaterial] ?? SEAT_MATERIALS.leather;
      m.color.set(interior.seatColor);
      m.roughness = kind.roughness;
      m.sheen = kind.sheen;
      m.sheenColor = new Color(interior.seatColor).lerp(new Color('#ffffff'), 0.35);
      m.sheenRoughness = 0.6;
      m.needsUpdate = true;
    });
  }
}

/** Lamps: emission on the model's own lamp materials. */
export function applyLamps(slots, lamps, blinkOn) {
  const lit = (slot, on, color, intensity) => each(slots, slot, (m) => {
    m.emissive.set(on ? color : '#000000');
    m.emissiveIntensity = on ? intensity : 1;
    m.side = DoubleSide;
  });
  lit('headlight', lamps.head, '#f3f7ff', 3.2);
  lit('taillight', lamps.tail || lamps.head, '#ff0a06', lamps.tail ? 1.5 : 0.6);
  lit('turn_left', blinkOn && (lamps.left || lamps.hazard), '#ff6a00', 2.2);
  lit('turn_right', blinkOn && (lamps.right || lamps.hazard), '#ff6a00', 2.2);
}

/** Provider models (one mesh, one unnamed material, colour photo baked in).
 * glTF's default metalness is 1, which turns a painted car almost black
 * under image lighting, and files without normals render faceted. Only
 * shading values change: the texture, and any watermark in it, stay as they
 * are. */
export function normalizeProviderModel(root) {
  root.traverse((object) => {
    if (!object.isMesh) return;
    const geometry = object.geometry;
    if (!geometry.attributes.normal) geometry.computeVertexNormals();
    for (const material of [object.material].flat()) {
      if (!material?.isMeshStandardMaterial) continue;
      if (!material.metalnessMap) material.metalness = Math.min(material.metalness, 0.08);
      if (!material.roughnessMap) material.roughness = Math.min(material.roughness, 0.62);
      material.flatShading = false;
      material.envMapIntensity = 0.85;
      material.needsUpdate = true;
    }
  });
}
