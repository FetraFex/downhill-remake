class_name RiderRig
extends Node3D
## Rider on the bike, version 4 (Godot 4.7).
##
## 1. AUTOMATIC POSES: at startup the script solves TWO key poses, SEATED and STANDING (sprint / attack), by searching
##    the hip position and the spine lean that let both hands reach the grips and both feet reach the pedals, using
##    the REAL bone lengths of your rider and the REAL positions of your bike's markers.
## 2. POSE BLENDING: `standing_amount` (0 = seated, 1 = standing) blends the two poses at runtime. It can be driven by
##    the game (auto_standing: standing while the pedal button is held) or ANIMATED with an AnimationPlayer, like any
##    property. `extra_hips_offset` and `extra_lean_deg` are added on top, for tricks and crouches.
## 3. BUILT-IN TWO-BONE IK: a small analytic solver sets the arm and leg bone poses every physics frame, so hands and
##    feet always follow the grips and pedals, and it prints how far each wrist / ankle is from its target.
##
## Attach to the ROOT of Rider.tscn. Rider.tscn is a child of the Player, next to the bike model. The rider must
## face -Z like the bike (rotate the Rider instance 180 degrees on Y if not). Fill in the bone names below; if a
## name is wrong the script prints the list of real bone names and stops.

@export var player: Player
@export var skeleton: Skeleton3D      # found automatically if empty

@export_group("Bike anchors (names of the empties in the bike model)")
@export var seat_name := "Seat"
@export var grip_l_name := "HandGrip_L"
@export var grip_r_name := "HandGrip_R"
@export var pedal_l_name := "Pedal_L"
@export var pedal_r_name := "Pedal_R"

@export_group("Rider bones (the character's LEFT must match HandGrip_L / Pedal_L)")
@export var hips_bone := ""
@export var spine_bones: PackedStringArray = []   # from the lowest to the highest, for example spine, chest
@export var upper_arm_l := ""
@export var lower_arm_l := ""
@export var hand_l := ""
@export var upper_arm_r := ""
@export var lower_arm_r := ""
@export var hand_r := ""
@export var upper_leg_l := ""
@export var lower_leg_l := ""
@export var foot_l := ""
@export var upper_leg_r := ""
@export var lower_leg_r := ""
@export var foot_r := ""

@export_group("Head")
@export var neck_bones: PackedStringArray = ["Neck", "Head"]
@export_range(0.0, 1.0) var head_compensation := 0.75          # how much of the lean the neck cancels, so the rider looks ahead

@export_group("Grip (needs finger bones with Godot humanoid names)")
@export var auto_hand_orientation := true          # compute the hand orientation from the finger bones (ignores hand_*_pose_deg)
@export var wrist_pitch_deg := 25.0                # how far the knuckles point down from horizontal
@export var palm_thickness := 0.025                # from the hand bone to the centre of the bar, toward the palm (m)
@export var finger_curl_deg := Vector3(55.0, 70.0, 45.0)   # proximal, intermediate, distal
@export var thumb_curl_deg := Vector3(25.0, 25.0, 20.0)    # metacarpal, proximal, distal

@export_group("Automatic pose settings")
@export var auto_pose := true
@export var elbow_extension := 0.88        # wanted wrist distance from the shoulder, as a fraction of the arm length (1 = straight)
@export var knee_extension := 0.93         # same for the leg, with the pedal at the BOTTOM of the stroke

@export_group("Seated pose (normal pedalling): hips stay close to the seat")
@export var seated_hips_up_range := Vector2(0.0, 0.06)          # above the seat marker (m)
@export var seated_hips_fore_range := Vector2(-0.06, 0.08)      # fore-aft from the seat marker (m, negative = forward)
@export var seated_lean_range_deg := Vector2(25.0, 85.0)
@export var seated_preferred_lean_deg := 55.0
@export var seated_preferred_hips := Vector2(0.03, 0.0)         # (up, fore) the rider likes

@export_group("Standing pose (sprint, attack position)")
@export var standing_hips_up_range := Vector2(0.10, 0.45)
@export var standing_hips_fore_range := Vector2(-0.30, 0.15)
@export var standing_lean_range_deg := Vector2(20.0, 80.0)
@export var standing_preferred_lean_deg := 45.0
@export var standing_preferred_hips := Vector2(0.25, -0.05)

