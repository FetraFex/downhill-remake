# `scripts/rider_rig.gd` — Rider Poses + IK

```
class_name RiderRig
extends Node3D
```

Attached to the **root of `rider.tscn`** (the character GLB instance). Runs at
`process_physics_priority = 10` so it executes **after** the Player physics and the bike
visuals have moved this frame. Its job: keep the rider's hands on the grips, feet on the
pedals, and hips on the seat — for *any* rider proportions and *any* bike marker layout.

## What it does, in three layers

### 1. Automatic key poses (startup)

The script measures the **real bone lengths** of the rider and the **real positions** of
the bike markers, then brute-force searches a few thousand candidates to solve two poses:

- **SEATED** — hips near the seat marker (ranges: `seated_hips_up_range`,
  `seated_hips_fore_range`, lean 25–85°), preferred lean 55°.
- **STANDING** (sprint / attack position) — hips well above and slightly in front of the
  seat (ranges `standing_hips_*`, lean 20–80°), preferred lean 45°.

For each (lean, up, fore) candidate it computes where the shoulders and hip joints would
end up (exactly reproducing what `_apply_lean` does to the spine) and scores:

- reach cost per limb: distance from shoulder→wrist / hip→ankle vs. preferred extension
  (`elbow_extension = 0.88`, `knee_extension = 0.93` — limbs stay slightly bent), with a
  **hard penalty for being out of reach**,
- preference cost for staying near the preferred lean and hip position.

Feet targets for the search are the pedals at the **bottom of the stroke** (worst case).
The result is reported:

```
[RiderRig] SEATED POSE: spine lean 55.0 deg, hips 30 mm above and 0 mm behind the seat marker. Out of reach: arms 0 mm, legs 0 mm
```

If arms/legs are out of reach, that's the "arm reach vs. bike reach" geometry issue —
tune the search ranges, `hand_offset`, or the bike/character proportions.

### 2. Pose blending (every frame)

`standing_amount` (0 = seated, 1 = standing) blends hips position and spine lean between
the two solved poses. Drivers:

- **auto** (`auto_standing = true`): stands up while `pedal` is held on the ground,
  sits back down otherwise, moving at `standing_blend_speed` (4 /s).
- **manual/animated**: `standing_amount` is a plain export, so an `AnimationPlayer` can
  key it for tricks; `extra_hips_offset` and `extra_lean_deg` add on top for crouches.
- **Sprint sway**: while standing, hips sway sideways toward the down-pedal
  (`sprint_sway = 0.03 m`), computed from `Pedal_L`'s position around `CrankPivot`.

Hips are placed by translating the whole rig (`_place_hips`) so the hips bone lands
exactly at `seat + offset`.

### 3. Custom two-bone IK (every physics frame)

Godot's `TwoBoneIK3D` was replaced with a small analytic solver (law of cosines) because
the project needed pole control, palm orientation, and self-reported reach errors:

```
_solve_limb(i):
  d      = clamp(|target − root|, |l1−l2|, (l1+l2)·0.999)   # stretch straight if out of reach
  cos α  = (l1² + d² − l2²) / (2·l1·d)
  elbow  = root + (û·cos α + side·sin α)·l1                 # side = pole projected ⊥ û
  rotate upper bone → point at elbow, lower bone → point at hand
  end bone takes the target's ORIENTATION
  return |end − wanted|                                       # reach error, printed at 1 Hz
```

- Four chains: `arm L`, `arm R`, `leg L`, `leg R` — bone names come from the Inspector
  (filled in `player.tscn`); a wrong name prints the real bone list and stops.
- **Targets** (`_target_player`): position = anchor + offset in the *marker's own axes*
  (so hands turn with the handlebars); for hands, minus the measured
  wrist→knuckles vector × `grip_hand_factor` (0.7) so the **palm**, not the wrist, sits on
  the grip. Orientation = (anchor's rotation since rest) × (user pitch/yaw/roll
  `hand_*_pose_deg`) × (bone rest orientation).
- **Poles** decide elbow/knee direction: auto-placed from the hip/shoulder joint
  (`knee_pole_forward/out`, `elbow_pole_out/down/back`), or overridden by adding
  `Marker3D`s named `ElbowPole_L/R`, `KneePole_L/R` anywhere under the Player.
- Spine lean: each spine bone turns a share of the lean around the bike's left-right axis
  (`_apply_lean`), matching the shoulder prediction used by the pose search.
