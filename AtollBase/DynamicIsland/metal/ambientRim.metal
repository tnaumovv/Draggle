#include <metal_stdlib>
using namespace metal;

// Signed distance to the screen's rounded edge, in logical display points.
[[ stitchable ]] half4 ambientRim(float2 position, half4 source, float2 size,
                                  half4 first, half4 second, float phase,
                                  float thickness, float glow, float energy) {
    float2 halfSize = size * 0.5;
    float2 p = position - halfSize;
    float radius = min(16.0f, min(halfSize.x, halfSize.y));
    float2 corner = abs(p) - halfSize + radius;
    float depth = radius - length(max(corner, 0.0f)) - min(max(corner.x, corner.y), 0.0f);
    float angle = atan2(p.y / halfSize.y, p.x / halfSize.x) - phase;
    float crest = pow(0.5f + 0.5f * cos(angle), 2.0f);
    float echo = pow(0.5f + 0.5f * cos(angle + 2.35f), 4.0f);
    float strength = max(crest, 0.72f * echo);
    float width = thickness * (0.14f + strength * (0.58f + energy * 0.5f));
    float core = 1.0f - smoothstep(width * 0.3f, width + 1.0f, depth);
    float spread = (4.0f * sqrt(glow) + glow * 0.8f) * (0.6f + strength * 0.55f);
    float halo = glow > 0.0f ? exp(-max(depth - width, 0.0f) / max(0.5f, spread * 0.34f)) : 0.0f;
    float alpha = max(core, halo * 0.77f) * (0.025f + strength * 0.975f)
                * (0.52f + energy * 0.48f) * smoothstep(-0.7f, 0.7f, depth);
    half3 hue = mix(second.rgb, first.rgb, half(crest / max(0.001f, crest + echo)));
    half a = half(alpha) * source.a;
    return half4(hue * a, a);
}