@export_group("Pose blending and tricks")
@export_range(0.0, 1.0) var standing_amount := 0.0              # 0 = seated, 1 = standing. Can be animated.
@export var auto_standing := true                               # standing while the pedal button is held on the ground
@export var standing_blend_speed := 4.0                         # how fast it stands up / sits down (1 per second)
@export var sprint_sway := 0.03                                 # sideways hip sway (m) toward the pedal that is down, while standing
@export var extra_hips_offset := Vector3.ZERO                   # added on top of the pose (bike space), for tricks and crouches
@export var extra_lean_deg := 0.0                               # added on top of the spine lean

@export_group("Manual pose (only when auto_pose is off)")
@export var hips_offset := Vector3(0.0, 0.12, 0.0)              # from the seat marker, in bike space (x right, y up, z back)
@export var torso_lean_deg := 35.0

@export_group("Hands and feet")
@export var hand_offset := Vector3.ZERO               # fine tuning from the grip marker to the palm, in the MARKER's own axes
@export var foot_offset := Vector3(0.0, 0.10, 0.0)    # from the pedal marker to the ankle, in the MARKER's own axes
@export var grip_hand_factor := 0.7                   # how far along wrist -> knuckles the bar sits in the hand (0 = wrist, 1 = knuckles)
## Orientation in BIKE terms, starting from the rest pose: x = pitch (fingers forward +), y = yaw, z = roll (palm).
## Start values assume fingers pointing down and palms facing the thighs in the rest pose.
@export var hand_l_pose_deg := Vector3(90.0, 0.0, -90.0)
@export var hand_r_pose_deg := Vector3(90.0, 0.0, 90.0)
@export var foot_l_pose_deg := Vector3.ZERO           # feet keep their standing orientation relative to the pedal
@export var foot_r_pose_deg := Vector3.ZERO

@export_group("Pole targets (which way knees and elbows point)")
## Poles are placed from the HIP / SHOULDER joint, in bike space. To place them by hand, add Marker3D nodes with the
## names below anywhere under the Player and move them in the editor: they are then used automatically.
@export var knee_pole_forward := 0.6
@export var knee_pole_out := 0.12
@export var elbow_pole_out := 0.4
@export var elbow_pole_down := 0.1
@export var elbow_pole_back := 0.0
@export var pole_names := PackedStringArray(["ElbowPole_L", "ElbowPole_R", "KneePole_L", "KneePole_R"])

@export_group("Options")
@export var reset_pose_each_frame := true   # start each frame from the rest pose (switch off later if an animation drives the body)
@export var show_markers := true            # spheres: red = wrist / ankle targets, green = grip / pedal markers, blue = poles
@export var print_report := true

var _chains: Array = []                  # [upper, middle, end] bone names: arm L, arm R, leg L, leg R
var _bones: Array = []                   # the same as bone indices (PackedInt32Array)
var _hips_idx := -1
var _spine_idx: Array[int] = []
var _anchors: Array[Node3D] = []         # grip L, grip R, pedal L, pedal R
var _seat_player := Vector3.ZERO         # seat marker in the Player's space
var _len1: Array[float] = []             # upper bone length of each limb (skeleton space)
var _len2: Array[float] = []             # lower bone length
var _palm_local: Array[Vector3] = []     # wrist -> knuckles, in the hand bone's own rest axes (hands)
var _rest_end_basis: Array[Basis] = []   # hand / foot orientation at rest, in the Player's space
var _anchor_rest: Array[Basis] = []      # grip / pedal orientation at rest, in the Player's space
var _user_poles: Array[Node3D] = []
var _targets: Array[Marker3D] = []
var _poles: Array[Marker3D] = []
var _lean_deg := 0.0
var _neck_idx: Array[int] = []
var _hand_frame: Array[Basis] = []       # [fingers, palm normal, third axis] in each hand bone's rest axes
var _hand_ok: Array[bool] = [false, false]
var _fingers: Array = [[], []]           # per hand: chains of finger bone indices, thumb excluded
var _thumbs: Array = [[], []]            # per hand: thumb bone indices
var _crank: Node3D
var _seated: Dictionary = {}
var _standing: Dictionary = {}
var _pole_offset: Array[Vector3] = []    # pole position relative to the limb's root joint (hip / shoulder), in the Player's space
# data of the pose solver (measured once on the rest pose)
var _s_rel_spine: Array[Vector2] = []
var _s_rel_shoulder: Array[Vector2] = []
var _s_shoulder_x: Array[float] = []
var _s_rel_hip_joint: Array[Vector3] = []
var _s_wrists: Array[Vector3] = []
var _s_ankles_low: Array[Vector3] = []
var _errors := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _report_timer := 1.0


