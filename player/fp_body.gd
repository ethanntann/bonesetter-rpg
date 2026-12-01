class_name FpBody
extends Node3D
## Your first-person body: a character model standing where you stand, so you can look down at
## yourself. It is `model_scene` if that's set, otherwise a copy of the patient's model; which of its
## bones is which comes from `rig` (BodyRig), so any humanoid model works. Only the head is cut away (it would sit around the camera); an uncut copy
## you never see casts the shadow, so your shadow still has a head.
## The arms reach with two-bone IK to what you hold and your pin; whichever is further left in your
## view takes your left hand, so they never cross. A hand on them lies on the skin: its palm turned
## onto the surface there and set on the spot (not the wrist), its fingers resting over a limb it
## holds or nearly flat where it presses; and for a spot beyond your arm's length the shoulder comes
## forward and the arm lengthens a little (your view stays where it is: only a thrust leans you in). Empty hands rest at waist height, or hold what
## you've taken out (free_hands: your case notes).
## The legs step on their own: a foot stays planted until your body moves (or turns) too far from
## it, then steps to where it should be, one foot at a time.
## Lives under the Player node.

@export var model_scene: PackedScene          # your body's model (none: a copy of the patient's)
@export var rig: BodyRig                     # which bone of that model is which (none: the patient's rig for a copy of the patient, else the usual names)
@export var hands: Node3D                    # your Hands (anything giving the grip and pin points)
@export var eye_back := 0.15                 # how far the body sits behind your eyes
@export var follow_speed := 18.0             # how quickly the hands move to their targets
@export var rest_right := Vector3(0.19, -0.6, -0.26)   # empty right hand, from your eyes: right, down, forward
@export var rest_left := Vector3(-0.19, -0.6, -0.26)
@export var step_distance := 0.14            # how far a foot can lag behind before it steps
@export var step_time := 0.24                # how long one step takes at a walk (seconds)...
@export var sprint_step_time := 0.15         # ...and at a sprint (faster steps, so the feet keep up)
@export var step_height := 0.07              # how high a stepping foot lifts
@export var step_lead := 1.0                 # a step lands this many step-times of travel ahead

const GROUP := "fp_body"                    # the group this node is in (so what you hold can find your hands)
const LEAN_LIFT := 0.03                      # leaning on them, the wrists are held this far off the skin (metres)
const DRIVE := 0.015                          # a thrust drives the hands this far into the flesh at most (metres)
const PALMS_CROSS := 0.45                   # leaning with both hands, the fingers angle this much across each other
const SWAP_GIVE := 0.04                     # metres either side of the line before the hands swap
const PALM_THICK := 0.28                    # the palm's half-thickness, as a share of its length (wrist to knuckles)
const HOLD_CURL := 0.3                      # a hand holding a limb bends each finger joint this far over it (radians)...
const PIN_CURL := 0.12                      # ...and a hand pressing them down hardly at all
const TURN_EASE := 12.0                     # how quickly a hand on them turns to follow the skin under it (per second)
const THUMB_CURL := 0.5                     # (the thumb, a share of that)
const REACH_SHARE := 0.96                   # an arm reaches this share of its full length before it reaches further...
const SHOULDER_REACH := 0.2                 # ...by the shoulder coming forward this far at most (metres)...
const MAX_STRETCH := 1.3                    # ...then by the arm lengthening, this much at most
const FINGERS := ["Index", "Middle", "Ring", "Little", "Thumb"]
const SEGMENTS := ["Proximal", "Intermediate", "Distal"]

var _model: Node3D
var _skel: Skeleton3D
var _cam: Camera3D
var _player: Player                          # (this lives under the Player)
var _arms := {}                              # side -> {upper, lower, hand, target (world, smoothed)}
var _legs := {}                              # side -> {upper, lower, foot, home, rest_basis, at, from, t (-1 = planted)}
var _ankle := 0.08                           # ankle height above the sole
var free_hands := {}                         # where an empty hand goes instead of resting: "Left" / "Right" ->
											 # world point (your case notes give these while you hold them)
var _swapped := false                        # the left hand grips and the right pins (contacts on the other sides)


func _ready() -> void:
	add_to_group(GROUP)
	if hands == null:
		push_error("FpBody: set the Hands slot in the Inspector")
		return
	_player = get_parent()
	_cam = get_parent().get_node("Head/Camera3D")
	if not _load_model():
		return
	_face_forward()
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var shadow: MeshInstance3D = mi.duplicate()          # the whole body, head and all, casts your shadow...
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		mi.get_parent().add_child(shadow)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # ...and the one you see has no head
		MeshCutter.cut_bones(mi, _skel, func(bname: String) -> bool: return Array(rig.head_cut).any(func(h): return bname.contains(h)))
	_match_height()
	_model.position += to_local(_cam.global_position) - _rest_local("Head") + Vector3(0, -0.04, eye_back)
	_setup_limbs()


