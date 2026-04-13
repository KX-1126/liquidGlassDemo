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

struct BallData {
    float2 position;
    float radius;
    float padding;
};

struct Uniforms {
    float2 resolution;
    uint ballCount;
    float smoothK;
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
                                  const device BallData *balls [[buffer(0)]],
                                  constant Uniforms& uniforms [[buffer(1)]]) {
    float2 uv = in.uv;
    
    float2 p = uv * 2.0 - 1.0;
    
    p.x *= uniforms.resolution.x / uniforms.resolution.y;
    
    float sdf = 1e6;
    
    for (uint i = 0; i < uniforms.ballCount; i++ ) {
        float d = sdf_circle(p, balls[i].position, balls[i].radius);
        if (i == 0) {
            sdf = d;
        } else {
            sdf = smooth_min(sdf, d, uniforms.smoothK);
        }
    }
    
    float aa = 2.0 / uniforms.resolution.y;
    float shape = 1.0 - smoothstep(-aa, aa, sdf);
    
    float3 bgColor = float3(0.0, 0.0, 0.0);
    float3 shapeColor = float3(1.0, 1.0, 1.0);
    
    float3 color = mix(bgColor, shapeColor, shape);
    return float4(color, 1.0);
}