func _ready() -> void:
	process_physics_priority = 10        # run after the bike has moved this frame

	if player == null:
		var n := get_parent()
		while n != null and not (n is Player):
			n = n.get_parent()
		player = n as Player
	if player == null:
		push_error("RiderRig: the rider must be below the Player node.")
		set_physics_process(false)
		return

	if skeleton == null:
		var found := find_children("*", "Skeleton3D", true, false)
		if found.is_empty():
			push_error("RiderRig: no Skeleton3D found in the rider.")
			set_physics_process(false)
			return
		skeleton = found[0] as Skeleton3D

	# Without spine bones the torso stays upright and the hands cannot reach the grips.
	if spine_bones.is_empty():
		for candidate in ["Spine", "Chest", "UpperChest"]:
			if skeleton.find_bone(candidate) >= 0:
				spine_bones.append(candidate)
		print("[RiderRig] spine_bones was empty, using: ", ", ".join(spine_bones))

	# 1. Check every bone name; if one is wrong, show the real names and stop.
	_chains = [
		[upper_arm_l, lower_arm_l, hand_l], [upper_arm_r, lower_arm_r, hand_r],
		[upper_leg_l, lower_leg_l, foot_l], [upper_leg_r, lower_leg_r, foot_r],
	]
	var needed: Array[String] = [hips_bone]
	for c in _chains:
		for bone_name in c:
			needed.append(bone_name)
	for bone_name in spine_bones:
		needed.append(bone_name)
	var all_ok := true
	for bone_name in needed:
		if skeleton.find_bone(bone_name) < 0:
			all_ok = false
			print("[RiderRig] bone not found: '%s'" % bone_name)
	if not all_ok:
		var names := PackedStringArray()
		for b in skeleton.get_bone_count():
			names.append(skeleton.get_bone_name(b))
		print("[RiderRig] The bones that really exist: ", ", ".join(names))
		set_physics_process(false)
		return
	if spine_bones.is_empty():
		push_warning("RiderRig: spine_bones is empty, the torso cannot lean.")

	_hips_idx = skeleton.find_bone(hips_bone)
	for bone_name in spine_bones:
		_spine_idx.append(skeleton.find_bone(bone_name))
	for i in 4:
		_bones.append(PackedInt32Array([
			skeleton.find_bone(_chains[i][0]), skeleton.find_bone(_chains[i][1]), skeleton.find_bone(_chains[i][2])]))

	# 2. Find the anchors on the bike.
	var seat := player.find_child(seat_name, true, false) as Node3D
	if seat == null:
		push_error("RiderRig: anchor not found: " + seat_name)
		set_physics_process(false)
		return
	_seat_player = player.to_local(seat.global_position)
	_crank = player.find_child("CrankPivot", true, false) as Node3D
	for anchor_name in [grip_l_name, grip_r_name, pedal_l_name, pedal_r_name]:
		var anchor := player.find_child(anchor_name, true, false) as Node3D
		if anchor == null:
			push_error("RiderRig: anchor not found: " + anchor_name)
			set_physics_process(false)
			return
		_anchors.append(anchor)
		if show_markers:
			_add_marker_visual(anchor, Color(0.2, 0.9, 0.3))

	# 3. Measure the rider: limb lengths and the wrist-to-knuckles vector of each hand.
	for i in 4:
		var ga := skeleton.get_bone_global_pose(_bones[i][0])
		var gb := skeleton.get_bone_global_pose(_bones[i][1])
		var gc := skeleton.get_bone_global_pose(_bones[i][2])
		_len1.append(ga.origin.distance_to(gb.origin))
		_len2.append(gb.origin.distance_to(gc.origin))
		if print_report:
			print("[RiderRig] limb %d (%s > %s > %s): upper %.0f mm, lower %.0f mm" % [
				i, _chains[i][0], _chains[i][1], _chains[i][2], _len1[i] * 1000.0, _len2[i] * 1000.0])
	for i in 2:
		var hand_idx: int = _bones[i][2]
		var kids := skeleton.get_bone_children(hand_idx)
		if kids.is_empty():
			_palm_local.append(Vector3.ZERO)
			push_warning("RiderRig: the hand bone has no child (finger) bones, the wrist will be put on the grip.")
		else:
			var rest_hand := skeleton.get_bone_global_rest(hand_idx)
			var sum := Vector3.ZERO
			for k in kids:
				sum += skeleton.get_bone_global_rest(k).origin
			var knuckles := sum / kids.size()
			_palm_local.append(rest_hand.basis.orthonormalized().inverse() * (knuckles - rest_hand.origin))

	_setup_grip()

	# 4. Poles placed by hand, if any.
	for i in 4:
		var user_pole: Node3D = null
		if i < pole_names.size():
			user_pole = player.find_child(pole_names[i], true, false) as Node3D
		_user_poles.append(user_pole)

	# 5. Remember the REST orientation of each hand / foot and of its anchor (Player's space).
	var skel_to_player := player.global_basis.orthonormalized().inverse() * skeleton.global_basis.orthonormalized()
	for i in 4:
		_rest_end_basis.append((skel_to_player * skeleton.get_bone_global_pose(_bones[i][2]).basis).orthonormalized())
		_anchor_rest.append((player.global_basis.orthonormalized().inverse() * _anchors[i].global_basis).orthonormalized())

	# 6. Marker nodes (positions are set every frame).
	for i in 4:
		var target := Marker3D.new()
		target.name = "IKTarget%d" % i
		add_child(target)
		_targets.append(target)
		var pole := Marker3D.new()
		pole.name = "IKPole%d" % i
		add_child(pole)
		_poles.append(pole)
		if show_markers:
			_add_marker_visual(target, Color(1.0, 0.2, 0.2))
			_add_marker_visual(pole, Color(0.3, 0.5, 1.0))

	# 7. Solve the two key poses (seated and standing), then place the rider with the current blend.
	if auto_pose:
		_prepare_solver()
		_seated = _search_pose(seated_hips_up_range, seated_hips_fore_range, seated_lean_range_deg, seated_preferred_lean_deg, seated_preferred_hips)
		_standing = _search_pose(standing_hips_up_range, standing_hips_fore_range, standing_lean_range_deg, standing_preferred_lean_deg, standing_preferred_hips)
		_report_pose("SEATED", _seated)
		_report_pose("STANDING", _standing)
	else:
		_seated = {"hips": hips_offset, "lean": torso_lean_deg}
		_standing = _seated
	_update_pose_state(0.0)
	_apply_lean(_lean_deg)

	# 8. Poles: offsets from the hip / shoulder joint (they follow the joint when the rider stands up).
	for i in 4:
		var root_p := _bone_pos_player(_bones[i][0])
		var side := signf(root_p.x) if absf(root_p.x) > 0.001 else 1.0
		var anchor_side := signf(player.to_local(_anchors[i].global_position).x)
		if anchor_side != 0.0 and anchor_side != side:
			push_warning("RiderRig: limb %d is on the opposite side of its anchor. Check the left/right bone names, and that the rider faces -Z." % i)
		if i < 2:
			_pole_offset.append(Vector3(side * elbow_pole_out, -elbow_pole_down, elbow_pole_back))
		else:
			_pole_offset.append(Vector3(side * knee_pole_out, 0.0, -knee_pole_forward))

	_pose_rider()
	if print_report:
		_print_summary()


