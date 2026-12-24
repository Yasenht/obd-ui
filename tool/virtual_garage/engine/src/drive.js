import { Box3, Group, MathUtils, Vector3 } from 'three';
import { wheelBlur } from './road.js';

const { clamp } = MathUtils;

/** Turns the app's target speed into motion.
 *
 * Readings arrive every few seconds and the screen refreshes 60 times a
 * second. The speed moves in a straight line from where it is to the latest
 * reading over the time between readings: no jumps, and never faster or
 * longer than what the car reported.
 *
 * Wheel angle and road distance come only from that speed. Body tilt,
 * suspension and engine shake are decoration, and stop with "effects". */
export class Drive {
  constructor() {
    this.speed = 0;
    this.target = 0;
    this.rate = 0;
    this.effects = true;
    this.idle = 0;
    this.pitch = { at: 0, velocity: 0 };
    this.acceleration = 0;
    this.distance = 0;
    this.phase = 0;
    this.wheels = [];
  }

  setVehicle(root) {
    // Everything except the wheels hangs on one body, so it can lean while
    // the tyres stay on the road.
    const chassis = new Group();
    chassis.name = 'chassis';
    for (const child of [...root.children]) {
      if (!child.name.startsWith('wheel_')) chassis.add(child);
    }
    root.add(chassis);
    this.chassis = chassis;
    this.wheels = [];
    root.traverse((object) => {
      if (!/^spin(_\d+)?$/.test(object.name)) return;
      const hub = object.parent;
      const tire = new Box3().setFromObject(object).getSize(new Vector3());
      const radius = hub.userData.radius ?? tire.y / 2;
      const blur = wheelBlur(radius);
      blur.rotation.y = Math.PI / 2;
      blur.position.x = tire.x / 2 + 0.004;
      hub.add(blur);
      this.wheels.push({ spin: object, blur, radius, side: hub.name.includes('right') ? -1 : 1 });
    });
    // One-piece models (provider files made from a photo): the tyres are part
    // of the body, so leaning the body would push them into the road.
    this.rigid = this.wheels.length === 0;
  }

  clear() {
    this.wheels = [];
    this.chassis = null;
    this.rigid = false;
    this.speed = this.target = this.rate = 0;
    this.pitch = { at: 0, velocity: 0 };
  }

  /** speed in m/s, ramp in seconds, idle 0..1 (engine shake strength). */
  set({ speed = 0, ramp = 0, idle = 0, effects }) {
    this.target = clamp(speed, 0, 90);
    this.rate = ramp > 0 ? Math.abs(this.target - this.speed) / ramp : Infinity;
    this.idle = clamp(idle, 0, 1);
    if (effects !== undefined) this.effects = effects;
  }

  get active() {
    return this.speed > 0 || this.target > 0
      || (this.effects && this.idle > 0)
      || Math.abs(this.pitch.at) > 1e-5 || Math.abs(this.pitch.velocity) > 1e-5;
  }

  /** Returns the metres travelled in this frame. */
  update(dt) {
    const before = this.speed;
    const gap = this.target - this.speed;
    const step = this.rate * dt;
    this.speed = Math.abs(gap) <= step ? this.target : this.speed + Math.sign(gap) * step;
    // Trapezoid: the same distance the wheels really roll while speeding up.
    const metres = ((before + this.speed) / 2) * dt;
    this.distance += metres;
    this.phase += dt;

    const fast = this.effects ? clamp((this.speed - 5) / 9, 0, 0.92) : 0;
    for (const { spin, blur, radius, side } of this.wheels) {
      spin.rotation.x += (metres / radius) * side;
      blur.material.opacity = fast;
      blur.visible = fast > 0.01;
    }

    const real = dt > 0 ? (this.speed - before) / dt : 0;
    this.acceleration += (real - this.acceleration) * (1 - Math.exp(-dt * 5));
    const lean = this.effects && !this.rigid ? clamp(-this.acceleration * 0.0042, -0.03, 0.036) : 0;
    const spring = this.pitch;
    spring.velocity += ((lean - spring.at) * 52 - spring.velocity * 9.5) * dt;
    spring.at += spring.velocity * dt;
    if (!this.chassis) return metres;
    let lift = 0;
    let roll = 0;
    if (this.effects && !this.rigid) {
      // Suspension: follows the road travelled, not the clock.
      const d = this.distance;
      const load = clamp(this.speed / 25, 0, 1);
      lift += (Math.sin(d * 0.43) + Math.sin(d * 0.97 + 1.3) * 0.6 + Math.sin(d * 2.1) * 0.25) * 0.0042 * load;
      roll += (Math.sin(d * 0.31 + 0.7) + Math.sin(d * 0.73) * 0.5) * 0.0016 * load;
      if (this.speed === 0 && this.idle > 0) {
        const t = this.phase * Math.PI * 2;
        lift += Math.sin(t * 11) * 0.0007 * this.idle;
        roll += Math.sin(t * 8.3 + 0.8) * 0.0009 * this.idle;
      }
    }
    this.chassis.position.y = lift;
    this.chassis.rotation.set(spring.at, 0, roll);
    return metres;
  }
}
