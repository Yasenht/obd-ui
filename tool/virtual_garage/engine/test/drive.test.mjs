// The motion maths, without a screen: node --test
import assert from 'node:assert/strict';
import { test } from 'node:test';

const context = new Proxy({}, { get: (_, key) => (key === 'createRadialGradient' ? () => ({ addColorStop() {} })
  : key === 'createImageData' ? (w, h) => ({ data: new Uint8ClampedArray(w * h * 4) }) : () => {}), set: () => true });
globalThis.document = { createElement: () => ({ getContext: () => context }) };

const { Group, Mesh, CylinderGeometry, Scene, Vector3 } = await import('three');
const { Drive } = await import('../src/drive.js');
const { Road } = await import('../src/road.js');

const RADIUS = 0.33;
function car() {
  const root = new Group();
  const body = new Group();
  body.name = 'body';
  root.add(body);
  for (const name of ['wheel_front_left', 'wheel_front_right']) {
    const hub = new Group();
    hub.name = name;
    hub.userData.radius = RADIUS;
    const spin = new Group();
    spin.name = 'spin';
    spin.add(new Mesh(new CylinderGeometry(RADIUS, RADIUS, 0.2)));
    hub.add(spin);
    root.add(hub);
  }
  return root;
}
function drive() {
  const d = new Drive();
  d.setVehicle(car());
  return d;
}
const run = (d, seconds, dt = 1 / 60) => {
  let metres = 0;
  for (let i = 0; i < Math.round(seconds / dt); i++) metres += d.update(dt);
  return metres;
};

test('wheels turn exactly as far as the road moves', () => {
  const d = drive();
  d.set({ speed: 20, ramp: 2 });
  const metres = run(d, 6);
  const [left, right] = d.wheels;
  assert.ok(Math.abs(left.spin.rotation.x * RADIUS - metres) < 1e-6);
  // The right wheel is the left one turned round, so it turns the other way.
  assert.ok(Math.abs(right.spin.rotation.x * RADIUS + metres) < 1e-6);
  // 2 s from 0 to 20 (20 m) and 4 s at 20 (80 m).
  assert.ok(Math.abs(metres - 100) < 0.5, `${metres}`);
});

test('speed ramps between readings and never passes the reading', () => {
  const d = drive();
  let last = 0;
  for (const kmh of [10, 30, 55, 50, 20]) {
    const target = kmh / 3.6;
    d.set({ speed: target, ramp: 2 });
    const rising = target > last;
    for (let i = 0; i < 120; i++) {
      const before = d.speed;
      d.update(1 / 60);
      assert.ok(rising ? d.speed >= before && d.speed <= target + 1e-9
        : d.speed <= before && d.speed >= target - 1e-9);
    }
    assert.ok(Math.abs(d.speed - target) < 0.05, `${kmh}: ${d.speed}`);
    last = target;
  }
});

test('stopping stops the wheels, the road and the drawing', () => {
  const d = drive();
  d.set({ speed: 15, ramp: 1 });
  run(d, 3);
  d.set({ speed: 0, ramp: 0.9 });
  run(d, 5);
  assert.equal(d.speed, 0);
  const angle = d.wheels[0].spin.rotation.x;
  assert.equal(run(d, 2), 0);
  assert.equal(d.wheels[0].spin.rotation.x, angle);
  assert.equal(d.active, false);
});

test('the result does not depend on the frame rate', () => {
  const at = (dt) => {
    const d = drive();
    d.set({ speed: 12, ramp: 2 });
    return run(d, 5, dt);
  };
  assert.ok(Math.abs(at(1 / 60) - at(1 / 30)) < 0.3);
  assert.ok(Math.abs(at(1 / 60) - at(1 / 120)) < 0.3);
});

