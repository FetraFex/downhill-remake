# `scripts/bike_visual.gd` — Model Follows Physics

```
class_name BikeVisuals
extends Node3D
```

Attached to the **root of `bike.tscn`** (the imported `Bike.glb`). Every frame it makes
the visible bike match the physics state computed by `player.gd` — fork slide, swingarm
rotation, shock stroke, wheel spin, steering, cranks — and it *measures* the model at
startup so the numbers can be trusted.

## Exported configuration

| Group | Property | Default | Meaning |
|---|---|---|---|
| — | `player: Player` | auto-found by walking up parents | The physics body to follow |
| Travel | `front_travel` / `rear_travel` | 0.2 / 0.2 m | Max visual suspension travel |
| | `shock_stroke` | 0.07 m | How far the shock shaft slides at full rear travel |
| Other | `gear_ratio` | 2.5 | Wheel turns per crank turn |
| | `compress_smoothing` / `extend_smoothing` | 40 / 15 (1/s) | How fast the visual follows compression vs. extension (asymmetric so the wheel doesn't lag into the ground) |
| | `max_sink` / `max_float` | 0.008 / 0.005 m | Bounds on the smoothing error: the wheel may never lag more than 8 mm *into* the ground nor hang more than 5 mm above it |
| | `rear_contact_correction` | true | Slowly slides the rear wheel along the normal until the tire really touches |
| | `front_trim` / `rear_trim` | 0 | Last-resort manual offset if a wheel floats |
| Calibration | `print_report` | true | Startup + 1 Hz console reports |
| | `auto_calibrate` | false | Copy measured radius/ray_to_hub into the Player at start |
| | `exact_contact` | true | Place wheels from the live ray hit + measured model (never sinks) |

## Startup (`_ready`)

1. Find `player` (export or walk up parents); fail loudly if the model isn't under a Player.
2. **Find every part by name** via `_find_part()` — exact match first, then
   case-insensitive ignoring underscores (this exists because a node named
   `"SwingarmPivot "` with a trailing space once broke the rear end). Missing parts are
   listed with all existing `Node3D` names in the model.
3. Capture each part's **rest pose** (`_rest_basis`, `_rest_pos`) and its **left-right
   spin axis** (used for all rotations, so parts with odd local orientations still spin
   correctly).
4. Derive geometry: steer axis (SteeringPivot's axis closest to vertical), fork direction,
   swingarm rest transform + arm length/angle, shock slide direction (lower eyelet →
   upper eyelet).
5. **`_calibrate()`** — measure wheel radii and hub distances from the model, print them
   next to the configured Player values, optionally overwrite (`auto_calibrate`).
6. **`_self_test_swingarm()`** — rotate the swingarm −10° for one instant, report how far
   the hub moved (proves the wheel hangs from `SwingarmPivot` and the axis is right).

## Per-frame (`_physics_process`, runs *after* Player)

1. **Target compression** — with `exact_contact`, computed from the live ray:
   `hub_a − (ray_distance − measured_radius)`, clamped to travel (else it falls back to
   `player.front_compression` / `rear_compression`). Trimmed by `front_trim`/`rear_trim`.
2. **Smoothed follow** (`_follow`) — exponential approach, but the error is *bounded*:
   compressing never lags more than `max_sink` (would sink into the ground), extending
   never hangs more than `max_float` above it.
3. **Front** — `FrontWheelPivot` slides along the fork direction by `compression / fork_cos`
   (the `/fork_cos` corrects for the tilted head tube so the *hub* rises the right amount).
4. **Rear** — `SwingarmPivot` **rotates** around the bike's left-right axis by
   `θ = (acos((arm_y + c)/arm_len) − arm_alpha) · sign(arm_z)`, so the hub rises by exactly
   the compression while the pivot stays put. If the geometry is degenerate (pivot too
   close to the hub), it falls back to translating the whole rear end.
5. **Rear contact correction** — regardless of the swingarm maths, the rear wheel is
   nudged along the ground normal until the tire bottom meets the ray hit
   (bounded ±0.1 m, `1 − exp(−6·delta)` slew). Removes steady error without adding jitter.
6. **Shock** — `ShockShaftPivot` slides toward `ShockBody` by
   `(rear_c / rear_travel) · shock_stroke`.
7. **Wheel spin** — `angle += forward_speed / radius · delta` (mod TAU), applied around
   each wheel's own right axis so a tilted fork still spins correctly.
8. **Steering** — `SteeringPivot.basis = rest · Basis(steer_axis, player.steer_angle)`.
9. **Cranks** — while `pedal` is held and grounded, `CrankPivot` spins at
   `wheel_speed / gear_ratio`; pedals counter-spin so they stay level.
10. **Report (1 Hz)** — prints wheel overlap with the ground in mm
    (+ = sunk in, − = floating), current compressions, rear contact correction, swingarm
    angle and hub-rise error, plus a warning if the correction exceeds 10 mm (means the
    swingarm rotation isn't lifting the hub as it should).

## Key helper functions

| Function | Purpose |
|---|---|
| `_find_part(name)` | Exact name → case/underscore-insensitive fallback, with console note |
| `_follow(cur, tgt, k_c, k_e)` | Bounded exponential smoothing |
| `_target_compression(...)` | Live-ray compression vs. Player fallback |
| `_origin_to_bottom(wheel)` | Wheel radius measured **in the wheel's own space** (immune to tilted-fork AABB inflation); disc radius from the two axes perpendicular to the axle, origin offset handled |
| `_hub_below_ray(wheel, ray)` | Distance ray start → hub along the ray |
| `_overlap(wheel, ray, radius)` | "How far is the tire below the hit point" in mm, for the report |
| `_spin(part, angle)` | Rotate around the part's own right axis from its rest pose |
| `_self_test_swingarm(...)` | −10° rotation probe of the rear hub |

## Relationship to `player.gd`

Reads (never writes, except `auto_calibrate`): `front`, `rear`,
`front_compression`, `rear_compression`, `front_wheel_radius`, `rear_wheel_radius`,
`steer_angle`, `linear_velocity`, `state`, `global_transform`.
