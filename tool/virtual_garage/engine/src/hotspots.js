import { Vector3 } from 'three';

/** Health markers. Real HTML buttons, so they keep their size, can be focused
 * and are read by screen readers. Colour always comes with a shape and text. */
export class Hotspots {
  constructor(layer, onSelect) {
    this.layer = layer;
    this.onSelect = onSelect;
    this.items = [];
  }

  set(list, root) {
    this.clear();
    for (const { id, label, color, symbol, selected } of list) {
      const node = root.getObjectByName(`hotspot_${id}`);
      if (!node) continue;
      const button = document.createElement('button');
      button.className = 'spot';
      button.style.setProperty('--tone', color);
      button.setAttribute('aria-label', label);
      if (selected) button.setAttribute('aria-pressed', 'true');
      const mark = document.createElement('span');
      mark.textContent = symbol;
      button.append(mark);
      button.addEventListener('click', () => this.onSelect(id));
      this.layer.append(button);
      this.items.push({ id, node, button, position: new Vector3() });
    }
  }

  clear() {
    for (const { button } of this.items) button.remove();
    this.items = [];
  }

  update(camera, width, height, center, visible) {
    for (const item of this.items) {
      const p = item.node.getWorldPosition(item.position);
      const outward = p.clone().sub(center).setY(0);
      const toCamera = camera.position.clone().sub(center).setY(0);
      // Behind the car: hidden, not drawn through the body. Markers near the
      // middle (the engine) have no side and stay visible.
      const facing = outward.length() < 0.35 ? 1
        : outward.normalize().dot(toCamera.normalize());
      const show = visible && (facing > -0.25 || camera.position.y > p.y + 2.4);
      const q = p.clone().project(camera);
      const on = show && q.z < 1 && Math.abs(q.x) < 1 && Math.abs(q.y) < 1;
      item.button.style.display = on ? '' : 'none';
      if (on) {
        item.button.style.transform = `translate(${((q.x + 1) / 2) * width}px, ${((1 - q.y) / 2) * height}px) translate(-50%, -50%)`;
      }
    }
  }
}
