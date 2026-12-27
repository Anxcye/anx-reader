// Copyright 2025, Tim Lehmann for whynotmake.it
// Copyright 2026, Sebastian Degenaar for pixel-innovations.com (liquid_glass_widgets)
//
// SPDX-License-Identifier: MIT
//
// Adapted from the nativeLens branch of liquid_glass_widgets 1.33.0.
// The Flutter clip supplies the geometry of a single rounded lens. All
// coordinates are physical pixels in the live backdrop texture.
#version 460 core
precision highp float;

#include <flutter/runtime_effect.glsl>
#include "gles_compat.glsl"

uniform vec2 uSize;
uniform vec2 uGeometryOffset;
uniform vec2 uGeometrySize;
uniform float uRadius;
uniform float uPixelRatio;
uniform vec3 uNativeLens;
uniform vec3 uNativeAberration;
uniform sampler2D uBackgroundTexture;
out vec4 fragColor;

vec4 textureBilinear(vec2 uv, vec2 size, vec2 invSize) {
    vec4 bg;
    if (uNativeAberration.z > 0.5) {
        // Hardware bilinear filtering (Flutter >=3.50 ImageFilter.shader
        // filterQuality: FilterQuality.low, or capture setImageSampler):
        // uniform branch reduces 4 manual taps to 1 hardware fetch.
        bg = texture(uBackgroundTexture, uv);
    } else {
        vec2 px = uv * size - 0.5;
        vec2 f = fract(px);
        vec2 p0 = floor(px);
        vec2 p1 = p0 + vec2(1.0, 0.0);
        vec2 p2 = p0 + vec2(0.0, 1.0);
        vec2 p3 = p0 + vec2(1.0, 1.0);

        vec4 c0 = texture(uBackgroundTexture, (p0 + 0.5) * invSize);
        vec4 c1 = texture(uBackgroundTexture, (p1 + 0.5) * invSize);
        vec4 c2 = texture(uBackgroundTexture, (p2 + 0.5) * invSize);
        vec4 c3 = texture(uBackgroundTexture, (p3 + 0.5) * invSize);

        vec4 cTop = mix(c0, c1, f.x);
        vec4 cBot = mix(c2, c3, f.x);
        bg = mix(cTop, cBot, f.y);
    }

    return bg;
}

float nativeLensDistance(vec2 frag, out vec2 normal) {
    vec2 halfSize = max(0.5 * uGeometrySize, vec2(1.0));
    vec2 p = frag - (uGeometryOffset + 0.5 * uGeometrySize);
    float radius = min(uRadius, min(halfSize.x, halfSize.y));
    vec2 q = abs(p) - halfSize + vec2(radius);
    float sd = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
    vec2 s = vec2(p.x >= 0.0 ? 1.0 : -1.0, p.y >= 0.0 ? 1.0 : -1.0);
    vec2 rimNormal;
    if (q.x > 0.0 && q.y > 0.0) {
        rimNormal = normalize(q) * s;
    } else if (q.x > q.y) {
        rimNormal = vec2(s.x, 0.0);
    } else {
        rimNormal = vec2(0.0, s.y);
    }
    vec2 ellipseNormal = p / (halfSize * halfSize);
    float ellipseLength = length(ellipseNormal);
    ellipseNormal = ellipseLength > 1e-6 ? ellipseNormal / ellipseLength : rimNormal;
    vec2 n = mix(rimNormal, ellipseNormal, uNativeLens.z);
    float nLength = length(n);
    normal = nLength > 1e-6 ? n / nLength : rimNormal;
    return sd;
}

// Clamps a pass-pixel sample point strictly inside the lens capsule silhouette
// (not merely its bounding rectangle) and converts it to backdrop UV space.
// Keeping samples inside the capsule preserves the native edge-smear around
// top/bottom bar overhangs while preventing curved corners from reaching into
// inverse-clipped unselected tab glyphs outside the lens. Capsule invariants
// are hoisted once by the caller to avoid 5x recomputation in the rim loop.
vec2 nativeLensClampUV(
    vec2 point,
    vec2 center,
    vec2 seg,
    float rIn,
    vec2 halfTexel,
    vec2 invSize
) {
    vec2 rel = point - center;
    vec2 spine = clamp(rel, -seg, seg);
    vec2 delta = rel - spine;
    float dist = length(delta);
    if (dist > rIn) {
        point = center + spine + delta * (rIn / dist);
    }
    vec2 uv = clamp(point * invSize,
                    halfTexel, vec2(1.0) - halfTexel);
    #ifdef LGR_GLES_FLIP_SAMPLE_Y
        uv.y = 1.0 - uv.y;
    #endif
    return uv;
}

