class_name Patient
extends Node3D
## The patient: a physics puppet on the character model's skeleton.
## Every physics frame: muscles and gravity move each joint, stuck joints stop at their walls,
## the skeleton is posed, and anything that ended up inside the table, floor or body is put back
## on its surface. The patient knows nothing about the game's rules; other scripts use the API below.
## It works on any humanoid model: which bone is which comes from `rig` (BodyRig), and how the arms
## hang, how thick the body is and where the head, hands and feet end are measured from the model.
## A CharacterModel can be given another body between visits (dress()): the puppet is built again on it.
## Helpers it owns: PatientRoller (rolling them over) and PatientLooks (breathing, glows, x-ray).

@export var rig: BodyRig                         # which bone of the model is which (none: the usual humanoid names)
@export var arm_down := 0.0                      # how the arms lie when relaxed (radians from the rest pose; 0: worked out from the model, to hang at the sides)
@export var gravity_strength := 1.0
@export var muscle_tone := 4.0
@export var muscle_damp := 2.5
@export var held_stiffness := 120.0              # how firmly a held limb follows your hand
@export var held_damp := 18.0
@export_range(0.0, 1.0) var held_support := 0.9  # how much of a held limb's weight your hand carries
@export_flags_3d_physics var contact_mask := 1   # what limbs rest on (table, floor)
@export var torso_radius := 0.0                  # the trunk's thickness (metres; 0: from the model, TRUNK_ROUND x its length)
@export var head_radius := 0.0                   # the head's (metres; 0: from the model, HEAD_ROUND x neck to crown)
@export var limb_thickness := 0.17               # limb capsule radius = bone length x this
@export var push_iterations := 3                 # contact passes per frame
@export var contact_damp := 14.0                 # how quickly motion dies out while touching
@export var fit_to_size := true                  # scale the model on load to the size the game's distances are tuned for (STANDARD_TRUNK)
@export var lie_on: Node3D                       # where they lie: a marker on the table. Its origin is where the hips go, -Z points to the head, +Y is up (none: where the scene puts them)
@export var xray_model: PackedScene              # a rigged skeleton model shown in x-ray

## where along each moving part contact is tested
const SAMPLES := [0.25, 0.5, 0.75, 1.0]
## how far a part may sink into another before it counts (fraction of the other's radius: soft flesh)
const GIVE := 0.05
## each contact correction goes this share of the way out (all the way overshoots when several
## spots touch at once, and the limb bounces between them)
const RELAX := 0.6
## overlaps smaller than this (metres) count as just touching
const SLOP := 0.003
## resting limbs keep this much of their speed each frame
const FRICTION := 0.6
## a limb's thickness at its far end, as a fraction of its base
const TAPER := 0.5
const SHOVE_MOST := 1.0                  # the most shoving at a stuck joint's stop that's remembered (radians of aim)...
const HOLD_UP := 1.0                     # a joint held at its stop that has sagged off it is brought back this fast (radians per second)
const SHOVE_FADE := 0.5                  # ...and how fast it fades (radians per second)
## the limbs' joints: what they straighten out after being turned over (arms to their sides, legs out straight)
const LIMBS := ["arm1", "arm-1", "elbow1", "elbow-1", "wrist1", "wrist-1", "leg1", "leg-1", "knee1", "knee-1", "ankle1", "ankle-1"]
const TIDY_TIME := 0.8                   # after being turned over they straighten their limbs out, for this long (seconds)...
const TIDY_RATE := 6.0                   # ...this quickly (per second)
const HIP_OUT := 0.85                     # how far a hip swings out to the side (radians: about 50 degrees, as a real one does)
## a held joint's target may go this far past its range (your hand forcing it)...
const FORCE_MARGIN := 0.6
## ...and eases back toward the range this fast (rad/s), so only a hand that keeps pushing forces it:
## stray mouse movement against the end of the range doesn't pile up into a hurt
const FORCE_EASE := 0.9
## body parts joined to each other (they don't collide)
const ATTACHED := [
	["uparm1", "torso"], ["uparm-1", "torso"], ["thigh1", "torso"], ["thigh-1", "torso"],
	["head", "torso"], ["forearm1", "uparm1"], ["forearm-1", "uparm-1"],
	["hand1", "forearm1"], ["hand-1", "forearm-1"],
	["shin1", "thigh1"], ["shin-1", "thigh-1"], ["thigh1", "thigh-1"],
	["foot1", "shin1"], ["foot-1", "shin-1"],
]
## a pin's hold fades to nothing this far (metres) from a best spot
const PIN_FALLOFF := 0.3
const ON_TRUNK := 0.05                   # a pin this close to the trunk's surface (metres, size 1) is on the trunk
const SKIN_SEARCH := 0.3              # how far out from a joint to look for its skin (metres)
const SKIN_STEP := 0.012              # the skin search's coarse step (then refined at the edge)
const FLOOR_CELL := 0.04             # floor heights are looked up once per cell this size per tick
const TORSO_BONES := ["Hips", "Spine", "Chest", "UpperChest", "Neck"]
## proportions, measured on the model the game was built with and used where a model doesn't say
const STANDARD_TRUNK := 0.4745           # hips to neck (metres) of a patient of size 1: every model is fitted to this
const FIT_SLACK := 0.02                  # a model within this share of it is left as it is
const LAID_FROM := 0.3                   # they're set down from this far above the marker (metres), onto whatever is under them
const TRUNK_ROUND := 0.23                # the trunk's radius, as a share of hips to neck
const HEAD_ROUND := 0.253                # the head's, as a share of neck to crown
const HEAD_TOP := 3.65                   # the crown lies this many neck lengths (neck to head bone) past the head bone
const KNUCKLES := 0.27                   # the knuckles lie this much of a forearm past the wrist
const TOES := 0.41                       # the toes lie this much of a shin past the ankle...
const TOES_DOWN := 0.42                  # ...angled this much down from straight ahead
const ARM_OUT := 0.05                    # relaxed arms hang this far out from straight down the sides (radians)

var skel: Skeleton3D
var joints := {}                     # key -> Joint
var order: Array[Joint] = []         # trunk first, limbs after (contact runs in reverse: hands and feet first)
var _contact_order: Array[Joint] = []   # the order contact is worked out in: order, but each knee before its hip
var caps := {}                       # body capsules: name -> {a, b (bones), r (radius), pa, pb (world ends)}
var looks: PatientLooks
var posture: PatientPosture          # stuck joints held guarded (see PatientPosture)
var tension := 0.0                   # 0..1, set by the game: a tense body's walls come sooner
var size := 1.0                      # build (scales the whole body); set with reset_visit()