## your body's model: `model_scene`, or a fresh copy of the patient's
func _load_model() -> bool:
	var scene := model_scene
	if scene == null:
		var theirs := _patient_model_path()
		if theirs == "":
			push_error("FpBody: set Model Scene (the patient's model isn't an instanced scene to copy)")
			return false
		scene = load(theirs) as PackedScene
		if rig == null and hands.get("patient") != null and hands.patient.get("rig") != null:
			rig = hands.patient.rig              # (the same model: the same bones)
	if rig == null:
		rig = BodyRig.new()
	_model = scene.instantiate()
	add_child(_model)
	var found := _model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		push_error("FpBody: the model has no skeleton")
		return false
	_skel = found[0]
	for player in _model.find_children("*", "AnimationPlayer", true, false):
		(player as AnimationPlayer).stop()
	var lacking := ["Hips", "Head", "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm", "LeftHand", "RightHand",
		"LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot"].filter(func(role: String) -> bool: return _bone(role) < 0)
	if not lacking.is_empty():
		push_error("FpBody: this model has no bone for %s. Give it a BodyRig whose `names` say which of its bones they are." % ", ".join(lacking))
		return false
	return true


## the scene file of the patient's model: the instanced scene that holds the patient's skeleton ("" if none)
func _patient_model_path() -> String:
	if hands.get("patient") == null:
		return ""
	var node: Node = hands.patient.skel if hands.patient.get("skel") != null else null
	while node != null and node != hands.patient:
		if node.scene_file_path != "":
			return node.scene_file_path
		node = node.get_parent()
	var named: Node = hands.patient.get_node_or_null("Model")    # (or simply a child called Model)
	return named.scene_file_path if named != null else ""


## this model's bone that plays a part (a BodyRig role), or -1
func _bone(role: String) -> int:
	return rig.bone(_skel, role)


## turn the body to face where you look: its own right (shoulder to shoulder) and up (hips to head)
## become yours
func _face_forward() -> void:
	var right := _rest_local("RightUpperArm") - _rest_local("LeftUpperArm")
	var up := (_rest_local("Head") - _rest_local("Hips")).normalized()
	right = (right - up * right.dot(up)).normalized()
	_model.basis = Basis(right, up, right.cross(up)).orthonormalized().inverse() * _model.basis


## make the body as tall as you are: its eyes at your eye height, its soles on the floor
func _match_height() -> void:
	var has_toes := _bone("LeftToes") >= 0
	var sole := _rest_local("LeftFoot").y - 0.08
	if has_toes:
		sole = minf(_rest_local("LeftToes").y, _rest_local("LeftFoot").y - 0.06) - 0.02
	var floor_y := Geom.floor_below(get_world_3d(), _cam.global_position, [_player.get_rid()])
	var tall := _rest_local("Head").y - sole
	if not is_nan(floor_y) and tall > 0.1:
		_model.scale *= (_cam.global_position.y - 0.04 - floor_y) / tall
		sole = _rest_local("LeftFoot").y - 0.08
		if has_toes:
			sole = minf(_rest_local("LeftToes").y, _rest_local("LeftFoot").y - 0.06) - 0.02
	_ankle = _rest_local("LeftFoot").y - sole


func _setup_limbs() -> void:
	for side in ["Right", "Left"]:
		_arms[side] = {
			"upper": _bone(side + "UpperArm"),
			"lower": _bone(side + "LowerArm"),
			"hand": _bone(side + "Hand"),
			"finger": _bone(side + "Fingers"),               # (the base of a finger: which way the fingers run; -1 if the model has none)
			"target": _rest_target(side),
			"fingers": _finger_bones(side),
		}
		var foot := _bone(side + "Foot")
		_legs[side] = {
			"upper": _bone(side + "UpperLeg"),
			"lower": _bone(side + "LowerLeg"),
			"foot": foot,
			"home": _rest_local(side + "Foot"),
			"rest_basis": _skel.get_bone_global_rest(foot).basis,
			"at": global_transform * _rest_local(side + "Foot"),
			"from": Vector3.ZERO,
			"t": -1.0,
		}


func _process(dt: float) -> void:
	if _skel == null:
		return
	_reach_arms(dt)
	_walk(dt)


# ---------------- arms ----------------

