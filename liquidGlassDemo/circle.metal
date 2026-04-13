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
    
    float radius = 0.35;
    float sdf = length(p) - radius;
    
    float aa = 2.0 / uniforms.resolution.y;
    
    float circle = 1.0 - smoothstep(-aa, aa, sdf);
    
    float3 bgColor = float3(0.0, 0.0, 0.0);
    float3 circleColor = float3(1.0, 1.0, 1.0);
    
    float3 color = mix(bgColor, circleColor, circle);
    return float4(color, 1.0);
}
