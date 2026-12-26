// Kept in the Rust source set for offline builds.
pub const EDGE: &[u8] = br#"
// One screen-space gradient across four non-overlapping surfaces.
cbuffer Edge : register(b0) {
    float4 extent;
    float4 params;
    float4 phase;
    float4 stops[113];
    float4 profile[21];
};
float4 vs(uint id : SV_VertexID) : SV_Position {
    float2 uv = float2((id << 1) & 2, id & 2);
    return float4(uv * float2(2, -2) + float2(-1, 1), 0, 1);
}
float4 gradient(float turn) {
    float p = frac(turn) * phase.z * 16;
    int i = min(111, (int)p);
    return lerp(stops[i], stops[i+1], p-i);
}
float4 over(float4 base, float4 tint, float amount) {
    float a = tint.a * amount;
    return lerp(base, float4(tint.rgb, 1), a);
}
float blurredStroke(float2 distanceDip, float halfWidth, float span) {
    float2 t = saturate(0.5 + (halfWidth - distanceDip) / (2 * span));
    float2 b = t*t*t*(t*(t*6 - 15) + 10);
    return b.x + (1 - b.x)*b.y;
}
float4 ps(float4 position : SV_Position) : SV_Target {
    float2 pixel = position.xy + extent.zw;
    float2 edge = min(pixel, extent.xy-pixel);
    float d = min(edge.x, edge.y) / params.x;
    float2 v = pixel - extent.xy * 0.5;
    float angle = atan2(v.y, v.x) / 6.28318530718 - phase.x;
    float4 prism = gradient(angle);
    float w = params.y, g = params.z;
    float4 result = 0;
    float corner = 0;
    if (g > 0.01) {
        float halo, core;
        if (phase.z == 7 && params.x == 1 && w == 3 && g == 0.75) {
            float3 a = profile[min(20, (int)edge.x)].xyz;
            float3 b = profile[min(20, (int)edge.y)].xyz;
            float2 coverage = a.xy + (1-a.xy)*b.xy;
            halo = coverage.x;
            core = coverage.y;
            corner = min(a.z, b.z);
        } else {
            float radius = 2.5 + 4.5*g;
            halo = blurredStroke(edge / params.x, 2 + w*0.7 + 4*g - 0.05*radius, 2.46*radius);
            core = blurredStroke(edge / params.x, max(w*0.9,2.25), 5.68);
        }
        result = over(result, prism, halo * g * (phase.z > 4 ? 0.8 : 0.6));
        result = over(result, gradient(angle-phase.y), core * g * 0.9);
    }
    result = over(result, prism, saturate((w-d)*params.x+0.5+corner));
    result = over(result, float4(1,1,1,1), phase.w*saturate((max(0.6,w*0.2)-d)*params.x+0.5));
    return result * params.w;
}
"#;