func _reach_arms(dt: float) -> void:
	var grip: Variant = hands.grip_point() if hands.is_holding() else null
	var pin: Variant = hands.pin_point() if hands.has_pin() else null
	_choose_sides(grip, pin)
	var gripping := "Left" if _swapped else "Right"           # the hand on the grip
	var on_grip := {"Right": grip if not _swapped else pin, "Left": pin if not _swapped else grip}
	var k := 1.0 - exp(-follow_speed * dt)
	for side in ["Right", "Left"]:
		var want: Variant = on_grip[side]
		if want == null:                           # an empty hand: on what you hold (free_hands), or at rest
			want = free_hands.get(side, _rest_target(side))
		_arms[side].target = (_arms[side].target as Vector3).lerp(want, k)
	var both_push: bool = hands.has_method("leaning") and hands.leaning()
	var want_pin := pin != null
	var side_dir := global_basis.x.normalized()
	var back := global_basis.z.normalized()
	# where each hand on them goes: the palm on the skin, so the wrist sits back from the spot and off the surface
	var touch := {}                                  # side -> {p (the spot), n (the skin's outward normal), f (which way the fingers run), curl}
	for side in ["Right", "Left"]:
		if on_grip[side] == null:
			_arms[side].erase("n")
		if on_grip[side] != null and _arms[side].finger >= 0 and not both_push:
			touch[side] = _touch(_arms[side], _arms[side].target, side == gripping and grip != null, back, dt)
	for side in ["Right", "Left"]:
		var a: Dictionary = _arms[side]
		var out := side_dir * (1.0 if side == "Right" else -1.0)
		var reach: Vector3 = a.target
		if touch.has(side):
			reach = touch[side].wrist
		if side == gripping and grip != null:  # the gripping hand trembles as you strain, and jolts when it hits a stop
			reach += Geom.jitter(hands.shake) + _recoil(both_push)
		elif both_push and want_pin:           # leaning on them with both hands: the other hand goes down with it
			reach += _recoil(both_push)
		if both_push and on_grip[side] != null:   # (the palms on the skin: the wrists a little off it)
			reach += Vector3.UP * LEAN_LIFT
		_reach_to(a, reach if touch.has(side) or (on_grip[side] != null) else null)
		# elbows hang down and back at your sides, a little out, like someone working at a table
		var shoulder := Geom.bone_world(_skel, a.upper)
		BoneIK.two_bone(_skel, a.upper, a.lower, a.hand, reach, shoulder + Vector3.DOWN * 0.5 + back * 0.35 + out * 0.15)
		_relax_fingers(a)
		if both_push and a.finger >= 0:        # leaning on them: palms flat on the back, fingers ahead and a little across each other
			BoneIK.face_palm(_skel, a.hand, a.finger, Vector3.DOWN, -back - out * PALMS_CROSS, rig.palm_rest)
		elif touch.has(side):                  # on them: the palm onto the skin, the fingers round the limb or flat
			BoneIK.face_palm(_skel, a.hand, a.finger, -touch[side].n, touch[side].f, rig.palm_rest)
			_curl_fingers(a, touch[side].n, touch[side].curl)
		else:
			_skel.set_bone_pose_rotation(a.hand, _skel.get_bone_rest(a.hand).basis.get_rotation_quaternion())


## how the hands are jolted. Leaning on them, a thrust drives both hands down, but only so far as flesh
## gives (DRIVE): further, and they went right into the back
func _recoil(leaning: bool) -> Vector3:
	var r: Vector3 = hands.recoil_offset()
	if leaning:
		r.y = maxf(r.y, -DRIVE)
	return r


