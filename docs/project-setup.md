# Project Setup (`project.godot`)

All engine-level configuration lives in `project.godot`. This document describes every
setting the project actually relies on.

## Engine / application

```ini
config/name="Downhill"
config/features=PackedStringArray("4.8", "Forward Plus")
config/icon="res://icon.svg"
config_version=5
```

- **Godot 4** project (started on 4.7, the feature tag now says `4.8` after opening it in
  a newer editor). Rendering method: **Forward+**.
- Window stretch: `canvas_items` / `expand` (`[display]`), so the UI scales with the
  window while the 3D viewport fills it.

## Autoloads

```ini
[autoload]
PhantomCameraManager="*uid://duq6jhf6unyis"
```

The **PhantomCamera** addon's manager singleton is required by every `PhantomCamera3D`
(including `ThirdPersonCamera` under the Player). Without it the camera does nothing.

## Physics

```ini
[physics]
common/physics_ticks_per_second=120
3d/physics_engine="Jolt Physics"
```

- **120 Hz physics ticks.** The bike physics (suspension springs with k≈8800 N/m and
  damping≈450) is stiff; running at 60 Hz made the springs jittery. All game code lives
  in `_physics_process()` and is written for this rate (smoothing uses
  `1 - exp(-rate * delta)`, which is tick-rate independent).
- **Jolt Physics** as the 3D backend (faster and more stable than GodotPhysics for
  rigid bodies with custom forces).

> Note: there is **no project-wide physics interpolation** setting in `project.godot`.
> The only interpolation override is on the `Camera3D` node inside `player.tscn`
> (`physics_interpolation_mode = 1`), which stops the camera from interpolating so it
> tracks the PhantomCamera rig exactly.

## Rendering

```ini
[rendering]
rendering_device/driver.windows="d3d12"
```

Vulkan-style RenderingDevice on Windows is pinned to **D3D12** (chosen for the target
hardware — a GTX 950M, where D3D12 driver support is more reliable).

## Input map

All actions are keyboard-based (gamepad not wired up yet). Defined under `[input]`:

| Action | Key (physical) | Used by | Meaning |
|---|---|---|---|
| `pedal` | **W** | `player.gd`, `bike_visual.gd`, `rider_rig.gd` | Pedal / accelerate. Also drives the standing-pose blend while held on the ground, and turns the cranks visually. |
| `brake` | **S** | `player.gd` | Brake (split front/rear by `front_brake_share`). |
| `steer_left` | **A** | `player.gd` | Steer left / air yaw left. |
| `steer_right` | **D** | `player.gd` | Steer right / air yaw right. |
| `respawn` | **R** | `player.gd` | Teleport to the last safe position with zero velocity. |
| `jump` | **Space** | `player.gd` | Hold = preload suspension, release = pop jump (coyote time applies). |
| `lean_forward` | **Up arrow** | `player.gd` | Weight shift forward (ground) / nose-down torque (air). |
| `lean_back` | **Down arrow** | `player.gd` | Weight shift backward (ground) / nose-up torque (air). |

Not action-mapped but handled directly in code:

| Input | Where | Meaning |
|---|---|---|
| **Mouse move** | `player.gd::_input` | Orbits the third-person camera (yaw/pitch, pitch clamped ±90°) via `PhantomCamera3D.set_third_person_rotation_degrees()`. Mouse sensitivity `mouse_sensitivity = 0.1`. |
| **Esc** (`ui_cancel`) | `player.gd::_input` | Toggles mouse capture (`MOUSE_MODE_CAPTURED` ↔ `MOUSE_MODE_VISIBLE`). |
| **F3** | `bike_debug.gd::_unhandled_input` | Shows/hides the physics debug overlay. |

The mouse is captured in `player.gd::_ready()`.

## Editor plugins

```ini
[editor_plugins]
enabled=PackedStringArray(
  "res://addons/anthonyec.camera_preview/plugin.cfg",
  "res://addons/phantom_camera/plugin.cfg"
)
```

- **phantom_camera** — third-person camera rig (see above). Required at runtime.
- **anthonyec.camera_preview** — editor-only camera preview; harmless at runtime.

Also present in `addons/` but not enabled as editor plugins: `project-time-tracker`
(time-tracking dock), `godot_mcp_toolkit` (MCP integration for external agents).

## Git configuration (`.gitattributes`, `.gitignore`)

```gitattributes
* text=auto eol=lf
assets/terrain/*.glb        filter=lfs diff=lfs merge=lfs -text
assets/characters/*.glb     filter=lfs diff=lfs merge=lfs -text
```

- Large GLBs (character ~114 MB, terrain) are stored in **Git LFS**.
- Text files normalised to LF.
- `.gitignore` covers `.godot/` and `/android/`.
- **Deliberately untracked** (per standing instruction): `assets/terrain/` and
  `scenes/terrain_prototype.tscn`. The terrain scene is a 600+ MB working file with an
  embedded 25M-index ArrayMesh — it must never be committed.
