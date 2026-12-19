// Model capability detection: reads what a loaded glTF really contains.
// A feature that is not in the file is not reported, so the app hides it.

const PARTS = [
  'door_front_left', 'door_front_right', 'door_rear_left', 'door_rear_right',
  'hood', 'trunk', 'tailgate', 'sunroof',
];

const MATERIAL_SLOTS = [
  'paint', 'glass', 'rim', 'seat', 'interior', 'headlight', 'taillight',
  'turn_left', 'turn_right',
];

/** slot -> [material], using the optional mapping from the library metadata. */
export function mapMaterials(root, mapping = {}) {
  const slots = {};
  const names = {};
  for (const slot of MATERIAL_SLOTS) {
    for (const name of mapping[slot] ?? [slot]) names[name] = slot;
  }
  root.traverse((object) => {
    if (!object.isMesh) return;
    for (const material of [object.material].flat()) {
      const slot = names[material.name];
      if (!slot) continue;
      const list = (slots[slot] ??= []);
      if (!list.includes(material)) list.push(material);
    }
  });
  return slots;
}

export function detectCapabilities(gltf, slots) {
  const root = gltf.scene;
  const node = (name) => root.getObjectByName(name);
  const clips = new Set(gltf.animations.map((clip) => clip.name));
  const wheels = ['front_left', 'front_right', 'rear_left', 'rear_right']
    .map((name) => node(`wheel_${name}`)).filter(Boolean);
  let designs = 0;
  while (node(`rim_design_${designs + 1}`)) designs++;
  const hotspots = [];
  root.traverse((object) => {
    if (object.name.startsWith('hotspot_')) {
      hotspots.push(object.name.slice('hotspot_'.length).replace(/_\d+$/, ''));
    }
  });
  return {
    parts: PARTS.filter((name) => node(name) && clips.has(`${name}_open`)),
    paint: Boolean(slots.paint),
    glass: Boolean(slots.glass),
    rimColor: Boolean(slots.rim),
    rimDesigns: designs,
    wheelSize: designs > 0 && wheels.length === 4,
    seat: Boolean(slots.seat),
    interiorColor: Boolean(slots.interior),
    interiorView: Boolean(node('camera_driver') && node('interior')),
    headlights: Boolean(slots.headlight),
    taillights: Boolean(slots.taillight),
    turnSignals: Boolean(slots.turn_left && slots.turn_right),
    wheelSpin: wheels.length === 4 && Boolean(node('spin')),
    steering: Boolean(node('steering_wheel')),
    hotspots: [...new Set(hotspots)],
  };
}