var _roller: PatientRoller
var _bones := {}                     # bone name -> index, for the ones looked up often
var _up: Vector3                     # body axes in skeleton space (rest pose)
var _left: Vector3
var _fwd: Vector3
var _g := 9.8
var _settled := false
var _own := {}                       # joint key -> the body parts its own skin is on (worked out once)
var _tidy := 0.0                     # seconds left of straightening their limbs out after a roll
var _was_rolling := false
var _hits := {}                      # joint key -> [[a part it moves, the parts that can hit it]...], all by number (built once)
var _carried := {}                      # joint key -> [the joints, the parts] that move with it (_build_carried)
# the parts again, by number and flat (contact reads them thousands of times a tick): where each starts,
# its length, one over that squared, its thickness, and a ball round it
var _c_a := PackedVector3Array()
var _c_ab := PackedVector3Array()
var _c_inv := PackedFloat64Array()
var _c_r := PackedFloat64Array()
var _c_mid := PackedVector3Array()
var _c_out := PackedFloat64Array()
var _near := PackedInt32Array()          # (penetration: the parts near the one being looked at)
var _floor := {}                     # this tick's floor heights under the body, by 4 cm cell (raycast once per cell)
var _home := Vector3.ZERO             # where the body lay before any sliding
var _start := Transform3D()          # how the patient lay when the scene began


func _ready() -> void:
	_g = ProjectSettings.get_setting("physics/3d/default_gravity")
	if rig == null:
		rig = BodyRig.new()
	_build()


## build the puppet on the model's skeleton: its size, its body parts and joints, laid on the table
func _build() -> void:
	var found := find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		push_error("Patient: no Skeleton3D under this node")
		return
	skel = found[0] as Skeleton3D
	var lacking := rig.missing(skel)
	if not lacking.is_empty():
		push_error("Patient: this model has no bone for %s. Give the Patient a BodyRig whose `names` say which of its bones they are." % ", ".join(lacking))
		skel = null
		return
	_bones.clear()
	joints.clear()
	order.clear()
	caps.clear()
	_own.clear()
	_hits.clear()
	_floor.clear()
	for n in BodyRig.REQUIRED + TORSO_BONES:
		_bones[n] = rig.bone(skel, n)
	for player in find_children("*", "AnimationPlayer", true, false):
		(player as AnimationPlayer).stop()           # (the model's own animation would fight the puppet)
	_fit_model()
	_measure_body_axes()
	_build_capsules()
	_build_joints()
	_contact_order = order.duplicate()
	for n in ["1", "-1"]:
		var knee := get_joint("knee" + n)
		var hip := get_joint("leg" + n)
		if knee and hip:
			_contact_order.erase(knee)
			_contact_order.insert(_contact_order.find(hip), knee)
	_build_hits()
	_build_carried()
	posture = PatientPosture.new(self)
	_apply()
	_refresh_caps()
	_roller = PatientRoller.new(self)
	if lie_on != null:
		_lie_on_marker()
	else:
		_roller.square_up()                        # lie straight, not tipped part-way onto a side
	_apply()
	_refresh_caps()
	_start = global_transform
	looks = PatientLooks.new()
	add_child(looks)
	looks.setup(skel, self, xray_model)
	looks.parts_source = func() -> Dictionary:
		var out := {}
		for n in caps:
			out[n] = [caps[n].pa, caps[n].pb, float(caps[n].r)]
		return out


## dress them for a visit: their body ("woman" or "man"; "" keeps it) and colours ({"skin", "top",
## "bottom"}), on a model that is a CharacterModel (any other model stays as it is). Another body
## means the puppet is built again on it. Call before reset_visit()
func dress(body: String, look: Dictionary) -> void:
	var model := character()
	if model == null:
		return
	if body != "" and body != model.body:
		global_transform = _start                    # (built as at the start: reset_visit() sizes and places them after)
		if looks:
			remove_child(looks)
			looks.free()
			looks = null
		model.build(body)
		_build()
	model.dress(look)
	if looks:
		looks.take_materials()


## the patient's model, if it is a CharacterModel (null if not)
func character() -> CharacterModel:
	for c in get_children():
		if c is CharacterModel:
			return c
	return null


# ---------------- building the puppet ----------------

## scale the model so its trunk is the standard length: the game's distances (how close a pin must
## be, how far a hand reaches) are in metres, tuned on a body that size
func _fit_model() -> void:
	if not fit_to_size:
		return
	var trunk := (_rest(_bones.Neck) - _rest(_bones.Hips)).length() * skel.global_basis.get_scale().x / maxf(global_basis.get_scale().x, 0.0001)
	if trunk < 0.0001 or absf(trunk / STANDARD_TRUNK - 1.0) <= FIT_SLACK:
		return
	var model: Node = skel
	while model.get_parent() != self and model.get_parent() != null:
		model = model.get_parent()
	if model is Node3D:
		(model as Node3D).scale *= STANDARD_TRUNK / trunk


## lay them on their back on the marker (lie_on): hips over its origin, head toward its -Z, chest
## up its +Y, level from hips to head. They settle down onto the table from there
func _lie_on_marker() -> void:
	var ax := body_axes()                            # [their left, toward the head, their front]
	var as_they_are := Basis(ax[0], ax[2], -(ax[1] as Vector3)).orthonormalized()
	var as_marked := lie_on.global_basis.orthonormalized()
	var turn := as_marked * as_they_are.inverse()
	global_transform = Transform3D(turn * global_basis, global_position)
	_apply()
	global_position += lie_on.global_position + as_marked.y * LAID_FROM - bone_world(_bones.Hips)
	_apply()
	_refresh_caps()

func _rest(i: int) -> Vector3:
	return skel.get_bone_global_rest(i).origin


func _measure_body_axes() -> void:
	_up = (_rest(_bones.Head) - _rest(_bones.Hips)).normalized()
	_left = _rest(_bones.LeftUpperArm) - _rest(_bones.RightUpperArm)
	_left = (_left - _up * _left.dot(_up)).normalized()
	_fwd = _left.cross(_up).normalized()