func _physics_process(delta: float) -> void:
	_update_pose_state(delta)
	_pose_rider()
	if print_report:
		_report_timer -= delta
		if _report_timer <= 0.0:
			_report_timer = 1.0
			print("[RiderRig] wrist / ankle distance from the target in mm (hand L, hand R, foot L, foot R): %.0f, %.0f, %.0f, %.0f   (0 = reached, more = the target is out of reach)" % [
				_errors[0] * 1000.0, _errors[1] * 1000.0, _errors[2] * 1000.0, _errors[3] * 1000.0])


# ------------------------------------------------------------------ pose every frame

func _pose_rider() -> void:
	if reset_pose_each_frame:
		for idx in _neck_idx:
			skeleton.reset_bone_pose(idx)
		for hand in 2:
			for chain in _fingers[hand]:
				for idx in chain:
					skeleton.reset_bone_pose(idx)
			for idx in _thumbs[hand]:
				skeleton.reset_bone_pose(idx)
		for idx in _spine_idx:
			skeleton.reset_bone_pose(idx)
		for i in 4:
			for k in 3:
				skeleton.reset_bone_pose(_bones[i][k])
	_apply_lean(_lean_deg)

	var to_skel := skeleton.global_transform.affine_inverse() * player.global_transform
	for i in 4:
		_errors[i] = _solve_limb(i, to_skel)
	for hand in 2:
		_curl_hand(hand)
	_update_markers()


