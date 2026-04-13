# liquidGlassDemo

A Metal-based iOS demo that replicates Apple's **Liquid Glass** visual effect.

> **Note:** This implementation is not production-ready — it is intended purely for learning and exploring the underlying techniques.

## What's inside

This project explores how to recreate the fluid, organic animations seen in Apple's Liquid Glass design language using **Metal shaders** and **Signed Distance Fields (SDF)**.

### Implemented effects

**Button split / merge fluid animation**
Two liquid blobs share the same origin and can split apart or merge back together with a smooth, elastic neck. The effect is driven by:
- `smooth_min` (polynomial smooth union) in the fragment shader to blend two circular SDFs into a single organic shape
- Per-frame radius compensation on the CPU to counteract the area inflation caused by `smooth_min`, keeping each blob visually consistent in size whether merged or separate
- `easeInOut` animation curve for natural-feeling motion
- A simple state machine (`merged → splitting → split → merging → merged`) controlled by Merge / Split buttons

## How it works

| Component | Role |
|-----------|------|
| `circle.metal` | Vertex + fragment shader. Renders two SDF circles blended by `smooth_min`, with sub-pixel anti-aliasing via `smoothstep` |
| `ViewController.swift` | Drives the animation loop via `CADisplayLink`, manages ball positions and radii, uploads data to GPU each frame |

## Key concepts

- **SDF (Signed Distance Field):** a scalar field where negative values are inside the shape, zero is the boundary, and positive values are outside. Composing shapes is as simple as combining their distance values.
- **smooth_min:** replaces `min(a, b)` with a polynomial blend that creates a smooth connecting neck between two shapes — the visual basis of liquid merging.
- **Radius compensation:** `smooth_min` inflates the boundary by up to `k/6`. The CPU pre-shrinks each ball's radius by the exact inflation amount derived from the current inter-ball gap, so the final rendered size stays constant.
