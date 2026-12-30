# Architecture — How the Scripts Relate

## Overview

The project follows a strict **physics → visuals** one-way data flow. There are four
gameplay scripts; the Player is the only one that *creates* motion.

```
                         Input (W/A/S/D, Space, Arrows, Mouse, F3)
                                       │
                                       ▼
┌──────────────────────────────────────────────────────────────────┐
│ player.gd  (Player : RigidBody3D)                                │
│  suspension() → front_force/rear_force + compressions            │
│  tire_forces()  (friction circle)     balance()  (lean)          │
│  rider_pitch()  (COM shift)           jump_control()             │
│  update_state() (GROUNDED/AIRBORNE/CRASHED)  air_control()       │
│                                                                  │
│  emits: landed(quality, air_time) · crashed() · jumped(strength) │
└──────────────┬──────────────────────────┬────────────────────────┘
               │ reads state             │ reads state
               ▼                         ▼
┌──────────────────────────────┐  ┌─────────────────────────────────┐
│ bike_visual.gd (BikeVisuals) │  │ rider_rig.gd (RiderRig)         │
│  fork slide, swingarm angle, │  │  pose blend (seated ↔ standing) │
│  shock stroke, wheel spin,   │  │  hips placement, spine lean     │
│  steering, cranks, contact   │  │  4× two-bone IK to grips/pedals │
│  correction, calibration     │  │  marker spheres                 │
└──────────────┬───────────────┘  └────────┬────────────────────────┘
               │                           │
               ▼                           ▼
        Bike.tscn nodes             Rider skeleton bones
        (by NAME lookup)            (by BONE NAME from Inspector)

┌──────────────────────────────────────────────────────────────────┐
│ bike_debug.gd (DebugDraw) — reads Player properties BY NAME,     │
│ draws rays/hubs/forces/COM; F3 toggles. No writes.               │
└──────────────────────────────────────────────────────────────────┘
```

## Node ownership & discovery

| Script | Attached to | Finds its dependencies |
|---|---|---|
| `player.gd` | Root of `player.tscn` (`Player`) | `@export front/rear` node paths (set in Inspector), `@onready $ThirdPersonCamera` |
| `bike_visual.gd` | Root of `bike.tscn` (`Bike`) | `player` export, else walks up parents; parts found **by node name** inside the GLB |
| `rider_rig.gd` | Root of `rider.tscn` (`Rider`) | `player`/`skeleton` exports, else walks up / `find_children`; bike anchors found **by name under the Player**; bones by **bone name from Inspector** |
| `bike_debug.gd` | `MeshInstance3D` child of the Player | `body` export, else `get_parent()`; properties read **by string name** |

Consequences of the name-based lookups:

- Renaming a node in Blender breaks the link **at runtime with a console message**, not
  silently (both `_find_part` and the rider anchor checks print the real names).
- The anchor/bone names are *configuration*, stored in `player.tscn` (rider) and in the
  GLB (bike pivots) — see [asset-pipeline.md](asset-pipeline.md).

## Execution order (one physics frame, 120 Hz)

1. **`player.gd` `_physics_process`** (default priority, parent node) — computes
   suspension, tire forces, balance, weight shift, jump, state transitions. This frame's
   authoritative state: `front_force`, `rear_force`, `front/rear_compression`,
   `steer_angle`, `state`, `center_of_mass`, velocities.
2. **`bike_visual.gd` `_physics_process`** (child of Player, same default priority →
   runs after the parent) — reads the compressions/steer/state and moves model parts.
3. **`rider_rig.gd` `_physics_process`** with `process_physics_priority = 10` — runs
   *last*, so it sees both the new physics state and the freshly moved bike anchors
   (grips/pedals), then solves IK.
4. **`bike_debug.gd` `_physics_process`** (default priority) — redraws the overlay from
   the same state (order vs. 1–3 doesn't matter visually).

`PhantomCameraHost` uses process priority 300 so the camera resolves after everything.

## Shared state contract (what `player.gd` exposes)

| Member | Type | Consumers |
|---|---|---|
| `front`, `rear` | `RayCast3D` | bike_visual (contact), bike_debug (rays) |
| `front_compression`, `rear_compression` | float (m) | bike_visual (fallback when `exact_contact` off) |
| `front_force`, `rear_force` | float (N) | bike_visual? no — used internally for state; ground_normal() |
| `front/rear_wheel_radius`, `front/rear_ray_to_hub` | float (m) | bike_visual (calibration report), bike_debug (auto-detect) |
| `steer_angle` | float (rad) | bike_visual (handlebar) |
| `state` | `Player.State` | bike_visual (cranks only spin grounded), rider_rig (standing only grounded) |
| `linear_velocity` | Vector3 | bike_visual (wheel/crank spin) |
| `center_of_mass` | Vector3 | written by player itself (weight shift); read by bike_debug |
| `spring` | float | bike_debug (force estimate) |
| Signals `landed` / `crashed` / `jumped` | — | **currently unconnected** — intended hooks for FX/audio/telemetry |

## Signals & extension points

- `landed(quality, air_time)` — landing-quality scoring (trick system seed).
- `crashed()` — crash FX / camera cut.
- `jumped(strength)` — jump FX; strength 0.35–1.0.
- `Player.State` + `respawn()` — level/checkpoint logic plugs in here.
- `rider_rig.standing_amount` — animatable; a future `AnimationPlayer` can drive tricks
  (`extra_hips_offset`, `extra_lean_deg` are additive on top).
- `reset_pose_each_frame = false` — the switch that hands the body over to keyframe
  animations (Cascadeur) while IK keeps hands/feet attached.

## Debugging tools matrix

| Tool | Toggle | Shows |
|---|---|---|
| `bike_debug.gd` overlay | **F3** | Rays, contact points, hubs, compression (orange), spring force (yellow), COM, velocity, body axes |
| `bike_visual.gd` reports | `print_report` | Startup calibration (measured vs. configured), 1 Hz ground-overlap in mm, swingarm angle/hub-rise error, hierarchy sanity |
| `rider_rig.gd` markers | `show_markers` | Green anchors, red IK targets, blue poles (visible through geometry) |
| `rider_rig.gd` reports | `print_report` | Limb lengths, both solved poses + out-of-reach mm, 1 Hz wrist/ankle reach error |

## Conventions worth keeping

1. **Never let visuals drive physics** — the only sanctioned write from a visual script
   is `auto_calibrate` (copying *measurements* into the Player once at startup).
2. **Smooth with bounded error** — `1 − exp(−k·delta)` for smoothing, plus hard bounds
   (`max_sink`/`max_float`) so smoothing can never push a wheel through the floor.
3. **Measure the model, don't trust the Inspector** — wheel radius, hub distances, bone
   lengths, arm reach are all measured at runtime and reported.
4. **Fail loudly with real names** — every name-based lookup prints what it expected and
   what it found.
