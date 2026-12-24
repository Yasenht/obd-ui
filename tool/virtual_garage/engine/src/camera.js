import { MathUtils, PerspectiveCamera, Vector3 } from 'three';

const { clamp, degToRad } = MathUtils;
const TAU = Math.PI * 2;

// theta: 0 = front of the car (+Z), positive turns towards its left side (+X).
const VIEWS = {
  front_three_quarter: { theta: 0.74, phi: 1.41, zoom: 1 },
  rear_three_quarter: { theta: Math.PI - 0.74, phi: 1.38, zoom: 1 },
  front: { theta: 0, phi: 1.42, zoom: 0.86 },
  rear: { theta: Math.PI, phi: 1.42, zoom: 0.86 },
  left: { theta: Math.PI / 2, phi: 1.46, zoom: 1.02 },
  right: { theta: -Math.PI / 2, phi: 1.46, zoom: 1.02 },
  top: { theta: 0.001, phi: 0.12, zoom: 1.12 },
  // Driving. pan is a fraction of the car's size; the car stays in view.
  chase: { theta: Math.PI, phi: 1.44, zoom: 0.78, pan: [0, 0.42, 0.1] },
  wheel: { theta: 0.95, phi: 1.46, zoom: 0.36, pan: [0.42, -0.24, 0.3] },
  // Close to the road, looking slightly up at the front corner. The camera
  // height is clamped above the floor in #place, so it never goes under it.
  low: { theta: 0.62, phi: 1.5, zoom: 0.82, pan: [0, -0.2, 0] },
};

// Cinematic: slow shots, one after another, always moving the same way round.
const SHOTS = [
  { theta: 2.45, phi: 1.36, zoom: 0.84, pan: [0, 0, 0] },
  { theta: 1.5, phi: 1.45, zoom: 0.78, pan: [0, -0.04, 0] },
  { theta: 0.62, phi: 1.44, zoom: 0.8, pan: [0, 0, 0.06] },
  { theta: 0.95, phi: 1.47, zoom: 0.4, pan: [0.4, -0.22, 0.3] },
  { theta: -0.72, phi: 1.3, zoom: 0.98, pan: [0, 0, 0] },
  { theta: -2.3, phi: 1.38, zoom: 0.82, pan: [0, 0, 0] },
];
const SHOT_SECONDS = 8;

export const VIEW_IDS = Object.keys(VIEWS);

const ease = (t) => 1 - (1 - t) ** 4;
const glide = (t) => t * t * t * (t * (t * 6 - 15) + 10);

/** Orbit camera with inertia, limits and animated moves, plus a seated view
 * inside the cabin. It never passes through the body or leaves the stage. */
export class GarageCamera {
  constructor(element, onChange) {
    this.camera = new PerspectiveCamera(32, 1, 0.06, 300);
    this.element = element;
    this.onChange = onChange;
    this.theta = VIEWS.front_three_quarter.theta;
    this.phi = VIEWS.front_three_quarter.phi;
    this.zoom = 1;
    this.pan = new Vector3();
    this.velocity = { theta: 0, phi: 0 };
    this.size = new Vector3(1.9, 1.5, 4.7);
    this.seat = null;
    this.look = { yaw: 0, pitch: 0 };
    this.inside = false;
    this.free = false;
    this.autoRotate = false;
    this.reducedMotion = false;
    this.enabled = true;
    this.move = null;
    this.inset = { now: 0, target: 0 };
    this.shot = null;
    // 0..1 from the real speed: the lens opens a little on the open road.
    // Decoration only; main.js keeps it 0 when effects or motion are off.
    this.rush = 0;
    this.rushTarget = 0;
    this.pointers = new Map();
    this.#listen();
  }