## Lean the spine forward: every spine bone turns a share of the lean around the bike's left-right axis.
func _apply_lean(lean_deg: float) -> void:
	if _spine_idx.is_empty():
		return
	var axis := (skeleton.global_transform.basis.orthonormalized().inverse() * player.global_basis * Vector3.RIGHT).normalized()
	var step := -deg_to_rad(lean_deg) / _spine_idx.size()      # negative = forward
	for idx in _spine_idx:
		var g := skeleton.get_bone_global_pose(idx)
		g.basis = Basis(axis, step) * g.basis
		skeleton.set_bone_global_pose(idx, g)

	# The neck turns back so that the rider keeps looking down the trail.
	if _neck_idx.is_empty():
		return
	var back := deg_to_rad(lean_deg) * head_compensation / _neck_idx.size()
	for idx in _neck_idx:
		var g := skeleton.get_bone_global_pose(idx)
		g.basis = Basis(axis, back) * g.basis
		skeleton.set_bone_global_pose(idx, g)


# ------------------------------------------------------------------ grip

## Finds the neck and finger bones and measures, for each hand, where the fingers point and where the palm faces.
func _setup_grip() -> void:
	for bone_name in neck_bones:
		var idx := skeleton.find_bone(bone_name)
		if idx >= 0:
			_neck_idx.append(idx)

	_hand_frame = [Basis.IDENTITY, Basis.IDENTITY]
	for hand in 2:
		var hand_name: String = _chains[hand][2]
		var prefix := hand_name.trim_suffix("Hand")     # "Left" or "Right"
		for finger in ["Index", "Middle", "Ring", "Little"]:
			var chain: Array[int] = []
			for part in ["Proximal", "Intermediate", "Distal"]:
				var idx := skeleton.find_bone(prefix + finger + part)
				if idx >= 0:
					chain.append(idx)
			_fingers[hand].append(chain)
		for part in ["Metacarpal", "Proximal", "Distal"]:
			var idx := skeleton.find_bone(prefix + "Thumb" + part)
			if idx >= 0:
				_thumbs[hand].append(idx)

		var index := skeleton.find_bone(prefix + "IndexProximal")
		var middle := skeleton.find_bone(prefix + "MiddleProximal")
		var little := skeleton.find_bone(prefix + "LittleProximal")
		if index < 0 or middle < 0 or little < 0:
			push_warning("RiderRig: finger bones not found for %s, using hand_*_pose_deg and no finger curl." % hand_name)
			continue

		var rest_hand := skeleton.get_bone_global_rest(_bones[hand][2])
		var inv := rest_hand.basis.orthonormalized().inverse()
		_palm_local[hand] = inv * (skeleton.get_bone_global_rest(middle).origin - rest_hand.origin)
		var fingers_dir := _palm_local[hand].normalized()
		var across := (inv * (skeleton.get_bone_global_rest(index).origin - skeleton.get_bone_global_rest(little).origin)).normalized()
		# Mirrored hands need the opposite cross product to get the palm side.
		var normal := fingers_dir.cross(across) if hand == 0 else across.cross(fingers_dir)
		normal = normal.normalized()
		_hand_frame[hand] = Basis(fingers_dir, normal, fingers_dir.cross(normal))
		_hand_ok[hand] = true


## Closes the fingers around the bar. Called after the arm IK.
func _curl_hand(hand: int) -> void:
	if not _hand_ok[hand]:
		return
	var hand_basis := skeleton.get_bone_global_pose(_bones[hand][2]).basis.orthonormalized()
	var fingers_dir := hand_basis * _hand_frame[hand].x
	var normal := hand_basis * _hand_frame[hand].y
	var axis := fingers_dir.cross(normal).normalized()      # turns the fingers toward the palm

	for chain in _fingers[hand]:
		for k in chain.size():
			_turn_bone(chain[k], axis, deg_to_rad(finger_curl_deg[k]))

	var thumb: Array = _thumbs[hand]
	if thumb.size() < 2:
		return
	var thumb_dir := (skeleton.get_bone_global_pose(thumb[1]).origin - skeleton.get_bone_global_pose(thumb[0]).origin).normalized()
	var thumb_axis := thumb_dir.cross(normal)
	if thumb_axis.length() < 0.001:
		return
	for k in thumb.size():
		_turn_bone(thumb[k], thumb_axis.normalized(), deg_to_rad(thumb_curl_deg[k]))


## Rotates one bone (and its children) around an axis given in skeleton space.
func _turn_bone(idx: int, axis: Vector3, angle: float) -> void:
	var g := skeleton.get_bone_global_pose(idx)
	g.basis = Basis(axis, angle) * g.basis
	skeleton.set_bone_global_pose(idx, g)


