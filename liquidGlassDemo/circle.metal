//
//  circle.metal
//  liquidGlassDemo
//
//  Created by likaixiang on 2026/4/13.
//

#include <metal_stdlib>
using namespace metal;

struct VertexOut {
    float4 position [[position]];
    float2 uv;
};

struct Uniforms {
    float2 resolution;
};

float smooth_min(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * h * k * (1.0 / 6.0);
}

float sdf_circle(float2 p, float2 center, float radius) {
    return length(p - center) - radius;
}

vertex VertexOut vertex_sdf_main(uint vertexID [[vertex_id]]) {
    VertexOut out;
    
    float2 positions[6] = {
        float2(-1.0, -1.0),
        float2( 1.0, -1.0),
        float2(-1.0,  1.0),
        
        float2(-1.0,  1.0),
        float2( 1.0, -1.0),
        float2( 1.0,  1.0)
    };
    
    float2 uvs[6] = {
        float2(0.0, 1.0),
        float2(1.0, 1.0),
        float2(0.0, 0.0),
        
        float2(0.0, 0.0),
        float2(1.0, 1.0),
        float2(1.0, 0.0)
    };
    
    out.position = float4(positions[vertexID], 0.0, 1.0);
    out.uv = uvs[vertexID];
    
    return out;
}

fragment float4 fragment_sdf_main(VertexOut in [[stage_in]],
                              constant Uniforms& uniforms [[buffer(0)]]) {
    float2 uv = in.uv;
    
    float2 p = uv * 2.0 - 1.0;
    
    p.x *= uniforms.resolution.x / uniforms.resolution.y;
    
    // 两个固定圆的位置
    float2 centerA = float2(0.0, -0.28);
    float2 centerB = float2(0.0, 0.35);
    
    float radiusA = 0.26;
    float radiusB = 0.30;
    
    float sdfA = sdf_circle(p, centerA, radiusA);
    float sdfB = sdf_circle(p, centerB, radiusB);
    
    // k 越大，融合越明显
    float k = 0.22;
    float sdf = smooth_min(sdfA, sdfB, k);
    
    // 边缘抗锯齿
    float aa = 2.0 / uniforms.resolution.y;
    float shape = 1.0 - smoothstep(-aa, aa, sdf);
    
    float3 bgColor = float3(0.0, 0.0, 0.0);
    float3 shapeColor = float3(1.0, 1.0, 1.0);
    
    float3 color = mix(bgColor, shapeColor, shape);
    return float4(color, 1.0);
}
