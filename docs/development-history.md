# Development History

This document summarises how the project came to be: the original planning conversation
with another AI agent, the commit timeline, and the notable bugs that shaped the code.

## 1. Origin — the planning conversation

The project started from a pasted conversation with another AI agent that planned a
free *Downhill Domination* / *Riders Republic* style clone. The agreed core decisions:

- **Engine**: Godot 4, Forward+ renderer (D3D12 on Windows), Jolt physics.
- **Physics-first approach**: the bike is a single `RigidBody3D`; the visible model never
  drives the motion, it only *follows* the physics. Every visual (fork slide, swingarm
  rotation, shock stroke, wheel spin) is derived from the same numbers the physics body
  uses, so model and simulation can never drift apart conceptually.
- **Raycast suspension** instead of Godot's built-in joints: two vertical `RayCast3D`s
  stand in for the wheels, giving direct control over spring/damping, exact ground
  contact, and easy debugging with a custom overlay.
- **Virtual rider**: instead of simulating a ragdoll, a PD controller leans the bike into
  turns (centripetal lean from `atan(speed · yaw_rate / g)`) and a separate weight-shift
  model moves the centre of mass fore/aft, driven partly by reflexes (nose-up ⇒ weight
  forward) and partly by player input.
- **Visual rigging via empties**: the Blender bike model contains named empties
  (`SteeringPivot`, `SwingarmPivot`, `Seat`, `HandGrip_L/R`, `Pedal_L/R`, …) that act as
  the contract between Blender and Godot — see [asset-pipeline.md](asset-pipeline.md).
- **Rider IK**: hands must stay on the grips and feet on the pedals at all times, so the
  rider skeleton is posed every physics frame by IK rather than by animation clips
  (Cascadeur clips are planned for tricks/jumps later).

## 2. Commit timeline

| Date | Commit | What landed |
|---|---|---|
| 2026-10-18 | `72b9d5c` | Initial commit: raycast-based bike physics |
| 2026-10-19 | `0be0558` | Longitudinal + lateral tire forces with friction circle |
| 2026-10-19 | `d4d4eef` | Steering and virtual-rider balance system |
| 2026-10-24 | `d52b8c1` | Bike visual motion driven by physics, plus rider, jump and crash states |
| 2026-10-25 | `9136b21` | Fix front-wheel suspension compression and floor collision shape |
| 2026-10-27 | `819f586` | Fix swingarm part lookup (trailing-space node name) |
| 2026-11-21 | `da3d922` | Rider rig: IK hands to the grips, feet to the pedals |
| 2026-11-22 | `562c9de` | Fix rider palm placement and knee poles, add marker spheres |

After `562c9de` the working tree gained further, not-yet-committed work at the time of
writing: the rider rig was rewritten from Godot's `TwoBoneIK3D` node to a **custom
analytic two-bone solver with automatic seated/standing pose search** (v4), and the
project was opened in a newer Godot (feature tag 4.8). The documentation in this folder
describes the current working-tree state.

## 3. Notable bugs and how they were fixed

### 3.1 The trailing-space node name (`819f586`)
`bike_visual.gd` finds parts by exact node name. The swingarm pivot in the imported model
was literally named `"SwingarmPivot "` (with trailing spaces), so the lookup failed
silently and the whole rear end never moved. Fixed by the commit above; hardened further
by `_find_part()`, which now falls back to a case-/underscore-insensitive match and prints
which name it actually used, plus a startup report listing every `Node3D` name in the
model when a part is missing.

### 3.2 Floor mesh vs. collision mismatch (`9136b21`)
The visible floor and its `CollisionShape3D` were at different heights, so the wheels
"sank" into the visual mesh or floated above it. The fix aligned both shapes; the lesson
is encoded in `bike_visual.gd`'s `exact_contact` mode, which places each wheel from the
*live ray hit* + the *measured model radius* instead of trusting editor-typed numbers.

### 3.3 Wheel radius measured on a tilted fork
Measuring the wheel's bounding box in world space while the fork was turned inflated the
radius (a tilted disc's AABB grows). `_origin_to_bottom()` now measures the mesh AABB in
the **wheel's own space**, snaps the axle to a coordinate axis, and computes the disc
radius from the two directions perpendicular to the axle only.

### 3.4 Godot's `TwoBoneIK3D` wasn't enough (`da3d922` → v4 rewrite)
The first rider rig used a `TwoBoneIK3D` node with `CopyTransformModifier3D`s. It could
reach the targets but gave little control over elbow/knee poles, palm orientation, and —
most importantly — could not answer the question *"what hip position and torso lean let
this particular rider reach this particular bike?"*. The current `rider_rig.gd` (v4)
therefore:
- measures the real bone lengths and bike markers at startup,
- brute-force searches a few thousand (hip, lean) candidates to solve **two key poses**
  (SEATED and STANDING) with slightly bent elbows/knees,
- blends between them at runtime (`standing_amount`, auto-driven while pedalling),
- solves limbs with a small analytic law-of-cosines IK that reports its own reach error
  every second in the output log.

### 3.5 Rider arm reach vs. bike reach (open issue)
The rider's arm length (~535 mm measured) is slightly short for the bike's reach in some
poses. The pose search reports this explicitly (`Out of reach: arms N mm`), and the
seated/standing search ranges (`seated_hips_*`, `standing_*`) plus `hand_offset` /
`grip_hand_factor` are the tuning knobs. Bike geometry or character proportions may still
need adjustment.

### 3.6 Palm on the grip, knees pointing forward (`562c9de`)
Placing the *wrist* on the grip made the hand clip through the bar. The IK target now
subtracts the measured wrist→knuckles vector scaled by `grip_hand_factor`, so the *palm*
sits on the grip. Knee/elbow direction is controlled by pole markers (auto-offset from the
hip/shoulder, overridable by placing `KneePole_L/R`, `ElbowPole_L/R` marker nodes).

## 4. Standing conventions (lessons kept from the conversation)

- **Marker spheres** (green = grip/pedal anchors, red = IK targets, blue = poles) are
  drawn by `rider_rig.gd` (`show_markers`) — they are the primary way to verify anchor
  placement while the game runs.
- **Debug by printing measured numbers**, not by eyeballing: `bike_visual.gd` prints a
  calibration report at startup (measured radius vs. configured radius, hub distances,
  swingarm geometry) and a once-per-second overlap report; `rider_rig.gd` prints limb
  lengths and per-frame reach error.
- **`auto_calibrate`** exists so the configured `front_wheel_radius` / `*_ray_to_hub`
  values can be replaced by what the model actually measures — but it is opt-in
  (`auto_calibrate = false` by default) because it mutates the Player at runtime.