## Two-bone IK (law of cosines). The elbow / knee goes to the side of the pole. Returns how far the wrist / ankle is
## from its target afterwards (0 when reached).
func _solve_limb(i: int, to_skel: Transform3D) -> float:
	var a: int = _bones[i][0]
	var b: int = _bones[i][1]
	var c: int = _bones[i][2]
	var target := _target_player(i)
	var wanted := to_skel * target.origin
	var pole := to_skel * _pole_player(i)

	var ga := skeleton.get_bone_global_pose(a)
	var gb := skeleton.get_bone_global_pose(b)
	var gc := skeleton.get_bone_global_pose(c)
	var pa := ga.origin
	var l1: float = _len1[i]
	var l2: float = _len2[i]

	var to_target := wanted - pa
	var dist := maxf(to_target.length(), 0.0001)
	var u := to_target / dist
	var d := clampf(dist, absf(l1 - l2) + 0.002, (l1 + l2) * 0.999)       # stretched straight if out of reach
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var sin_a := sqrt(1.0 - cos_a * cos_a)
	var side := pole - pa
	side -= u * side.dot(u)
	if side.length() < 0.0001:
		side = u.cross(Vector3.UP)
	side = side.normalized()
	var elbow := pa + (u * cos_a + side * sin_a) * l1
	var hand := pa + u * d

	# Upper bone: turn it so that it points at the elbow.
	ga.basis = _arc((gb.origin - pa).normalized(), (elbow - pa).normalized()) * ga.basis
	skeleton.set_bone_global_pose(a, ga)

	# Lower bone: turn it so that it points at the hand.
	gb = skeleton.get_bone_global_pose(b)
	gc = skeleton.get_bone_global_pose(c)
	gb.basis = _arc((gc.origin - gb.origin).normalized(), (hand - gb.origin).normalized()) * gb.basis
	skeleton.set_bone_global_pose(b, gb)

	# Hand / foot: take the orientation of the target.
	gc = skeleton.get_bone_global_pose(c)
	gc.basis = (to_skel.basis * target.basis).orthonormalized()
	skeleton.set_bone_global_pose(c, gc)

	return gc.origin.distance_to(wanted)


## Shortest rotation that turns direction `from` into direction `to` (both normalized).
func _arc(from: Vector3, to: Vector3) -> Basis:
	var d := from.dot(to)
	if d > 0.9999:
		return Basis.IDENTITY
	if d < -0.9999:
		var perp := from.cross(Vector3.UP)
		if perp.length() < 0.001:
			perp = from.cross(Vector3.RIGHT)
		return Basis(perp.normalized(), PI)
	return Basis(Quaternion(from, to))


# ------------------------------------------------------------------ targets

## Target of limb i in the Player's space. Orientation = (how far the anchor has turned since rest) x (your pitch / yaw / roll)
## x (the bone's rest orientation). Position = anchor + offset; for hands, minus the wrist-to-palm vector so the PALM is on the grip.
func _target_player(i: int) -> Transform3D:
	var poses: Array[Vector3] = [hand_l_pose_deg, hand_r_pose_deg, foot_l_pose_deg, foot_r_pose_deg]
	var anchor_t: Transform3D = player.global_transform.affine_inverse() * _anchors[i].global_transform
	var anchor_b := anchor_t.basis.orthonormalized()
	var turned := anchor_b * _anchor_rest[i].inverse()
	var p := poses[i]
	# pitch first (swing the fingers), then roll (turn the palm), then yaw
	var user := Basis(Vector3.UP, deg_to_rad(p.y)) * Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(p.z)) * Basis(Vector3.RIGHT, deg_to_rad(p.x))
	var target_basis := turned * user * _rest_end_basis[i]

	var offset := hand_offset if i < 2 else foot_offset
	var pos := anchor_t.origin + anchor_b * offset
	if i < 2 and auto_hand_orientation and _hand_ok[i]:
		# Knuckles forward and a bit down, palm on top of the bar. Turns with the handlebar.
		var pitch := deg_to_rad(wrist_pitch_deg)
		var fingers_dir := Vector3(0.0, -sin(pitch), -cos(pitch))
		var normal := Vector3(0.0, -cos(pitch), sin(pitch))
		var wanted := Basis(fingers_dir, normal, fingers_dir.cross(normal))
		target_basis = turned * wanted * _hand_frame[i].transposed()
		pos -= turned * normal * palm_thickness
	if i < 2:
		pos -= target_basis * _palm_local[i] * grip_hand_factor
	return Transform3D(target_basis, pos)


func _pole_player(i: int) -> Vector3:
	if _user_poles[i] != null:
		return player.to_local(_user_poles[i].global_position)
	return _bone_pos_player(_bones[i][0]) + _pole_offset[i]


func _update_markers() -> void:
	for i in 4:
		_targets[i].global_position = player.global_transform * _target_player(i).origin
		_poles[i].global_position = player.global_transform * _pole_player(i)


