#version 460 core
// مشهد الترحيب كله في تمريرة واحدة.
//
// المدخل هو الفيلم كاملاً: أربع خانات (المصابيح مطفأة، مضاءة / خطوط الهيكل،
// الأجزاء). يُرسم الفيديو مرة واحدة في الإطار: على أندرويد كل رسم إضافي له
// يسحب صورة أخرى من المشغّل، فتضيع صور ويتقطع الفيلم.
//
// يقابله WelcomeFilmView._layers لمحرك رسم بلا Impeller: أي تغيير هنا يلزمه
// مثله هناك (welcome_film_shader_test يقارنهما).
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;    // يضعه المحرك: مقاس الصورة بالبكسل
uniform vec2 uCover;   // حصة الشاشة من عرض الخانة وارتفاعها
uniform vec2 uHalf;    // نصف بكسل داخل الخانة: لا تختلط بجارتها
uniform float uLamps;
uniform float uInside;
uniform float uLine;
uniform float uTail;
uniform vec3 uBody;
uniform vec3 uPart;

uniform sampler2D uFilm;

out vec4 fragColor;

vec3 panel(vec2 at, vec2 corner) {
  vec2 uv = (clamp(at, uHalf, 1.0 - uHalf) + corner) * 0.5;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(uFilm, uv).rgb;
}

float ink(float grey) { return clamp(1.06 * grey - 8.0 / 255.0, 0.0, 1.0); }

void main() {
  vec2 screen = FlutterFragCoord().xy / uSize;
  vec2 at = vec2(0.5 + (screen.x - 0.5) * uCover.x, screen.y * uCover.y);
  // أسفل الخانة يغطيه التظليل كاملاً.
  if (at.y >= 1.0) {
    fragColor = vec4(0.0, 0.0, 0.0, 1.0);
    return;
  }

  float shown = 0.0;
  if (screen.x >= uLine && screen.x <= uLine + uTail) {
    float t = (screen.x - uLine) / uTail;
    float fade = uTail > 2.0 ? 1.0 : 1.0 - clamp((t - 0.42) / 0.58, 0.0, 1.0);
    shown = 0.93 * fade * uInside;
  }

  vec3 color = panel(at, vec2(0.0, 0.0));
  if (uLamps > 0.0) {
    color = mix(color, panel(at, vec2(1.0, 0.0)), uLamps);
  }
  if (shown > 0.0) {
    vec3 parts = uBody * ink(panel(at, vec2(0.0, 1.0)).r);
    parts = mix(parts, uPart, ink(panel(at, vec2(1.0, 1.0)).r));
    color = mix(color, parts, shown);
  }
  fragColor = vec4(color, 1.0);
}