func _build_capsules() -> void:
	var scale := skel.global_basis.get_scale().x
	var trunk := (_rest(_bones.Neck) - _rest(_bones.Hips)).length() * scale
	var crown := (_end_rest("HeadTop") - _rest(_bones.Neck)).length() * scale
	_cap("torso", "Hips", "Neck", torso_radius if torso_radius > 0.0 else trunk * TRUNK_ROUND)
	var model := character()
	if model != null and model.trunk().y > 0.0 and caps.has("torso"):   # (a model that knows where its trunk is: measured from its skin)
		var c: Dictionary = caps.torso
		var off := _fwd * model.trunk().x
		c.sa = skel.get_bone_global_rest(c.a).affine_inverse() * (_rest(c.a) + off)
		c.sb = skel.get_bone_global_rest(c.b).affine_inverse() * (_rest(c.b) + off)
		if torso_radius <= 0.0:
			c.r = model.trunk().y * scale
			c.r0 = c.r
	_cap("head", "Neck", "HeadTop", head_radius if head_radius > 0.0 else crown * HEAD_ROUND)
	for side in [1, -1]:
		var s := "Left" if side == 1 else "Right"
		var n := str(side)
		_cap("uparm" + n, s + "UpperArm", s + "LowerArm")
		_cap("forearm" + n, s + "LowerArm", s + "Hand")
		_cap("hand" + n, s + "Hand", s + "Fingers", -1.0, 0.5)
		_cap("thigh" + n, s + "UpperLeg", s + "LowerLeg")
		_cap("shin" + n, s + "LowerLeg", s + "Foot")
		_cap("foot" + n, s + "Foot", s + "Toes", -1.0, 0.6)


## r < 0: the radius comes from the bone's length
func _cap(cap_name: String, a: String, b: String, r := -1.0, thick_scale := 1.0) -> void:
	var ia := bone_index(a)
	var ib := bone_index(b)
	var end := _end_rest(b)
	if ia < 0 or end == Vector3.INF:
		push_warning("Patient: no capsule '%s' (this model has no %s or %s)" % [cap_name, a, b])
		return
	var length := (end - _rest(ia)).length() * skel.global_basis.get_scale().x
	var radius := r if r > 0.0 else length * limb_thickness * thick_scale
	var model := character()
	if r <= 0.0 and model != null and model.limb_radius(a) > 0.0:   # (a model that knows how thick its limbs are: measured from its skin)
		radius = model.limb_radius(a) * skel.global_basis.get_scale().x
	# (b: the bone at its far end, or -1 with `tip`: that point in bone a's space, on a model with no bone there)
	caps[cap_name] = {"a": ia, "b": ib, "tip": skel.get_bone_global_rest(ia).affine_inverse() * end, "r": radius, "r0": radius,
		"pa": Vector3.ZERO, "pb": Vector3.ZERO, "i": -1}


## where the part ending at `role` ends, in the skeleton's rest pose: that bone if the model has it,
## otherwise worked out from the model's proportions (the crown, the knuckles, the toes). INF if
## neither can be done
func _end_rest(role: String) -> Vector3:
	var b := bone_index(role)
	if b >= 0:
		return _rest(b)
	var side := "Left" if role.begins_with("Left") else "Right"
	if role == "HeadTop":
		var head := _rest(_bones.Head)
		return head + (head - _rest(_bones.Neck)) * HEAD_TOP
	if role.ends_with("Fingers") and bone_index(side + "Hand") >= 0 and bone_index(side + "LowerArm") >= 0:
		var wrist := _rest(bone_index(side + "Hand"))
		return wrist + (wrist - _rest(bone_index(side + "LowerArm"))) * KNUCKLES
	if role.ends_with("Toes") and bone_index(side + "Foot") >= 0 and bone_index(side + "LowerLeg") >= 0:
		var ankle := _rest(bone_index(side + "Foot"))
		var shin := (ankle - _rest(bone_index(side + "LowerLeg"))).length()
		return ankle + (_fwd - _up * TOES_DOWN).normalized() * shin * TOES
	return Vector3.INF


## how far the arm on `side` (1 left, -1 right) turns about its shoulder's first axis, from the
## model's rest pose, to hang at the side (so a T-pose and an A-pose model both end up arms down)
func _arm_down(side: int) -> float:
	if arm_down != 0.0:
		return arm_down
	var s := "Left" if side == 1 else "Right"
	var upper := bone_index(s + "UpperArm")
	var lower := bone_index(s + "LowerArm")
	if lower < 0:
		return 0.0
	var axis := _fwd * side
	var arm := (_rest(lower) - _rest(upper)).normalized()
	var across := arm - axis * arm.dot(axis)
	var down := -_up - axis * (-_up).dot(axis)
	if across.length() < 0.01:
		return 0.0
	var turn := across.normalized().signed_angle_to(down.normalized(), axis)
	return turn - signf(turn) * ARM_OUT


## the axis an elbow and wrist bend about on `side`: the body's up, squared off against the arm as
## it lies in the rest pose (in a T-pose that is straight up; in an A-pose it leans with the arm)
func _bend_axis(side: int) -> Vector3:
	var s := "Left" if side == 1 else "Right"
	var upper := bone_index(s + "UpperArm")
	var lower := bone_index(s + "LowerArm")
	var axis := _up
	if lower >= 0:
		var arm := (_rest(lower) - _rest(upper)).normalized()
		var squared := _up - arm * _up.dot(arm)
		if squared.length() > 0.2:
			axis = squared.normalized()
	return axis * -side


func _build_joints() -> void:
	# the trunk: the twist is levered, so it gets a spine bone of its own; the three thrust joints are
	# spots along the spine, each on whichever bone the model has there (bones tried in order)
	_trunk_joint("twist", ["Spine", "Chest", "UpperChest"], _up, Vector2(-0.6, 0.6))
	_trunk_joint("bend", ["Chest", "Spine", "UpperChest", "Hips"], _fwd, Vector2(-0.4, 0.4))
	_trunk_joint("arch", ["UpperChest", "Chest", "Spine", "Hips"], _left, Vector2(-0.5, 0.3))     # the mid-back: arching back (minus) or hunching
	_trunk_joint("pelvis", ["Hips"], _left, Vector2(-0.3, 0.3))
	_joint("neck", "Neck", "HeadTop", [[_up, Vector2(-1.15, 1.15)]], true, ["head"])
	for side in [1, -1]:
		var s := "Left" if side == 1 else "Right"
		var n := str(side)
		_joint("arm" + n, s + "UpperArm", s + "Hand",
			[[_fwd * side, Vector2(-0.35, 2.8), _arm_down(side)], [_left, Vector2(-0.95, 1.3)]], true,
			["uparm" + n, "forearm" + n, "hand" + n])
		_joint("elbow" + n, s + "LowerArm", s + "Hand", [[_bend_axis(side), Vector2(-0.05, 2.4)]], true, ["forearm" + n, "hand" + n])
		_joint("wrist" + n, s + "Hand", s + "Fingers", [[_bend_axis(side), Vector2(-0.9, 0.9)]], false, ["hand" + n])   # the hand waves either way, the way the elbow bends
		_joint("leg" + n, s + "UpperLeg", s + "Foot",
			[[_fwd * -side, Vector2(-HIP_OUT, 1.2)], [_left, Vector2(-0.95, 1.0)]], true, ["thigh" + n, "shin" + n])
		_joint("knee" + n, s + "LowerLeg", s + "Foot", [[_left, Vector2(-0.05, 2.2)]], true, ["shin" + n])
		_joint("ankle" + n, s + "Foot", s + "Toes", [[_left, Vector2(-0.6, 0.6)]], false, ["foot" + n])   # the foot points and pulls up, the way the knee bends