# ------------------------------------------------------------------ automatic pose

## Updates the blend between the seated and the standing pose and puts the hips there. Runs every physics frame.
func _update_pose_state(delta: float) -> void:
	if auto_standing and delta > 0.0:
		var want := 1.0 if (Input.is_action_pressed("pedal") and player.state == Player.State.GROUNDED) else 0.0
		standing_amount = move_toward(standing_amount, want, standing_blend_speed * delta)
	var amount := clampf(standing_amount, 0.0, 1.0)
	var hips: Vector3 = (_seated["hips"] as Vector3).lerp(_standing["hips"] as Vector3, amount)
	_lean_deg = lerpf(_seated["lean"] as float, _standing["lean"] as float, amount) + extra_lean_deg
	hips += extra_hips_offset + Vector3(_sway_x(amount), 0.0, 0.0)
	_place_hips(hips)


## Sideways hip sway toward the pedal that is down (only when standing), computed from the left pedal's position.
func _sway_x(amount: float) -> float:
	if amount <= 0.0 or sprint_sway == 0.0 or _crank == null:
		return 0.0
	var c := player.to_local(_crank.global_position)
	var a := player.to_local(_anchors[2].global_position)
	var radius := maxf(Vector2(a.y - c.y, a.z - c.z).length(), 0.01)
	return sprint_sway * amount * (a.y - c.y) / radius


## Measures, once, everything the pose search needs (positions relative to the hips bone, in the rest pose).
func _prepare_solver() -> void:
	var hips_p := _bone_pos_player(_hips_idx)
	for idx in _spine_idx:
		var p := _bone_pos_player(idx) - hips_p
		_s_rel_spine.append(Vector2(p.y, p.z))
	for i in 2:
		var p := _bone_pos_player(_bones[i][0]) - hips_p
		_s_rel_shoulder.append(Vector2(p.y, p.z))
		_s_shoulder_x.append(p.x)
	for i in range(2, 4):
		_s_rel_hip_joint.append(_bone_pos_player(_bones[i][0]) - hips_p)

	_s_wrists = [_target_player(0).origin, _target_player(1).origin]
	for i in range(2, 4):
		var tgt := _target_player(i).origin
		if _crank != null:
			var c_p := player.to_local(_crank.global_position)
			var a_p := player.to_local(_anchors[i].global_position)
			var radius := Vector2(a_p.y - c_p.y, a_p.z - c_p.z).length()
			_s_ankles_low.append(Vector3(tgt.x, c_p.y - radius + foot_offset.y, c_p.z + foot_offset.z))   # pedal at the bottom
		else:
			_s_ankles_low.append(tgt)


## Searches the hip position (above / in front of the seat marker) and the spine lean that make both hands reach the
## grips and both feet reach the pedals (at the bottom of the stroke), with slightly bent elbows and knees, staying as
## close as possible to the preferred lean and hip position. A few thousand candidates, evaluated once at startup.
func _search_pose(up_range: Vector2, fore_range: Vector2, lean_range_deg: Vector2, pref_lean_deg: float, pref_hips: Vector2) -> Dictionary:
	var best_cost := INF
	var best_up := pref_hips.x
	var best_fore := pref_hips.y
	var best_lean := pref_lean_deg
	var pref_lean := deg_to_rad(pref_lean_deg)

	var lean_deg := lean_range_deg.x
	while lean_deg <= lean_range_deg.y + 0.001:
		var theta := deg_to_rad(lean_deg)
		var sh := _lean_shoulders(theta, _s_rel_spine, _s_rel_shoulder)
		var up := up_range.x
		while up <= up_range.y + 0.0001:
			var fore := fore_range.x
			while fore <= fore_range.y + 0.0001:
				var hips_pos := _seat_player + Vector3(0.0, up, fore)
				var cost := 2.0 * pow(theta - pref_lean, 2.0)
				cost += 4.0 * (pow(up - pref_hips.x, 2.0) + pow(fore - pref_hips.y, 2.0))
				for i in 2:
					var shoulder := hips_pos + Vector3(_s_shoulder_x[i], sh[i].x, sh[i].y)
					cost += _reach_cost(shoulder.distance_to(_s_wrists[i]), _len1[i] + _len2[i], elbow_extension, 20.0)
					var hip_joint := hips_pos + _s_rel_hip_joint[i]
					cost += _reach_cost(hip_joint.distance_to(_s_ankles_low[i]), _len1[i + 2] + _len2[i + 2], knee_extension, 8.0)
				if cost < best_cost:
					best_cost = cost
					best_up = up
					best_fore = fore
					best_lean = lean_deg
				fore += 0.025
			up += 0.025
		lean_deg += 2.5

	# How far out of reach is the best pose? (0 = everything reachable)
	var sh_best := _lean_shoulders(deg_to_rad(best_lean), _s_rel_spine, _s_rel_shoulder)
	var best_pos := _seat_player + Vector3(0.0, best_up, best_fore)
	var arm_short := 0.0
	var leg_short := 0.0
	for i in 2:
		var shoulder := best_pos + Vector3(_s_shoulder_x[i], sh_best[i].x, sh_best[i].y)
		arm_short = maxf(arm_short, shoulder.distance_to(_s_wrists[i]) - (_len1[i] + _len2[i]) * 0.999)
		var hip_joint := best_pos + _s_rel_hip_joint[i]
		leg_short = maxf(leg_short, hip_joint.distance_to(_s_ankles_low[i]) - (_len1[i + 2] + _len2[i + 2]) * 0.999)
	return {"hips": Vector3(0.0, best_up, best_fore), "lean": best_lean, "cost": best_cost, "arm_short": arm_short, "leg_short": leg_short}