// The backdrop sample point (in pass pixels) the native lens reads at a
// fragment: displaced along the warp direction by
// displacement * (1 - sqrt(1 - t^2)), t = 1 - d / bevel.
vec2 nativeLensSamplePoint(vec2 frag, float sd, vec2 normal) {
    float d = max(-sd, 0.0);
    float t = clamp(1.0 - d / max(uNativeLens.y, 1.0), 0.0, 1.0);
    float profile = 1.0 - sqrt(max(0.0, 1.0 - t * t));
    return frag + normal * (uNativeLens.x * profile);
}


void main() {
    vec2 fragCoord = FlutterFragCoord().xy;
    vec2 physTexSize = max(uSize, vec2(1.0));
    vec2 invTexSize = 1.0 / physTexSize;
    float pxPerPt = uPixelRatio;
    vec4 refractColor;
    vec2 centerNormal;
    float centerSd = nativeLensDistance(fragCoord, centerNormal);
    vec2 basePoint = nativeLensSamplePoint(fragCoord, centerSd, centerNormal);
    vec2 lensCenter = uGeometryOffset + 0.5 * uGeometrySize;
    vec2 lensHalfSize = max(0.5 * uGeometrySize, vec2(1.0));
    float lensRadius = min(uRadius, min(lensHalfSize.x, lensHalfSize.y));
    vec2 lensSeg = lensHalfSize - vec2(lensRadius);
    float lensRIn = max(lensRadius - max(pxPerPt, 2.0), 0.5);
    vec2 halfTexel = 0.5 * invTexSize;
    vec4 greenSample = textureBilinear(
        nativeLensClampUV(
            basePoint, lensCenter, lensSeg, lensRIn, halfTexel, invTexSize
        ),
        physTexSize,
        invTexSize
    );
    refractColor = greenSample;
    if (uNativeAberration.x > 0.0) {
        // UIKit's glassForeground splits red and blue across the outer
        // band of the warped backdrop along the position's normalised
        // (y, x). Applying the 5-tap spectral split directly in warped
        // backdrop-point space keeps tap spacing tighter than the 1 pt
        // tab-bar rim (eliminating separated neon red/blue bands on dark
        // bar edges) while cutting 5 redundant SDF evaluations to 1.
        float d = max(-centerSd, 0.0);
        float amount = uNativeAberration.x
                     * clamp(1.0 - d / max(uNativeAberration.y, 1.0), 0.0, 1.0);
        if (amount > 0.01) {
            vec2 rel = (fragCoord - lensCenter) / lensHalfSize;
            vec2 dir = vec2(rel.y, rel.x);
            float dirLength = length(dir);
            dir = dirLength > 1e-4 ? dir / dirLength : vec2(0.0);
            // Reuse greenSample for the centre tap (i == 2, t == 0) to
            // avoid 4 redundant bilinear texture() fetches per rim pixel.
            vec2 pointStep = dir * (amount * 0.65);
            vec3 sum = vec3(0.0);
            for (int i = 0; i < 5; i++) {
                float t = float(i) * 0.5 - 1.0;
                vec3 w = max(vec3(0.0),
                             vec3(1.0) - abs(vec3(t) - vec3(1.0, 0.0, -1.0)) / 1.2);
                vec3 tapRgb = (i == 2)
                    ? greenSample.rgb
                    : textureBilinear(
                        nativeLensClampUV(
                            basePoint + pointStep * t,
                            lensCenter,
                            lensSeg,
                            lensRIn,
                            halfTexel,
                            invTexSize
                        ),
                        physTexSize,
                        invTexSize
                      ).rgb;
                sum += tapRgb * w;
            }
            // Exact inverse weight sums for t in {-1, -0.5, 0, 0.5, 1} / 1.2:
            // R = 21/12 (1.75), G = 30/12 (2.50), B = 21/12 (1.75).
            const vec3 invWeights = vec3(0.57142857, 0.4, 0.57142857);
            refractColor.rgb = sum * invWeights;
        }
    }
    fragColor = refractColor;
}