## a joint of the trunk, on the first of `bones` (roles) the model has that no other joint turns
## (failing that, the first it has: then it works but doesn't show its own turning). A thrust
## joint sits at its spot along the spine (GameData.THRUST_SPOT), not at the bone
func _trunk_joint(key: String, bones: Array, axis: Vector3, limits: Vector2) -> void:
	var have := bones.filter(func(role: String) -> bool: return bone_index(role) >= 0)
	var free := have.filter(func(role: String) -> bool: return not order.any(func(other: Joint) -> bool: return other.bone == bone_index(role)))
	if have.is_empty():
		push_warning("Patient: no joint '%s' (this model has none of %s)" % [key, ", ".join(bones)])
		return
	_joint(key, free[0] if not free.is_empty() else have[0], "Neck", [[axis, limits]], false, [])
	var j := get_joint(key)
	if GameData.THRUST_SPOT.has(key):
		var spot := _rest(_bones.Hips).lerp(_rest(_bones.Neck), GameData.THRUST_SPOT[key])
		j.spot_local = skel.get_bone_global_rest(j.bone).affine_inverse() * spot


## axes: [[axis, limits, base angle (optional)], ...]
func _joint(key: String, bone_name: String, end_name: String, axes: Array, heavy: bool, moves: Array) -> void:
	var b := bone_index(bone_name)
	if b < 0:
		push_warning("Patient: no joint '%s' (this model has no %s)" % [key, bone_name])
		return
	var j := Joint.new(key)
	j.bone = b
	j.end_bone = bone_index(end_name)
	var end := _end_rest(end_name)
	if j.end_bone < 0 and end != Vector3.INF:
		j.end_local = skel.get_bone_global_rest(b).affine_inverse() * end
	j.heavy = heavy and end != Vector3.INF
	j.posed = b != _bones.Hips and not order.any(func(other: Joint) -> bool: return other.bone == b)   # (the hips carry the whole body: never turned)
	j.moves = moves.filter(func(c): return caps.has(c))
	for ax in axes:
		j.add_axis(ax[0], ax[1], ax[2] if ax.size() > 2 else 0.0)
	joints[key] = j
	order.append(j)


# ---------------- the API ----------------

func get_joint(key: String) -> Joint:
	return joints.get(key)


func hold_joint(key: String) -> void:
	var j := get_joint(key)
	if j:
		j.take_hold()


func release_joint(key: String) -> void:
	var j := get_joint(key)
	if j:
		j.grab = false


## where your hand wants a held joint (allowed a little past its range: forcing it)
func set_target(key: String, angles: Array) -> void:
	var j := get_joint(key)
	if j == null:
		return
	for i in mini(angles.size(), j.tg.size()):
		var most := j.target_range(i, FORCE_MARGIN)
		j.tg[i] = clampf(angles[i], most.x, most.y)


func bone_world(bone: int) -> Vector3:
	return Geom.bone_world(skel, bone)


func bone_transform(bone: int) -> Transform3D:
	return skel.global_transform * skel.get_bone_global_pose(bone)


## the model's bone that plays a part (a BodyRig role: "LeftUpperArm", "HeadTop"...), or -1
func bone_index(bone_name: String) -> int:
	if not _bones.has(bone_name):
		_bones[bone_name] = rig.bone(skel, bone_name)
	return _bones[bone_name]


## how thick the body is around a joint (the radius of the part it moves)
func joint_radius(j: Joint) -> float:
	var part: String = j.moves[0] if not j.moves.is_empty() else "torso"
	return float(caps[part].r) if caps.has(part) else 0.08


## give a stuck joint its pressure point: the spot of skin over it on the side `facing` (world)
## now. It's kept in the bone's space, so it stays on that spot of skin as the body moves.
func set_pressure_point(j: Joint, facing: Vector3) -> void:
	j.spot_side = (bone_transform(j.bone).basis.orthonormalized().inverse() * facing).normalized()


## a stuck joint's pressure point: the one spot of skin over it where it's sore (where the inflamed
## patch shows and pressing draws a moan). Joints without one: the top of the joint.
func pressure_point(j: Joint) -> Vector3:
	return skin_along(j.pivot_w, pressure_side(j), _own_parts(j))


## the body parts a joint's own skin is on: the part right past it and what that's joined to (a
## shoulder: the upper arm and the chest). Not the rest of the limb, or another limb lying over it
func _own_parts(j: Joint) -> Array:
	if not _own.has(j.key):
		var first := ""
		var best := INF
		for n in j.moves:                            # the part it carries that starts at the joint
			var d := Geom.seg_dist(j.pivot_w, caps[n].pa, caps[n].pb)
			if d < best:
				best = d
				first = n
		var parts: Array = [first] if first != "" else []
		for n in caps:
			if first != "" and not (n in j.moves) and _attached(first, n):
				parts.append(n)
		_own[j.key] = parts
	return _own[j.key]


## the body parts a joint's own skin is on (its inflamed patch shows on these only)
func own_parts(j: Joint) -> Array:
	return _own_parts(j)


## which way a joint's pressure point lies from it (world)
func pressure_side(j: Joint) -> Vector3:
	if j.spot_side == Vector3.ZERO:
		return Vector3.UP
	return (bone_transform(j.bone).basis.orthonormalized() * j.spot_side).normalized()


## where the skin is, going out from a point inside the body along `dir`: the last point still inside
## the body's capsules (the shapes it collides with), so it follows the real thickness there
## parts: only these body parts count (all of them if empty)
func skin_along(from: Vector3, dir: Vector3, parts: Array = []) -> Vector3:
	var last := 0.0
	var t := 0.0
	while t <= SKIN_SEARCH:                      # coarse steps out to the last point inside...
		if _inside(from + dir * t, parts):
			last = t
		t += SKIN_STEP
	var lo := last
	var hi := last + SKIN_STEP
	for i in 5:                                  # ...then halve the step to find the edge
		var mid := (lo + hi) * 0.5
		if _inside(from + dir * mid, parts):
			lo = mid
		else:
			hi = mid
	return from + dir * lo


