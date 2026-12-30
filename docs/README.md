# Downhill — Project Documentation

A free, open-source downhill MTB racing game in the spirit of *Downhill Domination* /
*Riders Republic*, built with **Godot 4** (Forward+, D3D12) and **Blender** for assets.

Repository: <https://github.com/FetraFex/downhill-remake>

## Contents

| Document | What it covers |
|---|---|
| [development-history.md](development-history.md) | How the project evolved: conversation log summary, commit timeline, key bugs and their fixes |
| [project-setup.md](project-setup.md) | `project.godot`: engine version, physics (120 Hz, Jolt), rendering, input map, plugins |
| [asset-pipeline.md](asset-pipeline.md) | Blender → glTF export rules: required node names, hierarchy, orientations, Git LFS |
| [scenes.md](scenes.md) | Scene tree of `main.tscn`, `player.tscn`, `bike.tscn`, `rider.tscn`, terrain prototype |
| [player-script.md](player-script.md) | `scripts/player.gd` — core bike physics (suspension, tires, balance, jump, crash) |
| [bike-visual-script.md](bike-visual-script.md) | `scripts/bike_visual.gd` — model follows physics (fork, swingarm, shock, wheels) |
| [rider-rig-script.md](rider-rig-script.md) | `scripts/rider_rig.gd` — automatic seated/standing poses + custom two-bone IK |
| [bike-debug-script.md](bike-debug-script.md) | `scripts/bike_debug.gd` — F3 debug overlay for rays, hubs, loads, COM |
| [architecture.md](architecture.md) | How the scripts relate: data flow, node ownership, execution order, signals |

## Quick architecture

One `RigidBody3D` ("Player") owns all physics: two downward `RayCast3D`s act as wheel
suspension, tire forces are computed from contact-point velocities with a friction-circle
grip budget, and a virtual-rider PD controller keeps the bike upright. Everything visible
is a child that *reads* the physics state each frame:

```
Player (RigidBody3D, scripts/player.gd)
├── Bike            (instance of bike.tscn,  scripts/bike_visual.gd)
├── Rider           (instance of rider.tscn, scripts/rider_rig.gd)
├── BikeDebug       (MeshInstance3D,         scripts/bike_debug.gd)
├── FrontSuspension / RearSuspension (RayCast3D)
├── Frame           (CollisionShape3D — capsule, used for crash detection)
├── Camera3D + PhantomCameraHost
├── ThirdPersonCamera (PhantomCamera3D) + FollowCamera (Node3D pivot)
```

There is intentionally **no coupling back**: the visual scripts never write into the
physics body (except `bike_visual.gd`'s optional `auto_calibrate`, which only copies
*measured* wheel numbers into the Player at startup).

## Development environment

- **Godot 4** — `project.godot` currently declares feature tag `4.8` (project started on 4.7).
- **Blender 4.2** — source of `assets/models/bikes/Bike.glb` and the character GLB.
- **Cascadeur** — planned for rider animations (not yet wired in).
- Hardware context: developed on a GTX 950M, hence the light-weight debug tooling
  (ImmediateMesh overlay instead of editor gizmos).
