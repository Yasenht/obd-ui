import {
  BackSide, CircleGeometry, DataTexture, EquirectangularReflectionMapping, LinearFilter,
  Mesh, RepeatWrapping, RGBAFormat, ShaderMaterial, SphereGeometry, SRGBColorSpace, Texture, Vector3,
} from 'three';
import { HDRLoader } from 'three/examples/jsm/loaders/HDRLoader.js';

// A real place: one panoramic photo around the car, and a small high-range
// copy of it that lights the car and shows in its paint.

export async function loadTexture(files, name, { photo = true, repeat = false } = {}) {
  const blob = await files.get(name);
  if (!blob) return null;
  const url = URL.createObjectURL(blob);
  try {
    const image = new Image();
    // Not decode(): it can wait for ever while the page is hidden.
    await new Promise((resolve, reject) => {
      image.onload = resolve;
      image.onerror = reject;
      image.src = url;
    });
    const texture = new Texture(image);
    if (photo) texture.colorSpace = SRGBColorSpace;
    if (repeat) {
      texture.wrapS = texture.wrapT = RepeatWrapping;
      texture.anisotropy = 8;
    } else {
      // Always magnified: mipmaps would only cost memory and show a seam.
      texture.generateMipmaps = false;
      texture.minFilter = LinearFilter;
      texture.wrapS = RepeatWrapping;
    }
    texture.needsUpdate = true;
    return texture;
  } catch {
    return null;
  } finally {
    URL.revokeObjectURL(url);
  }
}

export async function loadLight(files, name) {
  const blob = await files.get(name);
  if (!blob) return null;
  try {
    const { data, width, height, type } = new HDRLoader().parse(await blob.arrayBuffer());
    const texture = new DataTexture(data, width, height, RGBAFormat, type);
    texture.minFilter = texture.magFilter = LinearFilter;
    texture.flipY = true;
    texture.mapping = EquirectangularReflectionMapping;
    texture.needsUpdate = true;
    return texture;
  } catch {
    return null;
  }
}

/** Where a direction lands in the picture. low..high: the degrees of height
 * the picture covers. */
const LOOKUP = /* glsl */`
  vec3 placeColor(sampler2D map, vec2 range, vec3 d) {
    float u = atan(d.z, d.x) * 0.15915494309 + 0.5;
    float v = (degrees(asin(clamp(d.y, -1.0, 1.0))) - range.x) / (range.y - range.x);
    return texture2D(map, vec2(u, clamp(v, 0.001, 0.999))).rgb;
  }`;

function photoMaterial(uniforms, extra = {}) {
  return new ShaderMaterial({
    uniforms,
    vertexShader: `varying vec3 vWorld; void main() {
      vec4 world = modelMatrix * vec4(position, 1.0);
      vWorld = world.xyz;
      gl_Position = projectionMatrix * viewMatrix * world; }`,
    fragmentShader: `varying vec3 vWorld;
      uniform sampler2D placeMap; uniform vec2 placeRange; uniform vec3 eye;
      uniform float solid; uniform float radius;
      ${LOOKUP}
      void main() {
        float a = solid;
        if (radius > 0.0) a *= 1.0 - smoothstep(radius * 0.6, radius, length(vWorld.xz));
        gl_FragColor = vec4(placeColor(placeMap, placeRange, normalize(vWorld - eye)), a);
        #include <colorspace_fragment>
      }`,
    toneMapped: false,
    depthWrite: false,
    ...extra,
  });
}

export class Place {
  /** [spec]: the "place" of an environment; [road]: the world moves. */
  constructor(picture, spec, road) {
    this.picture = picture;
    this.road = road;
    this.eye = new Vector3(0, spec.height ?? 1.7, 0);
    this.uniforms = {
      placeMap: { value: picture },
      placeRange: { value: { x: spec.low, y: spec.high } },
      eye: { value: this.eye },
    };
    const geometry = new SphereGeometry(spec.radius ?? 60, 96, 64);
    if (!road) this.#flatten(geometry, this.eye.y, spec.radius ?? 60);
    this.dome = new Mesh(geometry, photoMaterial(
      { ...this.uniforms, solid: { value: 1 }, radius: { value: 0 } },
      { side: BackSide, depthTest: false },
    ));
    this.dome.renderOrder = -10;
    this.dome.frustumCulled = false;
    if (road) return;
    this.dome.position.y = this.eye.y;
    // The same photo again close to the car, a little see-through: the car's
    // reflection is drawn under it.
    this.ground = new Mesh(new CircleGeometry(9, 64), photoMaterial(
      { ...this.uniforms, solid: { value: 1 - (spec.mirror ?? 0) }, radius: { value: 9 } },
      { transparent: true },
    ));
    this.ground.rotation.x = -Math.PI / 2;
    this.ground.position.y = -0.004;
  }

  /** Lays the lower half of the sphere flat on the floor, so the car stands
   * on the photographed ground instead of floating in front of it. */
  #flatten(geometry, height, radius) {
    const p = geometry.attributes.position;
    const v = new Vector3();
    const edge = -height * 1.5;
    for (let i = 0; i < p.count; i++) {
      v.fromBufferAttribute(p, i);
      if (v.y >= 0) continue;
      const f = v.y < edge ? -height / v.y : 1 - (v.y * v.y) / (3 * edge * edge);
      v.multiplyScalar(f);
      p.setXYZ(i, v.x, v.y, v.z);
    }
    geometry.computeBoundingSphere();
    this.radius = radius;
  }

  /** On the road the photo is infinitely far away. */
  follow(camera) {
    if (!this.road) return;
    this.dome.position.copy(camera.position);
    this.eye.copy(camera.position);
  }

  /** Distant objects dissolve into the photo behind them, not into a colour. */
  fade(material) {
    if (!material.fog || material.userData.placeFade) return;
    material.userData.placeFade = true;
    const { placeMap, placeRange } = this.uniforms;
    material.onBeforeCompile = (shader) => {
      Object.assign(shader.uniforms, { placeMap, placeRange });
      shader.vertexShader = shader.vertexShader
        .replace('#include <fog_pars_vertex>', '#include <fog_pars_vertex>\nvarying vec3 vPlaceWorld;')
        .replace('#include <fog_vertex>', `#include <fog_vertex>
          vec4 placeAt = vec4(transformed, 1.0);
          #ifdef USE_INSTANCING
            placeAt = instanceMatrix * placeAt;
          #endif
          vPlaceWorld = (modelMatrix * placeAt).xyz;`);
      shader.fragmentShader = shader.fragmentShader
        .replace('#include <fog_pars_fragment>', `#include <fog_pars_fragment>
          varying vec3 vPlaceWorld; uniform sampler2D placeMap; uniform vec2 placeRange; ${LOOKUP}`)
        .replace('#include <fog_fragment>', `
          #ifdef USE_FOG
            float placeFactor = smoothstep(fogNear, fogFar, vFogDepth);
            vec3 placeFar = placeColor(placeMap, placeRange, normalize(vPlaceWorld - cameraPosition));
            gl_FragColor.rgb = mix(gl_FragColor.rgb, linearToOutputTexel(vec4(placeFar, 1.0)).rgb, placeFactor);
          #endif`);
    };
    material.customProgramCacheKey = () => 'place-fade';
    material.needsUpdate = true;
  }

  dispose() {
    this.picture.dispose();
    for (const mesh of [this.dome, this.ground]) {
      mesh?.geometry.dispose();
      mesh?.material.dispose();
    }
  }
}

