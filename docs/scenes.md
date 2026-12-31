# Scene Structure

```
scenes/
├── main.tscn               — playable test level (World)
├── player.tscn             — the bike + physics body + camera + rider instance
├── bike.tscn               — the imported Bike.glb with bike_visual.gd on its root
├── rider.tscn              — the imported character GLB with rider_rig.gd on its root
├── bike_old.tscn           — legacy bike scene (kept for reference)
└── terrain_prototype.tscn  — huge procedural terrain test (UNTRACKED, do not commit)
```

## `main.tscn` — the test level

```
World (Node3D)
├── DirectionalLight3D            (shadows on)
│   └── WorldEnvironment          (ProceduralSky, background = sky)
├── StaticBody3D                  — flat 100×0.1×100 m floor
│   ├── MeshInstance3D            (BoxMesh, triplanar TemplateGrid texture, y = −0.05)
│   └── CollisionShape3D          (BoxShape3D, SAME size and position as the mesh)
├── Player  (instance of player.tscn, y ≈ 0.149)
│   └── inertia = Vector3(45, 10, 22)   ← overridden here, not in player.tscn
└── StaticBody3D2                 — a prism ramp to test slopes/jumps
    ├── MeshInstance3D            (PrismMesh)
    └── CollisionShape3D          (BoxShape3D)
```

**Rule learned the hard way:** the floor's mesh and collision shape must have identical
transforms — a mismatch made the wheels sink into (or float above) the visual floor
(commit `9136b21`).

## `player.tscn` — the heart of the game

Root node and its children:

| Node | Type | Key properties |
|---|---|---|
| **Player** | `RigidBody3D` + `player.gd` | `mass = 83`, `center_of_mass_mode = 1` (**Custom** — required for the weight-shift system; the script warns if it isn't), `can_sleep = false`, `contact_monitor = true`, `max_contacts_reported = 4` (bodies touching the frame capsule → crash). Exports: `front`/`rear` node paths, `front_wheel_radius = 0.36`, `front_ray_to_hub = 0.04`, `rear_wheel_radius = 0.33`, `rear_ray_to_hub = 0.07` |
| ├─ **Bike** | instance of `bike.tscn` | `player = NodePath("..")` — auto-finds the Player otherwise |
| ├─ **Rider** | instance of `rider.tscn` | rotated 180° on Y to face −Z; `player` assigned; **all bone names filled in the Inspector** (see below) |
| ├─ **BikeDebug** | `MeshInstance3D` + `bike_debug.gd` | F3 overlay |
| ├─ **FrontSuspension** | `RayCast3D` | at `(−0.004, 0.4, −0.576)`, `target_position = (0, −0.42, 0)` — the front wheel contact probe |
| ├─ **RearSuspension** | `RayCast3D` | at `(−0.012, 0.4, 0.601)`, `target_position = (0, −0.421, 0)` — the rear wheel contact probe |
| ├─ **Frame** | `CollisionShape3D` | CapsuleShape3D (r = 0.15, h ≈ 0.638), lying along Z at y ≈ 0.655 — **not** used for riding, only for crash-on-contact detection |
| ├─ **Camera3D** | `Camera3D` | `top_level = true`, `physics_interpolation_mode = 1`, at `(0, 1.08, 2.65)` |
| │   └─ **PhantomCameraHost** | node + script | process priority 300 (runs last) |
| ├─ **ThirdPersonCamera** | `PhantomCamera3D` | `follow_mode = 6` (spring-arm), `follow_target = ../FollowCamera`, `follow_damping`, `follow_distance = 2.5`, `spring_length = 2.5` |
| └─ **FollowCamera** | `Node3D` | pivot at `(0, 1.08, 0.147)` — mouse orbit rotates *this* indirectly via PhantomCamera's third-person rotation |

### Rider bone bindings (set in `player.tscn` on the Rider instance)

```
hips_bone   = "Hips"
upper_arm_l = "LeftUpperArm"   lower_arm_l = "LeftLowerArm"   hand_l = "LeftHand"
upper_arm_r = "RightUpperArm"  lower_arm_r = "RightLowerArm"  hand_r = "RightHand"
upper_leg_l = "LeftUpperLeg"   lower_leg_l = "LeftLowerLeg"   foot_l = "LeftFoot"
upper_leg_r = "RightUpperLeg"  lower_leg_r = "RightLowerLeg"  foot_r = "RightFoot"
grip_l_name = "HandGrip_R"     ← NOTE: swapped! The rider instance is rotated 180°,
grip_r_name = "HandGrip_L"        so the rider's LEFT hand reaches the bike's RIGHT grip.
```

> **Note on `spine_bones`:** the field is currently *cleared* on the Rider instance.
> `rider_rig.gd` handles this: if `spine_bones` is empty it falls back to the bones
> `Spine`, `Chest`, `UpperChest` (whichever exist) and prints
> `[RiderRig] spine_bones was empty, using: …`. Without any spine bones the torso stays
> upright and the hands cannot reach the bar. `hips_offset = (0, 0.1, 0)` is also set on
> the instance (used only when **Auto Pose** is off).

## `bike.tscn`

```
Bike (root, instance of assets/models/bikes/Bike.glb, has bike_visual.gd)
├── BikeRoot            ← 180° Y rotation (model faces −Z)
└── Pedal_R (Marker3D)  ← anchor added in-scene under BikeRoot/CrankPivot/RightPedal
```

Most pivots/anchors come from inside the GLB; `Pedal_R` is an in-scene marker so the
foot IK target follows the crank. The `player` export points at `NodePath("..")`.

## `rider.tscn`

```
Rider (instance of assets/characters/character_1.glb, has rider_rig.gd)
└── root/GeneralSkeleton   (skeleton export — bound via `skeleton = NodePath("root/GeneralSkeleton")`)
```

Bone names are **not** stored here — they are set on the Rider instance inside
`player.tscn` (so the same `rider.tscn` could be reused with a differently-bound
character).

## `terrain_prototype.tscn` — UNTRACKED

- A 600+ MB scene (`format=4`) embedding a 25-million-index `ArrayMesh` generated from
  `assets/terrain/Prototype_1.glb`, plus an instance of `player.tscn`.
- **Must stay uncommitted** (standing instruction). There is also a stray
  `terrain_prototype.tscn*.tmp` (0 bytes) from the editor — safe to delete, also
  untracked.