- `reset_pose_each_frame = true` resets spine + limb bones each frame (switch off later
  if a Cascadeur/AnimationPlayer clip drives the body).

## Marker spheres (`show_markers`, on by default)

Unshaded, no-depth-test spheres drawn as children of the markers:

| Colour | Meaning |
|---|---|
| **Green** | Bike anchors — `Seat`, `HandGrip_L/R`, `Pedal_L/R` |
| **Red** | IK targets (where wrists/ankles should go) |
| **Blue** | Pole targets (elbow/knee direction) |

### Head and grip (added after the "hands fall short" fix)

- **Spine fallback**: if `spine_bones` is empty at startup, the script fills it with
  `Spine`, `Chest`, `UpperChest` (whichever exist) — an empty spine meant an upright
  torso and arms stretching straight, stopping ~20 cm short of the bar.
- **Head** (`Head` group): after the torso leans, the neck bones turn back by
  `lean · head_compensation` (default 0.75, `neck_bones = ["Neck", "Head"]`) so the rider
  looks down the trail instead of at his front wheel.
- **Hand orientation** (`Grip` group): with `auto_hand_orientation = true` the target
  hand basis is derived from the **finger bones** measured at rest
  (`_setup_grip` builds a `[fingers, palm normal, third axis]` frame from
  Index/Middle/Little proximal positions) — knuckles forward and `wrist_pitch_deg`
  (25°) down, palm on top of the bar, offset by `palm_thickness` (25 mm). This replaces
  the old fixed `hand_*_pose_deg` angles, which assumed arms hanging down while the
  character rests in a T-pose. If finger bones are missing it falls back to
  `hand_l/r_pose_deg` with a warning.
- **Finger curl** (`_curl_hand`, after the arm IK each frame): fingers close around the
  bar with per-joint angles `finger_curl_deg` (proximal/intermediate/distal =
  55/70/45°) and the thumb with `thumb_curl_deg` (25/25/20°).

## Exported groups (summary)

- **Bike anchors**: `seat_name`, `grip_l_name`, `grip_r_name`, `pedal_l_name`, `pedal_r_name`.
- **Rider bones**: `hips_bone`, `spine_bones[]` (lowest→highest; auto-filled if empty),
  4× (upper, lower, end).
- **Head**: `neck_bones`, `head_compensation`.
- **Grip**: `auto_hand_orientation`, `wrist_pitch_deg`, `palm_thickness`,
  `finger_curl_deg`, `thumb_curl_deg`.
- **Automatic pose settings**: `auto_pose`, `elbow_extension`, `knee_extension`.
- **Seated/standing ranges**: search boxes + preferred values for each pose.
- **Blending**: `standing_amount`, `auto_standing`, `standing_blend_speed`,
  `sprint_sway`, `extra_hips_offset`, `extra_lean_deg`.
- **Manual pose** (when `auto_pose = false`): `hips_offset`, `torso_lean_deg`.
- **Hands/feet**: `hand_offset`, `foot_offset`, `grip_hand_factor`,
  `hand_l/r_pose_deg`, `foot_l/r_pose_deg`.
- **Poles**: offsets + `pole_names`.
- **Options**: `reset_pose_each_frame`, `show_markers`, `print_report`.

## Tuning table (grip/lean problems and what to change)

| What you see | Change |
|---|---|
| Fingers go through the bar or don't close | `finger_curl_deg` (and `thumb_curl_deg`) |
| Bar sits inside or below the palm | `palm_thickness`, `grip_hand_factor` |
| Wrists look bent | `wrist_pitch_deg` |
| Too upright or too hunched | `seated_preferred_lean_deg` (try 40–55) |
| Hands still short of the bar | Check the log: `Out of reach: arms N mm` should be 0; then widen `seated_hips_fore_range` / `seated_lean_range_deg` or check arm vs. bike reach |

## Console reports

- Startup: limb lengths in mm, both solved poses with out-of-reach figures, a pose
  summary (`target distance / limb length` per limb), left/right side warnings.
- 1 Hz: `[RiderRig] wrist / ankle distance from the target in mm … (0 = reached)`.

## Relationship to other scripts

- Reads `Player` (transform, `state`, `CrankPivot`), the bike anchors (found with
  `player.find_child(name)` — names configured above), and `Input` (`pedal`).
- Writes **only** its own node transform and skeleton bone poses.