func _report_pose(label: String, pose: Dictionary) -> void:
	var hips: Vector3 = pose["hips"]
	print("[RiderRig] %s POSE: spine lean %.1f deg, hips %.0f mm above and %.0f mm %s of the seat marker. Out of reach: arms %.0f mm, legs %.0f mm (0 = everything reachable)" % [
		label, pose["lean"], hips.y * 1000.0, absf(hips.z) * 1000.0, "forward" if hips.z < 0.0 else "behind",
		maxf(pose["arm_short"] as float, 0.0) * 1000.0, maxf(pose["leg_short"] as float, 0.0) * 1000.0])


## A distance that is too long costs a lot (the limb cannot reach); otherwise the cost keeps the limb slightly bent.
func _reach_cost(distance: float, length: float, preferred: float, weight: float) -> float:
	var cost := weight * pow(distance - preferred * length, 2.0)
	var over := distance - 0.98 * length
	if over > 0.0:
		cost += 400.0 * over * over
	return cost


## Where the shoulders end up (y, z relative to the hips) when the spine leans by `theta` radians: each spine bone turns
## a share of the lean around its own origin, exactly like _apply_lean does.
func _lean_shoulders(theta: float, rel_spine: Array[Vector2], shoulders: Array[Vector2]) -> Array[Vector2]:
	var n := rel_spine.size()
	var origins: Array[Vector2] = []
	for v in rel_spine:
		origins.append(v)
	var points: Array[Vector2] = []
	for v in shoulders:
		points.append(v)
	if n == 0:
		return points
	var phi := -theta / n
	for k in n:
		var pivot := origins[k]
		for j in range(k + 1, n):
			origins[j] = pivot + _rot2(origins[j] - pivot, phi)
		for j in points.size():
			points[j] = pivot + _rot2(points[j] - pivot, phi)
	return points


## Rotation around the left-right axis, with vectors stored as (y, z).
func _rot2(v: Vector2, phi: float) -> Vector2:
	return Vector2(v.x * cos(phi) - v.y * sin(phi), v.x * sin(phi) + v.y * cos(phi))


func _place_hips(offset_from_seat: Vector3) -> void:
	var wanted_world := player.global_transform * (_seat_player + offset_from_seat)
	var hips_world := skeleton.global_transform * skeleton.get_bone_global_pose(_hips_idx).origin
	global_position += wanted_world - hips_world


func _bone_pos_player(idx: int) -> Vector3:
	return player.to_local(skeleton.global_transform * skeleton.get_bone_global_pose(idx).origin)


func _print_summary() -> void:
	var parts := PackedStringArray()
	for i in 4:
		var need := _bone_pos_player(_bones[i][0]).distance_to(_target_player(i).origin)
		parts.append("%.0f/%.0f" % [need * 1000.0, (_len1[i] + _len2[i]) * 1000.0])
	print("[RiderRig] POSE: spine lean %.0f deg | target distance from the shoulder or hip / limb length in mm (hand L, hand R, foot L, foot R): %s" % [
		_lean_deg, ", ".join(parts)])


## A small unshaded sphere that is always visible, to see targets and poles while the game runs.
func _add_marker_visual(marker: Node3D, color: Color) -> void:
	var mesh_instance := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.02
	sphere.height = 0.04
	mesh_instance.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.no_depth_test = true
	mesh_instance.material_override = mat
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.add_child(mesh_instance)
