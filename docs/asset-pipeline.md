# Asset Pipeline — Blender → glTF → Godot

Source assets are authored in **Blender 4.2** and exported as **glTF 2.0 (.glb)** into
`assets/`. The glTF import is Godot's built-in scene importer; nothing is re-authored in
Godot except a few added `Marker3D` anchors.

## Export rules (the contract)

### 1. Node names are the API

`bike_visual.gd` and `rider_rig.gd` find parts **by node name**. The Blender model must
contain nodes (empties or objects) with exactly these names:

**Driven by `bike_visual.gd` (bike model):**

| Node | Role | Special requirements |
|---|---|---|
| `SteeringPivot` | Head-tube axis; handlebar turn | Its local axis closest to vertical becomes the steer axis |
| `FrontWheelPivot` | Slides up the fork with compression | Must be positioned so sliding it along the fork dir raises the hub |
| `FrontWheel` | Front wheel spin + radius measurement | Origin = hub; must be a descendant of `FrontWheelPivot` |
| `SwingarmPivot` | Main pivot the rear arm rotates about | **Must sit at the frame pivot, NOT at the rear hub** (arm length > 0.15 m, offset > 0.02 m, otherwise the script falls back to translating the rear end) |
| `RearWheelPivot` | Rear-wheel contact correction | — |
| `RearWheel` | Rear wheel spin + radius measurement | Origin = hub; must hang **below** `SwingarmPivot` in the hierarchy |
| `CrankPivot` | Crank rotation | — |
| `LeftPedal` / `RightPedal` | Pedal spin (counter-rotates so pedals stay level) | — |
| `ShockBody` | Shock upper eyelet | **Origin at the UPPER eyelet** |
| `ShockShaftPivot` | Shock lower eyelet, slides into the body | **Origin at the LOWER eyelet**; shaft slides along the line between the two origins |

**Anchors read by `rider_rig.gd` (found anywhere under the Player):**

| Node | Role |
|---|---|
| `Seat` | Hips placement reference for both poses |
| `HandGrip_L` / `HandGrip_R` | Hand IK targets (bar ends) |
| `Pedal_L` / `Pedal_R` | Foot IK targets — parent them under `LeftPedal`/`RightPedal` (or `CrankPivot` children) so they rotate with the crank |
| `CrankPivot` | Read directly for sprint-sway and pedal-bottom calculations |

> `_find_part()` tolerates capitalisation/underscore differences (exact match first,
> then case-insensitive ignoring `_`), but a *missing* part prints
> `[BikeVisuals] PART NOT FOUND: …` plus the list of names that really exist. **A node
> named `"SwingarmPivot "` with a trailing space once broke the whole rear end** — always
> check the output log after re-importing.

### 2. Orientation

- The bike and rider models must face **-Z** in Godot (Godot's forward direction).
- If the export comes out facing +Z, rotate the instance 180° on Y in the scene
  (`bike.tscn` does this on `BikeRoot`; `player.tscn` does it on the `Rider` instance).
- `BikeVisuals` derives all its axes (steer axis, fork direction, swingarm plane, spin
  axes) from the model's actual transforms at `_ready()`, so it does not assume a fixed
  axis — but the *hierarchy* must still be right (see table).

### 3. Hierarchy requirements

```
Bike (root, has bike_visual.gd)
└── BikeRoot                      ← rotated 180° on Y so the model faces -Z
    ├── SteeringPivot
    │   └── FrontWheelPivot
    │       └── FrontWheel
    ├── SwingarmPivot             ← at the FRAME pivot
    │   ├── SwingArm mesh
    │   └── RearWheelPivot
    │       └── RearWheel
    ├── CrankPivot
    │   ├── LeftPedal  → Pedal_L (anchor)
    │   └── RightPedal → Pedal_R (anchor)
    ├── ShockBody                 ← upper eyelet
    ├── ShockShaftPivot           ← lower eyelet
    └── Seat, HandGrip_L, HandGrip_R   ← anchors (anywhere under the root)
```

At startup `bike_visual.gd` prints a hierarchy sanity check:

```
[BikeVisuals] HIERARCHY: RearWheel is at … | is it below SwingarmPivot? … | is the SwingArm mesh below SwingarmPivot? …
```

and runs `_self_test_swingarm()`: it rotates the arm by −10° for one instant and reports
how far the hub moved — if it moved 0 mm, the wheel does not hang from the pivot.

### 4. Measurements are taken from the model, not typed in

On `_ready()`, `bike_visual.gd` measures:
- **wheel radius** = distance from the wheel origin down to the tire's lowest point,
  computed in the wheel's own space (a tilted fork must not inflate the bounding box),
- **`ray_to_hub`** = distance from the suspension ray start down to the hub along the ray,
- **swingarm geometry** (arm length, angle, rest hub position).

With `print_report = true` (default) it prints the measured values next to the values
configured on the Player, e.g.:

```
[BikeVisuals] FRONT wheel: tire bottom is 0.360 m below the wheel origin (Player.front_wheel_radius = 0.360) | hub is 0.040 m below the ray start (Player.front_ray_to_hub = 0.040)
```

If the numbers disagree, either fix them in the Inspector or set `auto_calibrate = true`
to copy the measured values into the Player at startup.

### 5. Export settings

- glTF 2.0, `.glb` (single file), default Y-up conversion.
- Export **empties** (Godot imports them as `Node3D`) — they are the anchors/pivots.
- For the rider character: keep the skeleton and finger bones (finger bones are used to
  measure the wrist→knuckles vector for palm placement; without them the wrist goes on
  the grip instead of the palm, with a warning).
- Textures are exported alongside; Godot creates `.import` files (tracked in git).

## Files

| Asset | Path | Notes |
|---|---|---|
| Bike | `assets/models/bikes/Bike.glb` | Pivots/anchors per the table above |
| Rider character | `assets/characters/character_1.glb` | Skeleton `root/GeneralSkeleton`, bones `Hips`, `Spine…`, `Left/RightUpperArm`, … — **tracked via Git LFS** |
| Terrain | `assets/terrain/Prototype_1.glb` | **Untracked** (standing instruction), LFS rule exists for it |
| Prototype textures | `assets/textures/prototype/…` | Kenney-style grid textures for the test floor |

## Planned: Cascadeur

Rider animations (tricks, jumps, celebrations) are planned to be authored in
**Cascadeur** and played on top of the IK base pose (`reset_pose_each_frame` would be
switched off so an `AnimationPlayer` can drive the body). Not yet implemented.