func _inside(p: Vector3, parts: Array = []) -> bool:
	for n in (parts if not parts.is_empty() else caps.keys()):
		var c: Dictionary = caps[n]
		if Geom.seg_dist(p, c.pa, c.pb) <= float(c.r):
			return true
	return false


## how far along a body part a point is: 0 at its start (the hips, for the back) .. 1 at its end
func along_part(part: String, p: Vector3) -> float:
	if not caps.has(part):
		return 0.0
	var a: Vector3 = caps[part].pa
	var ab: Vector3 = caps[part].pb - a
	return clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)


## the bone a point on a body part should stick to (so a pin or grip moves with the body under it)
func bone_for_point(part: String, p: Vector3) -> int:
	if part == "torso":
		var best := -1
		var bd := INF
		for n in TORSO_BONES:
			if n == "Neck":                          # (a hand on the trunk doesn't ride the neck: that turns with the head)
				continue
			var i: int = _bones[n]
			if i >= 0 and bone_world(i).distance_to(p) < bd:
				bd = bone_world(i).distance_to(p)
				best = i
		return best
	return caps[part].a if caps.has(part) else -1


## the best pin spots for a joint, on the surface facing up (works in any position)
func pin_spots(key: String) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for spot in GameData.PIN_SPOTS.get(key, []):
		if caps.has(spot[0]):
			var c: Dictionary = caps[spot[0]]
			out.append((c.pa as Vector3).lerp(c.pb, spot[1]) + Vector3.UP * float(c.r) * 0.9)
	return out


## how well a pin at this point holds a joint: 1 right on a best spot, 0 too far away to help
## A spot on the trunk is really a band across it: a hand anywhere across the body at that height
## holds as well as one in the middle (pinning a shoulder beside the joint, or either hip bone)
func hold_quality(key: String, pin: Vector3) -> float:
	var best := 0.0
	for spot: Array in GameData.PIN_SPOTS.get(key, []):
		if not caps.has(spot[0]):
			continue
		var c: Dictionary = caps[spot[0]]
		var at: Vector3 = (c.pa as Vector3).lerp(c.pb, spot[1]) + Vector3.UP * float(c.r) * 0.9
		var off := at.distance_to(pin)
		if spot[0] == "torso":
			var axis: Vector3 = (c.pb as Vector3) - (c.pa as Vector3)
			var up_it := (pin - (c.pa as Vector3)).dot(axis) / maxf(axis.length_squared(), 0.0001)
			var to_trunk := Geom.seg_dist(pin, c.pa, c.pb) - float(c.r)
			var on_trunk := to_trunk <= ON_TRUNK * size and not _on_arm_more(pin, to_trunk)
			if on_trunk and up_it > -0.1 and up_it < 1.1:
				off = absf(up_it - float(spot[1])) * axis.length()
		best = maxf(best, clampf(1.0 - off / (PIN_FALLOFF * size), 0.0, 1.0))
	return best


## a point nearer an upper arm's surface than `to_trunk` (how far it is from the trunk's): a hand
## on an arm lying against the side isn't on the trunk
func _on_arm_more(p: Vector3, to_trunk: float) -> bool:
	for n in ["uparm1", "uparm-1"]:
		if caps.has(n) and Geom.seg_dist(p, caps[n].pa, caps[n].pb) - float(caps[n].r) < to_trunk:
			return true
	return false


## how the body lies right now, in the world: [its left, its head-ward, its front] (unit vectors)
func body_axes() -> Array:
	var lw := bone_world(_bones.LeftUpperArm) - bone_world(_bones.RightUpperArm)
	var uw := (bone_world(_bones.Head) - bone_world(_bones.Hips)).normalized()
	lw = (lw - uw * lw.dot(uw)).normalized()
	return [lw, uw, lw.cross(uw).normalized()]


## 0 face down, 1 on a side, 2 on the back (from which way the chest faces)
func pose_index() -> int:
	var front: Vector3 = body_axes()[2]
	if front.y > 0.6:
		return 2
	if front.y < -0.6:
		return 0
	return 1


## check_reach: the wall must be reachable from how the body lies now (off when the joint will be
## worked in another position, after a roll)
func make_walls(key: String, two_way: bool, cracks: Vector2i, check_reach := true) -> Array[StuckWall]:
	return WallMaker.make(self, key, two_way, cracks, check_reach)


## which way pressing into a wall pushes the far end of the limb (world)
func push_dir(j: Joint, w: StuckWall) -> Vector3:
	var p := Vector3.ZERO
	for d in mini(w.dir.size(), j.axis_w.size()):
		p += j.axis_w[d].cross(j.end_w - j.pivot_w) * w.dir[d]
	return p


## force your pin doesn't hold slides the whole body along the table
func slide_body(push: Vector3, speed: float, dt: float, max_slide := 0.15) -> void:
	push.y = 0.0
	if push.length() < 0.0001:
		return
	var np := global_position + push.normalized() * speed * dt
	var off := Vector3(np.x - _home.x, 0.0, np.z - _home.z).limit_length(max_slide)
	global_position = Vector3(_home.x + off.x, global_position.y, _home.z + off.z)


func roll(dir: int) -> bool:
	if not _roller.start(dir):
		return false
	for j in order:
		j.grab = false
	return true


func is_rolling() -> bool:
	return _roller != null and _roller.is_rolling()


## how they lie, in quarter turns: 0 on the back, 1 / -1 on a side, 2 face down
func quarters() -> int:
	return _roller.quarters()


## they rock a little the way a roll of `dir` would turn them, and settle back
func rock(dir: int) -> void:
	_roller.rock(dir)


func is_settled() -> bool:
	return _settled and not is_rolling()


## turn them over onto their front at once (a patient who comes in lying face down)
func lie_face_down() -> void:
	_apply()                                         # (where the body is right now: it may just have been put back)
	_refresh_caps()
	if pose_index() == 0 or not caps.has("torso"):
		return
	var spine: Vector3 = body_axes()[1]
	spine.y = 0.0
	var rot := Basis(spine.normalized(), PI)
	var c: Vector3 = (caps.torso.pa + caps.torso.pb) * 0.5
	global_transform = Transform3D(rot * global_basis, c + rot * (global_position - c))
	lie_down()


## lay the body down on whatever is under it (after a roll, or a new visit)
func lie_down() -> void:
	_settled = false


## back to how they lay at the start: nothing stuck, relaxed, not slid or rolled; and their build
## (body_size: 1 = the model as it is)
func reset_visit(body_size := 1.0) -> void:
	size = body_size
	global_transform = Transform3D(_start.basis.scaled_local(Vector3.ONE * size), _start.origin)
	for c in caps.values():
		c.r = float(c.r0) * size
	posture.reset()
	_roller.cancel()
	_tidy = 0.0
	_was_rolling = false
	for j in order:
		j.reset()
	looks.clear()
	if lie_on != null:                               # (whatever their size, their hips go on the marker)
		_apply()
		_refresh_caps()
		_lie_on_marker()
	lie_down()


