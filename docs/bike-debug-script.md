# `scripts/bike_debug.gd` — F3 Debug Overlay

```
extends MeshInstance3D   (no class_name — intentionally standalone)
```

Attached to a `MeshInstance3D` named `DebugDraw` as a **child of the Player** (in this
project: the `BikeDebug` node in `player.tscn`). Draws the suspension/raycast state
directly in world space every physics frame using an `ImmediateMesh`.

## Design notes

- **Decoupled from `player.gd`**: it reads the body's properties *by name* via
  `body.get("front")`, `body.get("spring")`, etc., so adding debug fields never requires
  touching the player script. Any field left at 0/empty auto-detects; filling it in the
  Inspector overrides the lookup.
- `top_level = true` + identity transform → draws in world coordinates regardless of the
  parent's motion; `physics_interpolation_mode = OFF` so lines don't lag behind.
- Material: unshaded, vertex colours, `no_depth_test` (visible through ground and bike),
  no shadows.

## Input

**F3** toggles `draw_enabled` (`_unhandled_input`, ignores key echo).

## What it draws

| Element | Colour | Meaning |
|---|---|---|
| Ray start → hit | green | The part of the suspension ray that found ground |
| Hit → ray end | grey | Unused remainder of the ray |
| Full ray (no hit) | red | Wheel in the air |
| Cross at hit | red | Contact point |
| Line from hit | white | Ground normal (0.5 m) |
| Cross | magenta | Where the hub **really** is now (hit + one radius up) |
| Cross | light blue | Hub at zero compression (ray start + `ray_to_hub`) |
| Line between the two hub crosses | orange | **Its length IS the current spring compression** |
| Line from hub | yellow | Spring force estimate (`spring · compression`, no damping), scaled by `force_scale` (0.002 m/N) |
| Cross | yellow | Centre of mass |
| Line from COM | cyan | Velocity, scaled by `velocity_scale` (0.3 per m/s) |
| Lines from origin | green / blue | Body up axis / body forward (−Z) |

## Exports

`body`, `front_ray`, `rear_ray` (auto-detected), `front/rear_wheel_radius`,
`front/rear_ray_to_hub`, `spring_k` (0 = read `spring` from the player),
`draw_enabled`, `force_scale`, `velocity_scale`.

## Relationship to other scripts

Reads `Player` (or any `RigidBody3D`) properties; no writes. Complements
`bike_visual.gd`'s text reports (which show *visual* ground contact) by showing the
*physics* side: rays, forces, hubs, COM.