test('body leans back when speeding up, forward when braking, within limits', () => {
  const d = drive();
  d.set({ speed: 20, ramp: 2 });
  run(d, 1.5);
  assert.ok(d.chassis.rotation.x < -0.01);
  run(d, 4);
  d.set({ speed: 0, ramp: 0.6 });
  run(d, 0.5);
  assert.ok(d.chassis.rotation.x > 0.01 && d.chassis.rotation.x < 0.06);
  assert.equal(d.wheels[0].spin.parent.rotation.x, 0);
});

test('idle shakes the body only, and effects off removes all decoration', () => {
  const d = drive();
  d.set({ speed: 0, idle: 0.5 });
  let moved = 0;
  for (let i = 0; i < 60; i++) { d.update(1 / 60); moved = Math.max(moved, Math.abs(d.chassis.position.y)); }
  assert.ok(moved > 0.0001 && moved < 0.002);
  assert.equal(d.wheels[0].spin.rotation.x, 0);
  d.set({ speed: 20, ramp: 1, idle: 0, effects: false });
  run(d, 1);
  assert.equal(d.chassis.position.y, 0);
  assert.ok(Math.abs(d.chassis.rotation.x) < 1e-6);
  assert.equal(d.wheels[0].blur.visible, false);
  assert.ok(d.wheels[0].spin.rotation.x > 0);
});

test('roadside objects pass by the distance travelled and come back round', () => {
  const road = new Road(new Scene(), {
    road: { color: '#333333', line: '#ffffff', lanes: 2 },
    fog: { color: '#cccccc', near: 50, far: 150 },
    roadside: [{ kind: 'post', spacing: 20, offset: 1 }],
  });
  const eye = new Vector3(0, 3, 12);
  const z = () => {
    road.place(eye);
    return road.sets[0].meshes[0].instanceMatrix.array[14];
  };
  const start = z();
  road.advance(5, 10, true);
  assert.ok(Math.abs(start - z() - 5) < 1e-3 || Math.abs(z() - start - 315) < 1e-3);
  road.advance(315, 10, true);
  assert.ok(Math.abs(z() - start) < 1e-3);
  road.dispose();
});

test('a one-piece model stays level: no lean or bounce pushes its tyres into the road', () => {
  const root = new Group();
  const body = new Mesh(new CylinderGeometry(1, 1, 1));
  body.name = 'geometry_0';
  root.add(body);
  const d = new Drive();
  d.setVehicle(root);
  assert.equal(d.rigid, true);
  d.set({ speed: 25, ramp: 2 });
  const metres = run(d, 4);
  assert.ok(metres > 40, 'the road still moves at the car\'s speed');
  d.set({ speed: 0, ramp: 1 });
  run(d, 0.5);
  assert.equal(d.chassis.position.y, 0);
  assert.equal(d.chassis.rotation.x, 0);
  assert.equal(d.chassis.rotation.z, 0);
});

test('a model with wheels still leans when braking', () => {
  const d = drive();
  assert.equal(d.rigid, false);
  d.set({ speed: 20, ramp: 0.5 });
  run(d, 2);
  d.set({ speed: 0, ramp: 1 });
  run(d, 0.4);
  assert.notEqual(d.chassis.rotation.x, 0);
});

test('provider models get paint-like shading without touching their texture', async () => {
  const { MeshStandardMaterial, BufferGeometry, Float32BufferAttribute, Texture } = await import('three');
  const { normalizeProviderModel } = await import('../src/materials.js');
  const geometry = new BufferGeometry();
  geometry.setAttribute('position', new Float32BufferAttribute([0, 0, 0, 1, 0, 0, 0, 1, 0], 3));
  const map = new Texture();
  const material = new MeshStandardMaterial({ map, metalness: 1, roughness: 1, flatShading: true });
  const root = new Group();
  root.add(new Mesh(geometry, material));
  normalizeProviderModel(root);
  assert.ok(geometry.attributes.normal, 'normals computed');
  assert.ok(material.metalness <= 0.08);
  assert.ok(material.roughness <= 0.62);
  assert.equal(material.flatShading, false);
  assert.equal(material.map, map, 'the texture (and any watermark in it) is untouched');
});