  #listen() {
    const el = this.element;
    el.addEventListener('pointerdown', (e) => {
      if (!this.enabled) return;
      el.setPointerCapture?.(e.pointerId);
      this.pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
      this.move = null;
      // A finger on the screen takes over from the director.
      if (this.shot) { this.shot = null; this.resumeIn = 12; }
      this.velocity.theta = this.velocity.phi = 0;
      this.dragging = true;
      this.travel = 0;
    });
    el.addEventListener('pointermove', (e) => {
      const last = this.pointers.get(e.pointerId);
      if (!last || !this.enabled) return;
      const dx = e.clientX - last.x;
      const dy = e.clientY - last.y;
      if (this.pointers.size === 1) {
        this.travel += Math.abs(dx) + Math.abs(dy);
        this.#rotate(dx, dy);
      } else if (this.pointers.size === 2 && !this.inside) {
        const other = [...this.pointers].find(([id]) => id !== e.pointerId)[1];
        const before = Math.hypot(last.x - other.x, last.y - other.y);
        const after = Math.hypot(e.clientX - other.x, e.clientY - other.y);
        if (before > 8) this.#zoomBy(after / before);
        this.#panBy(dx / 2, dy / 2);
      }
      last.x = e.clientX;
      last.y = e.clientY;
      this.onChange();
    });
    const end = (e) => {
      if (!this.pointers.delete(e.pointerId)) return;
      if (!this.pointers.size) {
        this.dragging = false;
        if (this.reducedMotion) this.velocity.theta = this.velocity.phi = 0;
      }
      this.onChange();
    };
    el.addEventListener('pointerup', end);
    el.addEventListener('pointercancel', end);
    el.addEventListener('wheel', (e) => {
      e.preventDefault();
      if (!this.enabled || this.inside) return;
      this.#zoomBy(Math.exp(-e.deltaY * 0.0012));
      this.onChange();
    }, { passive: false });
  }

  #rotate(dx, dy) {
    const unit = Math.PI / Math.max(240, Math.min(this.width, this.height));
    if (this.inside) {
      this.look.yaw = clamp(this.look.yaw + dx * unit * 0.9, -2.7, 2.7);
      this.look.pitch = clamp(this.look.pitch + dy * unit * 0.7, -0.75, 0.6);
      return;
    }
    const dTheta = -dx * unit;
    const dPhi = -dy * unit * 0.8;
    this.theta += dTheta;
    this.phi = this.#limitPhi(this.phi + dPhi);
    this.velocity.theta = dTheta;
    this.velocity.phi = dPhi;
  }

  #limitPhi(phi) {
    return clamp(phi, this.free ? 0.03 : 0.12, this.free ? 1.56 : 1.5);
  }

  #zoomBy(factor) {
    this.zoom = clamp(this.zoom / factor, this.free ? 0.42 : 0.5, 1.5);
  }

  #panBy(dx, dy) {
    const distance = this.distance;
    const unit = (2 * distance * Math.tan(degToRad(this.camera.fov / 2))) / this.height;
    const right = new Vector3().setFromMatrixColumn(this.camera.matrix, 0);
    this.pan.addScaledVector(right, -dx * unit);
    this.pan.y += dy * unit;
    const s = this.size;
    this.pan.set(
      clamp(this.pan.x, -s.x * 0.4, s.x * 0.4),
      clamp(this.pan.y, -s.y * 0.35, s.y * 0.45),
      clamp(this.pan.z, -s.z * 0.35, s.z * 0.35),
    );
  }

  setModel(size, seat) {
    this.size.copy(size);
    this.seat = seat;
    if (this.inside && !seat) this.inside = false;
  }

  resize(width, height) {
    this.width = width;
    this.height = height;
    this.camera.aspect = width / height;
    this.camera.updateProjectionMatrix();
  }

  /** Distance that fits the whole car at any angle for the current aspect. */
  get distance() {
    const half = Math.tan(degToRad(this.camera.fov / 2));
    const s = this.size;
    const reach = Math.hypot(s.x, s.z) * 0.5;
    const horizontal = (reach * 0.94) / (half * this.camera.aspect);
    const vertical = (s.y * 0.95) / half;
    return (Math.max(horizontal, vertical) + s.x * 0.5) * this.zoom;
  }

  /** Part of the height covered from below: the car moves up to stay centred
   * in what is left. */
  setInset(pixels) {
    this.inset.target = clamp(pixels, 0, this.height * 0.6);
    if (this.reducedMotion) this.inset.now = this.inset.target;
    this.onChange();
  }

  #offset(dt) {
    const inset = this.inset;
    const gap = inset.target - inset.now;
    inset.now = Math.abs(gap) < 0.5 ? inset.target : inset.now + gap * (1 - Math.exp(-dt * 11));
    if (inset.now === 0) this.camera.clearViewOffset();
    else this.camera.setViewOffset(this.width, this.height, 0, inset.now / 2, this.width, this.height);
  }

  get isMoving() {
    return Boolean(this.move) || Boolean(this.shot) || this.inset.now !== this.inset.target || this.autoRotate || this.dragging
      || Math.abs(this.velocity.theta) > 1e-4 || Math.abs(this.velocity.phi) > 1e-4
      || this.rush !== this.rushTarget;
  }

  goTo(view) {
    const target = VIEWS[view];
    if (!target) return;
    this.inside = false;
    this.shot = null;
    this.resumeIn = 0;
    this.#animate(this.#framed(target), view === 'chase' || view === 'wheel' ? 1.6 : 0.85);
  }

  #framed({ pan = [0, 0, 0], ...view }) {
    const s = this.size;
    return { ...view, pan: new Vector3(pan[0] * s.x, pan[1] * s.y, pan[2] * s.z) };
  }

  setCinematic(on) {
    this.resumeIn = 0;
    if (!on || this.reducedMotion) {
      this.shot = null;
      return;
    }
    this.inside = false;
    this.autoRotate = false;
    this.shot = { index: -1, left: 0 };
    this.onChange();
  }

  #direct(dt) {
    const shot = this.shot;
    shot.left -= dt;
    if (shot.left <= 0) {
      shot.index = (shot.index + 1) % SHOTS.length;
      shot.left = SHOT_SECONDS;
      this.#animate(this.#framed(SHOTS[shot.index]), 3.4, glide);
    } else if (!this.move) {
      this.theta -= dt * 0.035;
    }
  }

  reset() {
    this.autoRotate = false;
    this.goTo('front_three_quarter');
  }

  enter() {
    if (!this.seat) return false;
    this.inside = true;
    this.move = null;
    this.look = { yaw: 0, pitch: -0.06 };
    this.onChange();
    return true;
  }

  #animate(target, seconds = 0.85, curve = ease) {
    const from = { theta: this.theta, phi: this.phi, zoom: this.zoom, pan: this.pan.clone() };
    // The shortest way round, never several full turns back.
    const turn = ((((target.theta - from.theta + Math.PI) % TAU) + TAU) % TAU) - Math.PI;
    this.velocity.theta = this.velocity.phi = 0;
    this.move = { from, target, turn, time: 0, duration: this.reducedMotion ? 0 : seconds, curve };
    this.onChange();
  }

  update(dt) {
    if (this.resumeIn > 0 && !this.dragging) {
      this.resumeIn -= dt;
      if (this.resumeIn <= 0) this.setCinematic(true);
    }
    if (this.shot) this.#direct(dt);
    if (this.move) {
      const m = this.move;
      m.time += dt;
      const k = m.duration ? m.curve(Math.min(1, m.time / m.duration)) : 1;
      this.theta = m.from.theta + m.turn * k;
      this.phi = m.from.phi + (m.target.phi - m.from.phi) * k;
      this.zoom = m.from.zoom + (m.target.zoom - m.from.zoom) * k;
      this.pan.lerpVectors(m.from.pan, m.target.pan, k);
      if (k >= 1) this.move = null;
    } else if (!this.dragging) {
      const decay = Math.exp(-dt * 4.2);
      this.theta += this.velocity.theta;
      this.phi = this.#limitPhi(this.phi + this.velocity.phi);
      this.velocity.theta *= decay;
      this.velocity.phi *= decay;
      if (this.autoRotate && !this.inside) this.theta += dt * 0.28;
    }
    // Eased, so a jump in speed never snaps the lens.
    const gap = this.rushTarget - this.rush;
    this.rush = Math.abs(gap) < 1e-3 || this.reducedMotion
      ? this.rushTarget : this.rush + gap * (1 - Math.exp(-dt * 1.5));
    this.#offset(dt);
    this.#place();
  }

  #place() {
    const camera = this.camera;
    if (this.inside) {
      camera.position.copy(this.seat);
      const { yaw, pitch } = this.look;
      const fov = this.camera.aspect < 1 ? 78 : 62;
      if (camera.fov !== fov) { camera.fov = fov; camera.updateProjectionMatrix(); }
      camera.lookAt(
        this.seat.x + Math.sin(yaw) * Math.cos(pitch),
        this.seat.y + Math.sin(pitch),
        this.seat.z + Math.cos(yaw) * Math.cos(pitch),
      );
      return;
    }
    // A tall, narrow view needs a wider lens, or the place behind the car
    // would shrink to a strip.
    const fov = (camera.aspect < 0.7 ? 42 : 32) + 4 * this.rush;
    if (Math.abs(camera.fov - fov) > 1e-3) { camera.fov = fov; camera.updateProjectionMatrix(); }
    const d = this.distance;
    const target = new Vector3(0, this.size.y * 0.43, 0).add(this.pan);
    camera.position.set(
      target.x + d * Math.sin(this.phi) * Math.sin(this.theta),
      Math.max(0.12, target.y + d * Math.cos(this.phi)),
      target.z + d * Math.sin(this.phi) * Math.cos(this.theta),
    );
    camera.lookAt(target);
  }
}
