import Foundation

let liquidShaderSource = """
#include <metal_stdlib>
using namespace metal;

struct Uniforms {
    float2 size;
    float time;
    float level;
    float4 swell;
    float4 drops;
    float4 tint;
    float4 tintColor;
    float4 pull;
    float4 burst;
};

struct Corner {
    float4 position [[position]];
};

vertex Corner liquidVertex(uint id [[vertex_id]]) {
    Corner corner;
    corner.position = float4(id == 1 ? 3.0 : -1.0, id == 2 ? 3.0 : -1.0, 0.0, 1.0);
    return corner;
}

static float outCubic(float a, float b, float x) {
    float t = 1.0 - clamp((x - a) / (b - a), 0.0, 1.0);
    return 1.0 - t * t * t;
}

static float smoother(float a, float b, float x) {
    float t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
}

static float meld(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

static float random(float n) {
    return fract(sin(n * 91.7) * 4375.5);
}

static float spike(float angle, float count, float shift) {
    return pow(0.5 + 0.5 * sin(angle * count + shift), 4.5);
}

static float height(float2 p, float t) {
    for (int i = 1; i < 6; i++) {
        float k = float(i);
        p.x += 0.62 / k * sin(k * 1.5 * p.y + t * 1.1 + k * 1.7);
        p.y += 0.62 / k * cos(k * 1.3 * p.x - t * 0.9 + k * 2.3);
    }
    return 0.5 + 0.25 * sin(p.x * 1.9 + p.y * 1.1) + 0.25 * cos(p.y * 2.3 - p.x * 0.7);
}

static float3 palette(float x) {
    float3 a = float3(0.055, 0.02, 0.17);
    float3 b = float3(0.36, 0.13, 0.86);
    float3 c = float3(0.95, 0.2, 0.62);
    float3 d = float3(1.0, 0.5, 0.3);
    float3 e = float3(1.0, 0.86, 0.72);
    if (x < 0.3) {
        return mix(a, b, x / 0.3);
    } else if (x < 0.58) {
        return mix(b, c, (x - 0.3) / 0.28);
    } else if (x < 0.82) {
        return mix(c, d, (x - 0.58) / 0.24);
    }
    return mix(d, e, (x - 0.82) / 0.18);
}

static float pool(float2 p, float edge, constant Uniforms& u) {
    float waves = 0.06 * sin(p.x * 2.1 + u.time * 2.2)
        + 0.036 * sin(p.x * 4.3 - u.time * 3.1)
        + 0.02 * sin(p.x * 7.0 + u.time * 4.0);
    float away = (p.x - u.swell.y) / u.swell.z;
    float swell = u.swell.x * exp(-away * away);
    float surface = edge * (1.0 - 2.0 * u.level) + waves - swell + u.swell.w * p.x;
    float d = (surface - p.y) * 0.8 / (1.0 + 0.5 * abs(u.swell.x));
    if (u.drops.w > 0.0) {
        float age = u.drops.z;
        for (int i = 0; i < 9; i++) {
            float k = float(i) + u.drops.x * 7.0;
            float2 speed = float2((random(k) - 0.5) * 2.2, -(1.3 + 1.7 * random(k + 1.0)) * u.drops.w);
            float2 drop = u.drops.xy + speed * age + float2(0.0, 2.9 * age * age);
            float radius = (0.02 + 0.05 * random(k + 2.0)) * smoothstep(0.0, 0.05, age)
                * (1.0 - smoothstep(0.8, 1.1, age));
            d = meld(d, length(p - drop) - radius, 0.07);
        }
    }
    return d;
}

static float pulled(float2 q, float amount, float time) {
    if (amount >= 1.0) {
        return 1000.0;
    }
    float r = length(q);
    float angle = atan2(q.y, q.x);
    float reach = 3.3 * pow(1.0 - amount, 1.25);
    float swirl = log(r + 0.1);
    return 0.75 * (r - reach * (1.0 + 0.2 * sin(angle * 3.0 + 2.6 * swirl - time * 9.0)
        + 0.1 * sin(angle * 5.0 + 3.0 * swirl - time * 12.0)));
}

static float exploded(float2 q, float age) {
    float reach = 1.02 * outCubic(0.0, 0.18, age) * (1.0 - smoother(0.26, 1.0, age));
    float angle = atan2(q.y, q.x);
    float d = 0.6 * (length(q * float2(0.72, 1.0)) - reach * (0.46 + 0.36 * spike(angle, 5.0, 2.1)
        + 0.26 * spike(angle, 8.0, 0.4) + 0.12 * spike(angle, 13.0, 3.3)
        + 0.05 * sin(angle * 3.0 + age * 9.0)));
    for (int i = 0; i < 20; i++) {
        float k = float(i) + 80.0;
        float way = -3.1416 * (0.04 + 0.92 * random(k));
        float speed = 1.2 + 2.3 * random(k + 1.0);
        float2 drop = float2(cos(way), sin(way)) * speed * (1.0 - exp(-2.4 * age)) * 0.62;
        drop.y += 1.25 * age * age;
        float radius = (0.022 + 0.062 * random(k + 2.0) * random(k + 5.0)) * smoothstep(0.0, 0.05, age)
            * (1.0 - smoothstep(0.65, 1.2, age));
        d = meld(d, length(q - drop) - radius, 0.05);
    }
    return d;
}

fragment float4 liquidFragment(Corner corner [[stage_in]], constant Uniforms& u [[buffer(0)]]) {
    float shortSide = min(u.size.x, u.size.y);
    float2 p = (corner.position.xy * 2.0 - u.size) / shortSide;
    float edge = u.size.y / shortSide;
    bool isPulling = u.pull.w > 0.0;
    bool isBurst = u.burst.w > 0.0;
    float2 center = isBurst ? u.burst.xy : u.pull.xy;
    float2 q = p - center;
    float amount = isPulling ? u.pull.z : 0.0;
    float d = isBurst ? exploded(q, u.burst.z)
        : isPulling ? pulled(q, amount, u.pull.w) : pool(p, edge, u);
    float turn = 2.0 * amount / (length(q) + 0.3);
    float2 s = float2(q.x * cos(turn) + q.y * sin(turn), q.y * cos(turn) - q.x * sin(turn));
    s = (s * (1.0 + 1.3 * amount) + center) * 1.15 + float2(0.0, (1.6 + u.time) * 0.16);
    float t = 1.6 + u.time;
    float step = 0.012;
    float h = height(s, t);
    float2 slope = (float2(height(s + float2(step, 0.0), t), height(s + float2(0.0, step), t)) - h) / step;
    float rim = 1.0 - clamp(-d / 0.1, 0.0, 1.0);
    rim *= rim;
    float2 outward = isPulling || isBurst ? normalize(q + 0.0001) : float2(0.0, -1.0);
    float3 normal = normalize(float3(-slope * 0.42 - outward * rim * -1.5, 1.0));
    float3 light = normalize(float3(-0.45, -0.7, 0.75));
    float lit = max(dot(normal, light), 0.0);
    float shine = pow(max(reflect(-light, normal).z, 0.0), 38.0);
    float shine2 = pow(max(reflect(-normalize(float3(0.6, 0.5, 0.6)), normal).z, 0.0), 18.0);
    float3 color = palette(clamp(h * 1.02 - 0.1 + 0.16 * (lit - 0.6), 0.0, 1.0)) * (0.5 + 0.72 * lit);
    color += float3(1.0, 0.93, 1.0) * shine * 0.95 + float3(0.35, 0.5, 1.0) * shine2 * 0.35;
    color += float3(0.655, 0.165, 0.74) * 1.1 * rim * 0.38;
    float near = length((p - u.tint.xy) * float2(0.7, 1.0)) / u.tint.z;
    float tinted = u.tint.w * exp(-near * near);
    float bright = dot(color, float3(0.3, 0.5, 0.2));
    color = mix(color, u.tintColor.rgb * (0.25 + 1.5 * bright) + shine * 0.8, tinted);
    float glow = exp(-max(d, 0.0) * 5.5);
    if (isBurst) {
        float2 g = q * float2(0.55, 1.0);
        glow += exp(-dot(g, g) * 5.0) * 1.5 * exp(-u.burst.z * 2.2);
    }
    float angle = atan2(p.y + 0.335, p.x);
    float3 glowColor = mix(float3(0.414, 0.15, 0.989), float3(0.95, 0.2, 0.62),
                           0.5 + 0.5 * sin(angle * 2.0 + u.time * 2.0));
    float shade = isPulling && !isBurst ? 0.45 * (1.0 - amount) : 0.0;
    float3 around = glowColor * glow * 0.48;
    float aroundAlpha = clamp(shade + 0.25 * glow * 0.48, 0.0, 1.0);
    float pixel = 2.2 / shortSide;
    float inside = 1.0 - smoothstep(-pixel, pixel, d);
    float3 result = mix(around, clamp(color, 0.0, 1.0), inside);
    return float4(min(result, 1.0) * u.tintColor.w, mix(aroundAlpha, 1.0, inside) * u.tintColor.w);
}
"""