## a hand on them at p: the skin's outward normal there (from the part it holds; a pin, from the part
## nearest), which way the fingers run (away from you, along the skin: a hand rests on a limb, it
## doesn't wrap round it), and where the wrist goes so the palm lies on the spot. The normal and the
## fingers' way are eased (TURN_EASE): as a limb moves they turn smoothly, never snapping round
func _touch(a: Dictionary, p: Vector3, holding: bool, back: Vector3, dt: float) -> Dictionary:
	var n := Vector3.UP
	var patient: Variant = hands.get("patient")
	if patient != null:
		var on: String = hands.grip_part() if holding and hands.has_method("grip_part") else ""
		var best := INF
		for part in patient.caps:
			if on != "" and part != on:
				continue
			var c: Dictionary = patient.caps[part]
			var ab: Vector3 = c.pb - c.pa
			var t := clampf((p - c.pa).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
			var q: Vector3 = (c.pa as Vector3) + ab * t
			var gap := absf((p - q).length() - float(c.r))
			if gap < best and (p - q).length() > 0.001:
				best = gap
				n = (p - q).normalized()
	var f := -back - n * (-back).dot(n)
	f = f.normalized() if f.length() > 0.001 else -back
	var k := 1.0 - exp(-TURN_EASE * dt)
	if a.has("n"):
		n = (a.n as Vector3).slerp(n, k).normalized()
		f = (a.f as Vector3).slerp(f, k)
		f = (f - n * f.dot(n)).normalized()
	a.n = n
	a.f = f
	var palm := Geom.bone_world(_skel, a.finger).distance_to(Geom.bone_world(_skel, a.hand))
	return {"p": p, "n": n, "f": f, "curl": HOLD_CURL if holding else PIN_CURL,
		"wrist": p + n * palm * PALM_THICK - f * palm * 0.5}


## an arm whose hand must get to `wrist`: when that's beyond its length, the shoulder comes forward
## toward it (SHOULDER_REACH at most), and past that the arm lengthens a little (MAX_STRETCH; the hand
## kept its own size). Your view never moves for it: leaning in is only for a thrust. Back to its own
## length when the hand isn't that far
func _reach_to(a: Dictionary, wrist: Variant) -> void:
	var rest_up := _skel.get_bone_rest(a.upper)
	_skel.set_bone_pose_position(a.upper, rest_up.origin)
	_skel.set_bone_pose_scale(a.upper, Vector3.ONE)
	_skel.set_bone_pose_scale(a.hand, Vector3.ONE)
	if not (wrist is Vector3):
		return
	var shoulder := Geom.bone_world(_skel, a.upper)
	var arm := shoulder.distance_to(Geom.bone_world(_skel, a.lower)) + Geom.bone_world(_skel, a.lower).distance_to(Geom.bone_world(_skel, a.hand))
	var short := shoulder.distance_to(wrist) - arm * REACH_SHARE
	if short <= 0.0 or arm < 0.01:
		return
	var forward := minf(short, SHOULDER_REACH)
	var to_skel := _skel.global_basis.inverse()
	var parent := _skel.get_bone_parent(a.upper)
	var parent_basis := _skel.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	var move := parent_basis.inverse() * (to_skel * ((wrist as Vector3) - shoulder).normalized() * forward)
	_skel.set_bone_pose_position(a.upper, rest_up.origin + move)
	var longer := clampf((arm * REACH_SHARE + short - forward) / (arm * REACH_SHARE), 1.0, MAX_STRETCH)
	if longer > 1.0:
		_skel.set_bone_pose_scale(a.upper, Vector3.ONE * longer)
		_skel.set_bone_pose_scale(a.hand, Vector3.ONE / longer)     # (the whole arm grows with it: the hand stays its own size)


## the finger bones of a hand, base to tip, finger by finger (the model's own; none if it has none)
func _finger_bones(side: String) -> Array:
	var out: Array = []
	for f in FINGERS:
		var chain: Array = []
		for seg in SEGMENTS:
			var b := _skel.find_bone(side + f + seg)
			if b >= 0:
				chain.append(b)
		if not chain.is_empty():
			out.append(chain)
	return out


func _relax_fingers(a: Dictionary) -> void:
	for chain: Array in a.fingers:
		for b: int in chain:
			_skel.set_bone_pose_rotation(b, _skel.get_bone_rest(b).basis.get_rotation_quaternion())


## bend each finger joint `curl` toward the palm side (the skin at normal n is under the palm)
func _curl_fingers(a: Dictionary, n: Vector3, curl: float) -> void:
	var gb := _skel.global_basis.orthonormalized()
	for chain: Array in a.fingers:
		var amount := curl * (THUMB_CURL if _skel.get_bone_name(chain[0]).contains("Thumb") else 1.0)
		for k in chain.size():
			var b: int = chain[k]
			var pose := _skel.get_bone_global_pose(b)
			var tip: Vector3 = _skel.get_bone_global_pose(chain[k + 1]).origin if k + 1 < chain.size() else pose.origin + pose.basis.y.normalized() * 0.02
			var dir := gb * (tip - pose.origin)
			var axis := dir.cross(-n)
			if axis.length() < 0.0001:
				continue
			var turn := gb.inverse() * Basis(axis.normalized(), amount) * gb
			var parent_basis := _skel.get_bone_global_pose(_skel.get_bone_parent(b)).basis
			_skel.set_bone_pose_rotation(b, (parent_basis.inverse() * turn * pose.basis).get_rotation_quaternion())


## which hand takes which contact: whichever is further left in your view gets your left hand, so
## your arms never cross (with a little give, so they don't swap back and forth on the line)
func _choose_sides(grip: Variant, pin: Variant) -> void:
	var x := func(p: Vector3) -> float: return _cam.to_local(p).x
	if grip != null and pin != null:
		var g: float = x.call(grip)
		var q: float = x.call(pin)
		if g < q - SWAP_GIVE:
			_swapped = true
		elif g > q + SWAP_GIVE:
			_swapped = false
	elif grip != null:                         # gripping alone: the hand on that side
		var g: float = x.call(grip)
		if g < -SWAP_GIVE:
			_swapped = true
		elif g > SWAP_GIVE:
			_swapped = false
	elif pin != null:                          # pinning alone: likewise (the pin is the left hand's job)
		var q: float = x.call(pin)
		if q > SWAP_GIVE:
			_swapped = true
		elif q < -SWAP_GIVE:
			_swapped = false


## where an empty hand rests: at waist height in front of you. It follows your body, not your
## look, so looking down shows your hands instead of pulling them up into view
func _rest_target(side: String) -> Vector3:
	var r := rest_right if side == "Right" else rest_left
	return global_transform * (to_local(_cam.global_position) + r)


# ---------------- legs ----------------

func _walk(dt: float) -> void:
	var airborne := not _player.is_on_floor()
	if not airborne:
		_start_next_step()
	var forward := -global_basis.z.normalized()
	for side in _legs:
		var l: Dictionary = _legs[side]
		if airborne:                             # off the ground: the feet hang under you, a little tucked
			l.at = (l.at as Vector3).lerp(global_transform * (l.home as Vector3) + Vector3.UP * 0.12, 1.0 - exp(-20.0 * dt))
			l.t = -1.0
		elif l.t >= 0.0:
			_advance_step(side, l, dt)
		# knees bend forward
		var hip := Geom.bone_world(_skel, l.upper)
		BoneIK.two_bone(_skel, l.upper, l.lower, l.foot, l.at, hip + forward * 0.5 + Vector3.DOWN * 0.3)
		BoneIK.keep_rest_orientation(_skel, l.foot, l.rest_basis)


## the planted foot lagging furthest behind steps, but only while the other foot is down
func _start_next_step() -> void:
	var worst := ""
	var worst_d := step_distance
	for side in _legs:
		var l: Dictionary = _legs[side]
		var d := (l.at as Vector3).distance_to(_foot_goal(side))
		if d > 2.0:                              # teleported: just put the foot there
			l.at = _foot_goal(side)
			l.t = -1.0
		elif l.t < 0.0 and d > worst_d:
			worst = side
			worst_d = d
	var other := "Left" if worst == "Right" else "Right"
	if worst != "" and _legs[other].t < 0.0:
		_legs[worst].from = _legs[worst].at
		_legs[worst].t = 0.0


func _advance_step(side: String, l: Dictionary, dt: float) -> void:
	l.t = minf(1.0, l.t + dt / _step_time())
	var e := smoothstep(0.0, 1.0, l.t)
	l.at = (l.from as Vector3).lerp(_foot_goal(side), e) + Vector3.UP * sin(PI * l.t) * step_height
	if l.t >= 1.0:
		l.at = _foot_goal(side)
		l.t = -1.0


## where a foot should stand right now: under you, a little ahead in the direction you walk
func _foot_goal(side: String) -> Vector3:
	var v := _player.velocity
	v.y = 0.0
	var p := global_transform * (_legs[side].home as Vector3) + v * step_lead * _step_time()
	var from := Vector3(p.x, _player.global_position.y + 0.6, p.z)   # from your own height (not the foot's: crouched, that's underground)
	var f := Geom.floor_below(get_world_3d(), from, [_player.get_rid()])
	if not is_nan(f):
		p.y = f + _ankle
	return p


## quicker steps the faster you go (walk .. sprint)
func _step_time() -> float:
	var v := _player.velocity
	var u := clampf(inverse_lerp(_player.walk_speed, _player.sprint_speed, Vector2(v.x, v.z).length()), 0.0, 1.0)
	return lerpf(step_time, sprint_step_time, u)


## a bone's rest position in this node's space
func _rest_local(bone_name: String) -> Vector3:
	return to_local(_skel.global_transform * _skel.get_bone_global_rest(_bone(bone_name)).origin)


## where your hand is (world; side: "Left" / "Right")
func hand_point(side: String) -> Vector3:
	return (_skel.global_transform * _skel.get_bone_global_pose(_bone(side + "Hand"))).origin