# ---------------- physics ----------------

## the body is simulated on physics ticks but drawn every frame between the last two, so it moves
## smoothly at any frame rate
func _process(_dt: float) -> void:
	if skel != null and not _roller.is_rolling():
		_pose_between(Engine.get_physics_interpolation_fraction())


func _physics_process(dt: float) -> void:
	if skel == null:
		return
	var space := get_world_3d().direct_space_state
	var rolling := _roller.step(dt)
	if _was_rolling and not rolling:
		_tidy = TIDY_TIME
	_was_rolling = rolling
	if rolling:
		_rest_on_table(space)                        # (turning over, the trunk stays on the table)
	elif not _settled:
		_settle_on_table(space)
	posture.ease(dt)
	_ease_forcing(dt)
	for j in order:
		j.a_before = j.a.duplicate()
		_step(j, dt)
	_tidy_limbs(dt)
	_hold_at_walls()
	_apply()
	_refresh_caps()
	_project(space)                                  # (also while they're turned over: the limbs come round over the table, not through it)


func _ease_forcing(dt: float) -> void:
	for j in order:
		if not j.grab:
			continue
		for i in j.tg.size():
			if j.tg[i] > j.lim[i].y:
				j.tg[i] = maxf(j.lim[i].y, j.tg[i] - FORCE_EASE * dt)
			elif j.tg[i] < j.lim[i].x:
				j.tg[i] = minf(j.lim[i].x, j.tg[i] + FORCE_EASE * dt)


## muscle (or your hand), gravity, and the joint's range
func _step(j: Joint, dt: float) -> void:
	var k := held_stiffness if j.grab else muscle_tone
	var c := held_damp if j.grab else muscle_damp
	for i in j.a.size():
		var target: float = j.tg[i] if j.grab else 0.0
		var acc := k * (target - j.a[i]) - c * j.v[i]
		if j.heavy and i < j.axis_w.size():
			acc += _gravity_acc(j, i) * ((1.0 - held_support) if j.grab else 1.0)   # your hand carries a held limb's weight
		j.v[i] += acc * dt
		if j.touching:
			j.v[i] *= exp(-contact_damp * dt)        # contact soaks up motion: resting limbs settle
		j.a[i] = clampf(j.a[i] + j.v[i] * dt, j.lim[i].x, j.lim[i].y)
		if j.a[i] == j.lim[i].x or j.a[i] == j.lim[i].y:
			j.v[i] *= -0.25


## turned over, an arm can be left lying across the back or the chest, or a leg folded over the
## other, where it's in the way of your hands. For a moment after a roll they straighten their
## limbs out (any you aren't holding), as a person does when they've been turned
func _tidy_limbs(dt: float) -> void:
	if _tidy <= 0.0:
		return
	_tidy -= dt
	var k := 1.0 - exp(-TIDY_RATE * dt)
	for key: String in LIMBS:
		var j := get_joint(key)
		if j == null or j.grab:
			continue
		for i in j.a.size():
			j.a[i] = lerpf(j.a[i], 0.0, k)
			j.v[i] = 0.0


## gravity's pull on a limb, as a rod turning about its joint
func _gravity_acc(j: Joint, i: int) -> float:
	var r := (j.end_w - j.pivot_w) * 0.5
	var len2 := r.length_squared()
	if len2 < 0.0001:
		return 0.0
	var torque := r.cross(Vector3.DOWN * _g * gravity_strength).dot(j.axis_w[i])
	return torque / (len2 * 4.0 / 3.0)


## stuck joints go no further than their wall (plus however much it has given). Your hand can't
## aim much past the wall, and once it's on the wall it stays there until you clearly pull away.
func _hold_at_walls() -> void:
	for j in order:
		j.at_wall = false
		for w in j.walls:
			if not w.done:
				_hold_at_wall(j, w)


func _hold_at_wall(j: Joint, w: StuckWall) -> void:
	var at := w.at_now(tension)
	var aim := w.along(j.tg)
	w.shove = maxf(0.0, w.shove - SHOVE_FADE * get_physics_process_delta_time())
	if aim - at > 0.02 + w.soft:                     # (your hand can drag it a little past: w.soft)
		if j.grab:
			w.shove = minf(SHOVE_MOST, w.shove + aim - (at + 0.02 + w.soft))   # (it wouldn't come: you're shoving at it)
		_move_along(j.tg, w.dir, at + 0.02 + w.soft - aim)
		aim = at + 0.02 + w.soft
	if not j.grab:
		w.shove = 0.0
	if j.grab and aim > at + 0.004:
		w.contact = true
	elif not j.grab or (aim < minf(at, w.along(j.a)) - 0.08 and not w.out):   # (out of its socket: held, it stays out at its stop, so the mouse only slides it across, finding the line)
		w.contact = false
	if w.contact and aim < at + 0.02:
		_move_along(j.tg, w.dir, at + 0.02 - aim)
	var now := w.along(j.a)
	if w.out and w.contact and j.grab and now < at:  # (out of its socket, held: it stays out at its stop, whichever way you slide it across)
		_move_along(j.a, w.dir, at - now)
		now = at
	elif w.contact and j.grab and not j.touching and now < at:
		var up := minf(at - now, HOLD_UP * get_physics_process_delta_time())   # (your hand holds it up at its stop: its own weight doesn't sag it off, unless it lies on something)
		_move_along(j.a, w.dir, up)
		now += up
	w.close = clampf(now / maxf(at, 0.01), 0.0, 1.0)
	if now > at - w.near():
		j.at_wall = true
	if j.leaned_on:                                  # your weight on its sore spot presses it on its stop, wherever the limb lies
		w.contact = true
		w.close = 1.0
		j.at_wall = true
	var lim := w.limit(tension) + w.soft
	if now > lim:
		_move_along(j.a, w.dir, lim - now)
		var into := w.along(j.v)
		if into > 0.0:
			_move_along(j.v, w.dir, -into)


static func _move_along(values: Array[float], dir: Array[float], amount: float) -> void:
	for d in dir.size():
		values[d] += amount * dir[d]


