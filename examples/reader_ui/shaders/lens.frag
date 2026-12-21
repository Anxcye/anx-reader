#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform vec2 uOrigin;
uniform vec2 uExtent;
uniform vec4 uTint;
uniform vec2 uTouch;
uniform float uPressure;
uniform sampler2D uImage;
out vec4 fragColor;

vec3 sampleAt(vec2 p) {
    return texture(uImage, clamp(p / uExtent, vec2(0.001), vec2(0.999))).rgb;
}

void main() {
    vec2 p = FlutterFragCoord().xy;
    vec2 halfSize = uSize * 0.5;
    float r = min(halfSize.x, halfSize.y);
    vec2 d = p - halfSize;
    vec2 n = d - clamp(d, vec2(r) - halfSize, halfSize - vec2(r));
    float depth = r - length(n);
    float aa = 1.0 - smoothstep(-0.5, 0.5, -depth);
    n /= max(length(n), 0.001);

    // Bend the image only at the rounded bevel. Keep the centre legible.
    float rim = pow(1.0 - clamp(depth / (r * 0.61), 0.0, 1.0), 2.2);
    vec2 uv = uOrigin + p - d * 0.045 - n * rim * (r * 0.68 + 3.0 * uPressure);
    vec2 k = vec2(2.8 + 1.8 * uPressure, 0.0) * (1.0 - rim);
    vec3 glass = 0.32 * sampleAt(uv) + 0.17 * (
        sampleAt(uv+k) + sampleAt(uv-k) + sampleAt(uv+k.yx) + sampleAt(uv-k.yx));
    glass = mix(glass, uTint.rgb, uTint.a * (1.0 - rim * 0.42));
    vec2 light = normalize(vec2(-0.52, -0.85) + 0.45 * uTouch);
    float ndl = dot(n, light);
    float highlight = pow(max(ndl, 0.0), 3.0) + 0.74 * pow(max(-ndl, 0.0), 5.0);
    float shine = exp(-abs(depth - 0.85) * 1.9);
    float edge = 1.0 - smoothstep(0.0, 1.25, depth);
    glass *= 1.0 - 0.21 * edge - 0.1 * rim * (1.0 - highlight);
    glass += vec3(1.0) * (shine * (0.10 + 0.76 * highlight) + 0.105 * rim * highlight);
    glass += vec3(0.06) * pow(max(0.0, 1.0 - p.y / uSize.y), 3.0);
    float spot = length(d - uTouch * halfSize) / r;
    glass += vec3(0.18) * uPressure * exp(-spot * spot * 0.55);
    fragColor = vec4(clamp(glass, 0.0, 1.0) * aa, aa);
}
