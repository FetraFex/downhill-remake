# `scripts/player.gd` — Core Physics

```
class_name Player
extends RigidBody3D
```

The single source of truth for the bike's motion. Everything else (bike model, rider
pose, debug overlay) *reads* this script's state; nothing writes back except the optional
`auto_calibrate` in `bike_visual.gd`.

## Signals

| Signal | Emitted when | Payload |
|---|---|---|
| `landed(quality, air_time)` | Wheels touch down after > 0.25 s airborne | `quality` = 1 − tilt/crash_tilt (1 = perfect landing), `air_time` in seconds |
| `crashed()` | Crash starts (tilt > `crash_tilt`, or frame contact) | — |
| `jumped(strength)` | Jump pop released | `strength` 0.35–1.0 (tap → full preload) |

*(Nothing connects to them yet — hooks for future audio/FX/telemetry.)*

## State machine

```
enum State { GROUNDED, AIRBORNE, CRASHED }
```

- **GROUNDED → AIRBORNE**: neither suspension pushes for `air_delay` (0.12 s) — filters
  out bumps. While grounded on both wheels with tilt < 0.3 rad, the current position/yaw
  are remembered as the **safe respawn point**.
- **GROUNDED → CRASHED**: `tilt_angle()` (angle between body up and ground normal) >
  `crash_tilt` (1.1 rad) after a 1 s grace period, **or** any physics body touches the
  `Frame` capsule (`body_entered` → `_on_body_entered`).
- **AIRBORNE → GROUNDED**: any suspension pushes; emits `landed()` if airborne > 0.25 s,
  crashes on a bad-tilt landing.
- **CRASHED → respawn** after `crash_time` (1.5 s) or immediately on `respawn` (R key).

`respawn()` teleports via `PhysicsServer3D.body_set_state` (transform + zero linear/
angular velocity), resets steer/jump state, enters `AIRBORNE` with a fresh 1 s grace,
and calls `reset_physics_interpolation()`.

## Per-frame flow (`_physics_process`, 120 Hz)

1. **`suspension(ray, radius, ray_to_hub)`** for front and rear → `front_force`,
   `rear_force`, `front_compression`, `rear_compression`.
2. **`update_state(delta)`** — state transitions, respawn input, safe-point recording.
   Returns early if `CRASHED`.
3. **Drive/steer input**:
   - `drive = pedal * pedal_force * clamp(1 − speed/pedal_max_speed)` (fades out at 10 m/s).
   - `steer_angle` eases toward `steer_input * max_steer / (1 + speed·steer_speed_factor)`
     with exponential smoothing (`steer_smoothing`) — steering gets lighter with speed.
4. **`tire_forces(...)`** per wheel — front gets steer + 60 % of braking, rear gets
   drive + 40 % braking, no rear steer.
5. **`balance()`** — virtual-rider lean into turns.
6. **`rider_pitch(delta)`** — fore/aft weight shift moving `center_of_mass`.
7. **`jump_control(delta)`** — preload + pop.
8. **`air_control()`** — only while `AIRBORNE`.
9. **Air drag** — `−v̂ · air_drag · speed²`.

## Suspension (`suspension`)

Classic raycast spring, applied at the ray's position:

```
compression = ray_to_hub − (distance_to_hit − wheel_radius)      # ≤ 0 → no force
point_vel   = linear_velocity + angular_velocity × (ray_pos − com_global)
force       = clamp(spring·compression + damping·(point_vel·down), 0, max_force)
apply_force(collision_normal · force, ray_pos − body_pos)
```

- `spring = 8800 N/m`, `damping = 450`, `max_force = 4500 N`, travel ≈ 0.2 m.
- Damping uses the **contact point's velocity**, not the body centre — this is what makes
  the spring behave correctly when the wheel hits a bump at speed.
- Force is applied along the *collision normal*, so it works on slopes.
- Returns the force so callers can treat "wheel loaded" as `force > 0`.

## Tire forces (`tire_forces`) — friction circle

For each wheel, in the contact plane:

- **forward** = body −Z projected onto the ground, rotated by the steer angle (front only);
  **right** = forward × normal.
- **Longitudinal**: `drive − sign(v_long)·(brake + rolling_coeff·load)`, with a fade below
  0.5 m/s so the force can't flip sign each frame at standstill.
- **Lateral**: `−(mass/2)·lateral_grip·v_side` — a strong damper against sideways slide
  (`lateral_grip = 20`).
- **Friction circle**: the combined vector is clamped to `friction · wheel_load`
  (`friction = 0.8`). Braking hard visibly reduces cornering grip and vice versa.
- No load or no contact ⇒ the tire pushes nothing.

## Balance (`balance`) — virtual rider

Only when a ground normal exists (not airborne):

```
lean    = clamp(atan2(speed · yaw_rate, gravity), ±max_lean)     # target lean into the turn
target_up = ground_normal rotated around forward by −lean
torque  = balance_stiffness·(body_up × target_up · forward) − balance_damping·roll_rate
apply_torque(forward · torque)
```

`balance_stiffness = 2500`, `balance_damping = 350`, `max_lean = 0.9 rad`. This is what
keeps the bike upright and leaning correctly without a rider ragdoll.

## Weight shift (`rider_pitch`)

Computes a target shift in `[-rider_travel, +rider_travel]` (±0.3 m):

- **auto reflex** (used when no manual input): `auto_pitch_stiffness·pitch +
  auto_pitch_damping·pitch_rate + slope_shift·slope` — nose up ⇒ weight forward;
  uphill ⇒ weight back.
- **manual**: `lean_forward` / `lean_back` axis, which overrides the reflex
  (`manual` wins, attenuated by `1 − |manual|`).
- Smoothed with `1 − exp(−rider_speed·delta)`, then applied as:

```
center_of_mass = _com_rest + Vector3(0, 0, −rider_shift · rider_mass_share)
```

(`rider_mass_share = 0.83` — moving the rider moves the combined COM by 83 % of the
distance.) Requires `center_of_mass_mode = CUSTOM` on the Player; `_ready()` warns
otherwise.

## Jump (`jump_control`)

Hold-to-charge, release-to-pop:

- While held on ground/coyote: `apply_central_force(−up · preload_force · charge)`,
  `charge` ramps 0→1 over `jump_charge_time` (0.6 s), `preload_force = 800 N`.
- On release: `strength = lerp(0.35, 1.0, charge)`; impulse direction = ground normal
  lerped 50 % toward world up; front wheel gets `pop_front_share` (0.6) of the impulse
  immediately, the rear wheel gets the rest after `pop_rear_delay` (0.08 s) — this is the
  "manual-then-pop" motion of a real bunny hop.
- `jump_coyote = 0.12 s`, `jump_cooldown = 0.3 s`.

## Air control (`air_control`)

- `lean_forward/lean_back` → pitch torque (`air_pitch_torque = 180`),
- `steer_left/right` → yaw torque (`air_yaw_torque = 60`),
- roll stabiliser: torque bringing body-up toward world-up around the forward axis
  (`air_roll_stiffness = 400`),
- `−angular_velocity · air_damping` (60) to cap rotation speed.

## Camera input (`_input`)

Mouse motion (while captured) orbits the PhantomCamera third person rotation; pitch is
clamped to ±90°; **Esc** toggles mouse capture. Uses
`pcam.set_third_person_rotation_degrees()` / `get_third_person_rotation_degrees()`.