## pose the skeleton between the angles at the start (t 0) and end (t 1) of the last tick: for
## drawing only (the next tick poses it exactly again before using it)
func _pose_between(t: float) -> void:
	for j in order:
		if j.a_before.size() != j.a.size() or not j.posed:
			continue
		var q := Quaternion.IDENTITY
		for i in j.axes.size():
			q = Quaternion(j.axes[i], lerpf(j.a_before[i], j.a[i], t) + j.base[i] + j.posture[i]) * q
		var rest_g := skel.get_bone_global_rest(j.bone).basis
		var p := skel.get_bone_parent(j.bone)
		var parent_now := Basis.IDENTITY
		var parent_rest := Basis.IDENTITY
		if p >= 0:
			parent_now = skel.get_bone_global_pose(p).basis
			parent_rest = skel.get_bone_global_rest(p).basis
		var want := parent_now * parent_rest.inverse() * Basis(q) * rest_g
		skel.set_bone_pose_rotation(j.bone, (parent_now.inverse() * want).get_rotation_quaternion())


## pose the skeleton from the joint angles, and refresh each joint's world axes, pivot and end
func _apply() -> void:
	posture.apply_shrugs()
	_pose(order)


## pose these joints (in order), and work out where they and their axes are now
func _pose(joints: Array) -> void:
	var gb := skel.global_basis
	for j: Joint in joints:
		var q := Quaternion.IDENTITY
		for i in j.axes.size():
			q = Quaternion(j.axes[i], j.a[i] + j.base[i] + j.posture[i]) * q
		var rest_g := skel.get_bone_global_rest(j.bone).basis
		var p := skel.get_bone_parent(j.bone)
		var parent_now := Basis.IDENTITY
		var parent_rest := Basis.IDENTITY
		if p >= 0:
			parent_now = skel.get_bone_global_pose(p).basis
			parent_rest = skel.get_bone_global_rest(p).basis
		var parent_turn := parent_now * parent_rest.inverse()
		var want := parent_turn * Basis(q) * rest_g
		if j.posed:
			skel.set_bone_pose_rotation(j.bone, (parent_now.inverse() * want).get_rotation_quaternion())
		# each axis's real direction right now: the rotations applied after it (e.g. lift after swing) tilt it
		j.axis_w.clear()
		for i in j.axes.size():
			var later := Quaternion.IDENTITY
			for k in range(i + 1, j.axes.size()):
				later = Quaternion(j.axes[k], j.a[k] + j.base[k] + j.posture[k]) * later
			j.axis_w.append((gb * (parent_turn * (later * j.axes[i]))).normalized())
		j.pivot_w = bone_world(j.bone) if j.spot_local == null else bone_transform(j.bone) * (j.spot_local as Vector3)
		if j.end_bone >= 0:
			j.end_w = bone_world(j.end_bone)
		elif j.end_local != null:
			j.end_w = bone_transform(j.bone) * (j.end_local as Vector3)


func _refresh_caps() -> void:
	_measure_caps(caps.values())


func _measure_caps(some: Array) -> void:
	for c: Dictionary in some:
		if c.has("sa"):                              # (a part set off from its bones: the trunk, centred in the body rather than on the spine)
			c.pa = bone_transform(c.a) * (c.sa as Vector3)
			c.pb = bone_transform(c.b) * (c.sb as Vector3)
		else:
			c.pa = bone_world(c.a)
			c.pb = bone_world(c.b) if c.b >= 0 else bone_transform(c.a) * (c.tip as Vector3)
		var pa: Vector3 = c.pa
		var pb: Vector3 = c.pb
		var i: int = c.i
		if i < 0:                                    # (not counted yet: _build_hits)
			continue
		var ab := pb - pa
		_c_a[i] = pa
		_c_ab[i] = ab
		_c_inv[i] = 1.0 / maxf(ab.length_squared(), 0.0001)
		_c_r[i] = c.r
		_c_mid[i] = (pa + pb) * 0.5                  # (a ball round all of it: what's further off than that can't touch it)
		_c_out[i] = pa.distance_to(pb) * 0.5 + float(c.r)


# ---------------- contact ----------------

## how far a ball of radius r at p sits below the surface under it (0 if above it)
func _sink(space: PhysicsDirectSpaceState3D, p: Vector3, r: float) -> float:
	var floor_y := _floor_under(space, p)
	return 0.0 if floor_y == -INF else maxf(0.0, floor_y + r - p.y)


## the height of the table or floor under p (-INF if none), raycast once per cell per tick
func _floor_under(space: PhysicsDirectSpaceState3D, p: Vector3) -> float:
	var cell := Vector2i(floori(p.x / FLOOR_CELL), floori(p.z / FLOOR_CELL))
	if not _floor.has(cell):
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.3, p + Vector3.DOWN * 1.0, contact_mask)
		var hit := space.intersect_ray(q)
		_floor[cell] = -INF if hit.is_empty() else float(hit.position.y)
	return _floor[cell]


## for each joint, which other parts each part it moves can run into (not its own parts, not the
## parts it's joined to): worked out once, so contact doesn't re-check names every tick
func _build_hits() -> void:
	var count := 0
	for n in caps:
		caps[n].i = count
		count += 1
	for v: PackedVector3Array in [_c_a, _c_ab, _c_mid]:
		v.resize(count)
	for v: PackedFloat64Array in [_c_inv, _c_r, _c_out]:
		v.resize(count)
	_hits.clear()
	for j in order:
		var per_part: Array = []                     # [[the part, the others (their numbers)]...]
		for n in j.moves:
			var others := PackedInt32Array()
			for other in caps:
				if not (other in j.moves) and not _attached(n, other):
					others.append(caps[other].i)
			per_part.append([int(caps[n].i), others])
		_hits[j.key] = per_part
	_refresh_caps()


## for each joint, what it carries: the joints that move when it does (itself first, in order), and the
## parts. Worked out once: contact moves one joint at a time, many times a tick
func _build_carried() -> void:
	_carried.clear()
	for j in order:
		var joints: Array = order.filter(func(o: Joint) -> bool: return _under(o.bone, j.bone) or (o.end_bone >= 0 and _under(o.end_bone, j.bone)))
		var parts: Array = caps.values().filter(func(c: Dictionary) -> bool: return _under(c.a, j.bone) or (int(c.b) >= 0 and _under(c.b, j.bone)))
		_carried[j.key] = [joints, parts]


## a bone is `top`, or hangs from it
func _under(bone: int, top: int) -> bool:
	while bone >= 0:
		if bone == top:
			return true
		bone = skel.get_bone_parent(bone)
	return false


static func _attached(x: String, y: String) -> bool:
	for pair in ATTACHED:
		if (pair[0] == x and pair[1] == y) or (pair[0] == y and pair[1] == x):
			return true
	return false


## how deep the parts this joint carries sit inside the table/floor and the rest of the body,
## if the joint were turned by `turn` about its pivot (identity = as it is now)
func penetration(j: Joint, turn: Basis, space: PhysicsDirectSpaceState3D) -> float:
	var total := 0.0
	var past_body := _tidy > 0.0 and j.key in LIMBS      # (a limb on its way back to where it lies isn't stopped by the body it was left lying on)
	var carried: Array = _hits[j.key]
	var pivot := j.pivot_w
	for one: Array in carried:
		var me: int = one[0]
		var a := pivot + turn * (_c_a[me] - pivot)
		var b := pivot + turn * (_c_a[me] + _c_ab[me] - pivot)
		var mr := _c_r[me]
		# only the parts near enough to be touched at all (most aren't: this is most of the work)
		_near.clear()
		if not past_body:
			var mid := (a + b) * 0.5
			var out := a.distance_to(b) * 0.5 + mr
			var others: PackedInt32Array = one[1]
			for o in others:
				var far := out + _c_out[o]
				if mid.distance_squared_to(_c_mid[o]) < far * far:
					_near.append(o)
		for t: float in SAMPLES:
			var p := a.lerp(b, t)
			var r := mr * lerpf(1.0, TAPER, t)             # limbs are thinner toward the wrist / ankle
			var cell := Vector2i(floori(p.x / FLOOR_CELL), floori(p.z / FLOOR_CELL))
			var ground: Variant = _floor.get(cell)
			if ground == null:
				ground = _floor_under(space, p)
			var sunk: float = float(ground) + r - p.y - SLOP   # (how far a ball there sits below the surface under it)
			if sunk > 0.0:
				total += sunk
			for o in _near:
				var oa := _c_a[o]
				var oab := _c_ab[o]
				var deep := r + _c_r[o] * (1.0 - GIVE) - SLOP - p.distance_to(oa + oab * clampf((p - oa).dot(oab) * _c_inv[o], 0.0, 1.0))
				if deep > 0.0:
					total += deep
	return total


## position-based contact: for each joint (from the trunk out), find how its angles change the
## overlap and move it straight to the surface; remove speed into the surface; resting limbs keep still
func _project(space: PhysicsDirectSpaceState3D) -> void:
	_floor.clear()                               # the body (and table cells under it) may have moved
	for j in order:
		j.touching = false
	for it in push_iterations:
		var moved := false
		for j in _contact_order:                 # (from the trunk out: an arm coming down onto the body stops at the
			if _push_out(j, space):              # shoulder. Hands first, the elbow folded the forearm up out of the
			                                     # chest instead, and it stood there in the air, twitching. But a knee
			                                     # before its hip: a heel on the table straightens the knee, where the
			                                     # hip lifted the leg, and the knee crept up bent)
				moved = true
				_pose(_carried[j.key][0])            # (only what this joint carries has moved)
				_measure_caps(_carried[j.key][1])
		if not moved:
			break
	for j in order:
		if j.touching and not j.grab:
			_hold_still(j)
			for i in j.v.size():
				j.v[i] *= FRICTION
	_apply()
	_refresh_caps()


## one Newton step out of whatever joint j's parts are in; false if it was free
func _push_out(j: Joint, space: PhysicsDirectSpaceState3D) -> bool:
	if j.moves.is_empty() or j.axis_w.is_empty():
		return false
	var p0 := penetration(j, Basis.IDENTITY, space)
	if p0 <= 0.0:
		return false
	j.touching = true
	var e := 0.01
	var grad: Array[float] = []
	var g2 := 0.0
	for i in j.axis_w.size():
		var gi := (penetration(j, Basis(j.axis_w[i], e), space) - penetration(j, Basis(j.axis_w[i], -e), space)) / (2.0 * e)
		grad.append(gi)
		g2 += gi * gi
	if g2 < 0.000001:
		return false
	j.contact_normal = grad
	for i in grad.size():
		var step := clampf(-p0 * grad[i] / g2 * RELAX, -0.08, 0.08)
		j.a[i] = clampf(j.a[i] + step, j.lim[i].x, j.lim[i].y)
	if j.grab:                                       # your hand can't push it back in, but it can slide it
		var aim_in := 0.0                            # along what it touches: only the inward part of its
		for i in grad.size():                        # aim is taken away, so it glides instead of buzzing
			aim_in += (j.tg[i] - j.a[i]) * grad[i]
		if aim_in > 0.0:
			for i in grad.size():
				j.tg[i] -= aim_in * grad[i] / g2
	var into := 0.0
	for i in grad.size():
		into += j.v[i] * grad[i]
	if into > 0.0:
		for i in grad.size():
			j.v[i] -= into * grad[i] / g2
	return true


## static friction for a resting limb you aren't holding: this frame it may only have moved straight
## toward or away from what it rests on, never slid along it. Without this, muscle and gravity
## pulling it in and the contact pushing it out at an angle ratchet it slowly across the body.
func _hold_still(j: Joint) -> void:
	var n := j.contact_normal
	if n.size() != j.a.size() or j.a_before.size() != j.a.size():
		return
	var n2 := 0.0
	var along := 0.0
	var v_along := 0.0
	for i in n.size():
		n2 += n[i] * n[i]
		along += (j.a[i] - j.a_before[i]) * n[i]
		v_along += j.v[i] * n[i]
	if n2 < 0.000001:
		return
	for i in n.size():
		j.a[i] = clampf(j.a_before[i] + n[i] * along / n2, j.lim[i].x, j.lim[i].y)
		j.v[i] = n[i] * v_along / n2


## lay the body on what's under it: the trunk decides the height, the limbs then settle themselves
## (after a roll they hang loose, and would otherwise prop the body up in the air)
func _settle_on_table(space: PhysicsDirectSpaceState3D) -> void:
	_settled = true
	_rest_on_table(space)
	_home = global_position
	_tidy = maxf(_tidy, TIDY_TIME)                   # (laid down, they lie straight: left to fall, a knee folds before the heel lands, and stays propped up)


## move the body straight up or down so its trunk and head just touch what's under them
func _rest_on_table(space: PhysicsDirectSpaceState3D) -> void:
	_refresh_caps()
	var lowest := INF
	for cn in ["torso", "head"]:
		if not caps.has(cn):
			continue
		var c: Dictionary = caps[cn]
		for t in SAMPLES + [0.0]:
			var p: Vector3 = (c.pa as Vector3).lerp(c.pb, t)
			var r: float = c.r * lerpf(1.0, TAPER, t)
			var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.3, p + Vector3.DOWN * 1.0, contact_mask)
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				lowest = minf(lowest, (p.y - r) - hit.position.y)
	if lowest == INF:
		return
	global_position.y -= lowest - 0.002               # rest 2 mm above, just touching
	_apply()
	_refresh_caps()
