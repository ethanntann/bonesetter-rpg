class_name XraySkeleton
extends Node3D
## A rigged skeleton model shown inside the patient during x-ray. It's lined up with the patient
## (height, up, front, hips), and every frame each of its bones copies how the matching patient
## bone has turned since rest, and is moved onto the patient bone's exact spot (the two rigs have
## different proportions, so copying turns alone leaves hands and spine several cm off). The rest
## poses differ too (e.g. arms lower in one), so each bone is first corrected to point where the
## patient's bone points at rest.
## Built by PatientLooks under the patient's Skeleton3D.

## model bone (name without its trailing _NN) -> [patient bone, model child, patient child]
## (the children say which way each bone points, for the rest-pose correction)
const MAP := {
	"Bip01_Pelvis": ["Hips", "Bip01_Spine", "Spine"],
	"Bip01_Spine": ["Spine", "Bip01_Spine1", "Chest"],
	"Bip01_Spine1": ["Chest", "Bip01_Spine2", "UpperChest"],
	"Bip01_Spine2": ["UpperChest", "Bip01_Neck1", "Neck"],
	"Bip01_Neck1": ["Neck", "Bip01_Head1", "Head"],
	"Bip01_Head1": ["Head", "Bip01_Head2", "HeadTop"],
	"Bip01_L_Clavicle": ["LeftShoulder", "Bip01_L_UpperArm", "LeftUpperArm"],
	"Bip01_L_UpperArm": ["LeftUpperArm", "Bip01_L_Forearm", "LeftLowerArm"],
	"Bip01_L_Forearm": ["LeftLowerArm", "Bip01_L_Hand", "LeftHand"],
	"Bip01_L_Hand": ["LeftHand", "Bip01_L_Finger1", "LeftFingers"],
	"Bip01_R_Clavicle": ["RightShoulder", "Bip01_R_UpperArm", "RightUpperArm"],
	"Bip01_R_UpperArm": ["RightUpperArm", "Bip01_R_Forearm", "RightLowerArm"],
	"Bip01_R_Forearm": ["RightLowerArm", "Bip01_R_Hand", "RightHand"],
	"Bip01_R_Hand": ["RightHand", "Bip01_R_Finger1", "RightFingers"],
	"Bip01_L_Thigh": ["LeftUpperLeg", "Bip01_L_Calf", "LeftLowerLeg"],
	"Bip01_L_Calf": ["LeftLowerLeg", "Bip01_L_Foot", "LeftFoot"],
	"Bip01_L_Foot": ["LeftFoot", "Bip01_L_Toe0", "LeftToes"],
	"Bip01_R_Thigh": ["RightUpperLeg", "Bip01_R_Calf", "RightLowerLeg"],
	"Bip01_R_Calf": ["RightLowerLeg", "Bip01_R_Foot", "RightFoot"],
	"Bip01_R_Foot": ["RightFoot", "Bip01_R_Toe0", "RightToes"],
}

## bones resized to the patient's own length of that part (the trunk keeps the overall fit)
const SIZED := ["Bip01_Head1", "Bip01_L_UpperArm", "Bip01_L_Forearm", "Bip01_L_Hand", "Bip01_R_UpperArm",
	"Bip01_R_Forearm", "Bip01_R_Hand", "Bip01_L_Thigh", "Bip01_L_Calf", "Bip01_L_Foot", "Bip01_R_Thigh",
	"Bip01_R_Calf", "Bip01_R_Foot"]
const SIZE_RANGE := Vector2(0.6, 2.0)

static var MASK_MATERIAL: ShaderMaterial = _mask_material()

static var _reached := {}                # what _reach found, so each body is measured once
var rig: BodyRig                         # which of the patient's bones is which (set before setup)
var _patient_skel: Skeleton3D
var _skel: Skeleton3D                    # the model's skeleton
var _pairs: Array = []                   # [model bone, patient bone, rest correction, size], parents first
var _to_patient := Basis.IDENTITY        # model skeleton space -> patient skeleton space (rotation)
var _material: ShaderMaterial
var _shifts := {}                        # patient bone -> [world offset, the bones below it move too]
var _meshes: Array = []                  # the model's meshes
var _strength := 0.0                     # how far into x-ray (set_look)
var _masked := false                     # drawn for the impact frame's mask instead (set_mask)


## false if the model has no skeleton or none of the bones match
func setup(patient_skel: Skeleton3D, model_scene: PackedScene) -> bool:
	_patient_skel = patient_skel
	var model := model_scene.instantiate()
	add_child(model)
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		push_warning("XraySkeleton: the model has no skeleton")
		return false
	_skel = found[0]
	var by_name := _bones_by_base_name()
	_line_up(by_name)
	_to_patient = _rotation(_patient_skel).inverse() * _rotation(_skel)
	_pair_bones(by_name)
	_material = ShaderMaterial.new()
	_material.shader = preload("res://patient/xray_bone.gdshader")
	_meshes = model.find_children("*", "MeshInstance3D", true, false)
	for mi in _meshes:
		(mi as MeshInstance3D).material_override = _material
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ap in model.find_children("*", "AnimationPlayer", true, false):
		(ap as AnimationPlayer).stop()
	return not _pairs.is_empty()


## how see-through-ready it is (0 hidden .. 1 fully shown), and the joint glowing gold
func set_look(strength: float, hot_point: Vector3, hot_radius: float) -> void:
	_strength = strength
	visible = strength > 0.02 or _masked
	_material.set_shader_parameter("strength", strength)
	_material.set_shader_parameter("hot_point", hot_point)
	_material.set_shader_parameter("hot_radius", hot_radius)


## on: drawn plain on render layer `layer` alone, for the impact frame (ImpactMasks), and not in the
## x-ray; off: back to the x-ray
func set_mask(on: bool, layer: int) -> void:
	_masked = on
	var mask_mat: Material = MASK_MATERIAL if on else _material
	for mi in _meshes:
		(mi as MeshInstance3D).material_override = mask_mat
		(mi as MeshInstance3D).layers = (1 << (layer - 1)) if on else 1
	visible = _strength > 0.02 or on
	if on:
		follow()


## draw a patient bone out of place by `offset` (world), and with `chain` everything below it too
## (a limb out of its socket); without, the bone alone slips (a vertebra)
func set_shift(patient_bone: int, offset: Vector3, chain: bool) -> void:
	if offset.length_squared() < 0.0000001:
		_shifts.erase(patient_bone)
	else:
		_shifts[patient_bone] = [offset, chain]


func clear_shifts() -> void:
	_shifts.clear()


## red fracture lines spreading `radius` around `point` (amount 0 = none)
func set_fracture(point: Vector3, radius: float, amount: float) -> void:
	_material.set_shader_parameter("crack_point", point)
	_material.set_shader_parameter("crack_radius", radius)
	_material.set_shader_parameter("crack_amount", amount)


## copy the patient's pose: each bone turns the way its patient bone has turned since rest, and
## sits where its patient bone is
func follow() -> void:
	if not visible:
		return
	var to_model := _to_patient.inverse()
	var world_to_model := _skel.global_transform.affine_inverse()
	for p in _pairs:
		var mb: int = p[0]
		var pb: int = p[1]
		var correction: Basis = p[2]
		var size: float = p[3]
		var turned := _patient_skel.get_bone_global_pose(pb).basis.orthonormalized() * _patient_skel.get_bone_global_rest(pb).basis.orthonormalized().inverse()
		var want := to_model * turned * correction * _to_patient * _skel.get_bone_global_rest(mb).basis.orthonormalized()
		var parent := _skel.get_bone_parent(mb)
		var parent_pose := _skel.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
		var at := world_to_model * (_patient_skel.global_transform * _patient_skel.get_bone_global_pose(pb).origin + _shift_for(pb))
		_skel.set_bone_pose_position(mb, parent_pose.affine_inverse() * at)
		_skel.set_bone_pose_rotation(mb, (parent_pose.basis.orthonormalized().inverse() * want).get_rotation_quaternion())
		_skel.set_bone_pose_scale(mb, Vector3.ONE * (size / parent_pose.basis.get_scale().x))


## how far a patient bone is drawn out of place: its own shift plus any chain shift above it
func _shift_for(pb: int) -> Vector3:
	var out := Vector3.ZERO
	for b in _shifts:
		var s: Array = _shifts[b]
		if b == pb or (s[1] and _is_under(pb, b)):
			out += s[0]
	return out


func _is_under(bone: int, above: int) -> bool:
	var b := _patient_skel.get_bone_parent(bone)
	while b >= 0:
		if b == above:
			return true
		b = _patient_skel.get_bone_parent(b)
	return false


## model bones by their name without the exporter's trailing number ("Bip01_Spine1_012" -> "Bip01_Spine1")
func _bones_by_base_name() -> Dictionary:
	var out := {}
	var trailing := RegEx.create_from_string("_\\d+$")
	for b in _skel.get_bone_count():
		out[trailing.sub(_skel.get_bone_name(b), "")] = b
	return out


## turn, scale and move the model so its rest body matches the patient's rest body
func _line_up(by_name: Dictionary) -> void:
	var p_hips := _patient_rest("Hips")
	var p_up := _patient_rest("Head") - p_hips
	var p_left := _patient_rest("LeftUpperArm") - _patient_rest("RightUpperArm")
	var m_up := _model_rest(by_name, "Bip01_Head1") - _model_rest(by_name, "Bip01_Pelvis")
	var m_left := _model_rest(by_name, "Bip01_L_UpperArm") - _model_rest(by_name, "Bip01_R_UpperArm")
	var turn := _frame(p_left, p_up) * _frame(m_left, m_up).inverse()
	global_basis = turn * global_basis
	global_basis = global_basis.scaled(Vector3.ONE * (p_up.length() / maxf(m_up.length(), 0.0001)))
	global_position += p_hips - _model_rest(by_name, "Bip01_Pelvis")


## a body frame from its left and head-ward directions
static func _frame(left: Vector3, up: Vector3) -> Basis:
	var u := up.normalized()
	var l := (left - u * left.dot(u)).normalized()
	return Basis(l, u, l.cross(u))


## the patient's bone playing a part (a BodyRig role), or -1
func _part(role: String) -> int:
	return rig.bone(_patient_skel, role) if rig else _patient_skel.find_bone(role)


func _patient_rest(bone_name: String) -> Vector3:
	return _patient_skel.global_transform * _patient_skel.get_bone_global_rest(_part(bone_name)).origin


func _model_rest(by_name: Dictionary, bone_name: String) -> Vector3:
	return _skel.global_transform * _skel.get_bone_global_rest(by_name.get(bone_name, 0)).origin


## pair the mapped bones (parents first), each with the turn that makes it point, at rest, the way
## its patient bone points at rest
func _pair_bones(by_name: Dictionary) -> void:
	var entries: Array = []
	for model_name in MAP:
		var m: Array = MAP[model_name]
		var mb: int = by_name.get(model_name, -1)
		var pb := _part(m[0])
		if mb < 0 or pb < 0:
			continue
		var m_child: int = by_name.get(m[1], -1)
		var p_child := _part(m[2])
		var size := 1.0
		if PARTS.has(model_name):
			size = _part_size(model_name, mb, pb, by_name)
		elif model_name in SIZED:
			size = _size(mb, m_child, pb, p_child)
		entries.append([mb, pb, _rest_correction(mb, m_child, pb, p_child), size])
	var names := {}
	for model_name in MAP:
		if by_name.has(model_name):
			names[by_name[model_name]] = model_name
	_symmetrize(entries, names)
	entries.sort_custom(func(x, y): return _depth(x[0]) < _depth(y[0]))
	_pairs = entries


## in patient skeleton space: the turn from the model bone's rest direction to the patient bone's
func _rest_correction(mb: int, m_child: int, pb: int, p_child: int) -> Basis:
	if m_child < 0 or p_child < 0:
		return Basis.IDENTITY
	var md := _to_patient * (_skel.get_bone_global_rest(m_child).origin - _skel.get_bone_global_rest(mb).origin)
	var pd := _patient_skel.get_bone_global_rest(p_child).origin - _patient_skel.get_bone_global_rest(pb).origin
	if md.length() < 0.0001 or pd.length() < 0.0001:
		return Basis.IDENTITY
	return Basis(Quaternion(md.normalized(), pd.normalized()))


## how much bigger the patient's part is than the model's (both measured in the world, at rest)
func _size(mb: int, m_child: int, pb: int, p_child: int) -> float:
	if m_child < 0 or p_child < 0:
		return 1.0
	var m_len := (_skel.global_transform * _skel.get_bone_global_rest(m_child).origin).distance_to(_skel.global_transform * _skel.get_bone_global_rest(mb).origin)
	var p_len := (_patient_skel.global_transform * _patient_skel.get_bone_global_rest(p_child).origin).distance_to(_patient_skel.global_transform * _patient_skel.get_bone_global_rest(pb).origin)
	return clampf(p_len / maxf(m_len, 0.0001), SIZE_RANGE.x, SIZE_RANGE.y)


## the head, hands and feet: how far the patient's skin reaches (head top, fingertips, toes) against
## how far the model's bone mesh reaches, from the part's base along the way it points, so the bones
## end up inside the skin. Left and right are then given the same size (bodies are symmetric).
## [model bones, model direction (from, to), patient bones, patient direction (from, to)]
const PARTS := {
	"Bip01_Head1": [["Head"], ["Bip01_Head1", "Bip01_Head2"], ["Head"], ["Head", "HeadTop"]],
	"Bip01_L_Hand": [["Bip01_L_Hand", "Bip01_L_Finger"], ["Bip01_L_Forearm", "Bip01_L_Hand"], ["LeftHand"], ["LeftLowerArm", "LeftHand"]],
	"Bip01_R_Hand": [["Bip01_R_Hand", "Bip01_R_Finger"], ["Bip01_R_Forearm", "Bip01_R_Hand"], ["RightHand"], ["RightLowerArm", "RightHand"]],
	"Bip01_L_Foot": [["Bip01_L_Foot", "Bip01_L_Toe"], ["Bip01_L_Foot", "Bip01_L_Toe0"], ["LeftFoot", "LeftToes"], ["LeftFoot", "LeftToes"]],
	"Bip01_R_Foot": [["Bip01_R_Foot", "Bip01_R_Toe"], ["Bip01_R_Foot", "Bip01_R_Toe0"], ["RightFoot", "RightToes"], ["RightFoot", "RightToes"]],
}


func _part_size(model_name: String, mb: int, pb: int, by_name: Dictionary) -> float:
	var spec: Array = PARTS[model_name]
	var m_dir := _direction(_skel, by_name.get(spec[1][0], -1), by_name.get(spec[1][1], -1))
	var p_dir := _direction(_patient_skel, _part(spec[3][0]), _part(spec[3][1]))
	if m_dir == Vector3.ZERO or p_dir == Vector3.ZERO:
		return 1.0
	var m_reach := _reach(_skel, _skel.get_parent().find_children("*", "MeshInstance3D", true, false), spec[0], _rest_world(_skel, mb), m_dir)
	var p_reach := _reach(_patient_skel, _patient_meshes(), spec[2], _rest_world(_patient_skel, pb), p_dir)
	if m_reach <= 0.001 or p_reach <= 0.001:
		return 1.0
	return clampf(p_reach / m_reach, SIZE_RANGE.x, SIZE_RANGE.y)


## the way from one bone to another at rest, in the world (ZERO if either is missing)
static func _direction(skel: Skeleton3D, from: int, to: int) -> Vector3:
	if from < 0 or to < 0:
		return Vector3.ZERO
	return (_rest_world(skel, to) - _rest_world(skel, from)).normalized()


## left and right parts get the same size: the average of the two
static func _symmetrize(entries: Array, names: Dictionary) -> void:
	for e in entries:
		var n: String = names[e[0]]
		if not "_L_" in n:
			continue
		for other in entries:
			if names[other[0]] == n.replace("_L_", "_R_"):
				var avg: float = (e[3] + other[3]) * 0.5
				e[3] = avg
				other[3] = avg


static func _rest_world(skel: Skeleton3D, bone: int) -> Vector3:
	return skel.global_transform * skel.get_bone_global_rest(bone).origin


## the patient's skinned meshes (not this x-ray model's, which hangs under the patient's skeleton)
func _patient_meshes() -> Array:
	return _patient_skel.get_parent().find_children("*", "MeshInstance3D", true, false).filter(func(m): return not is_ancestor_of(m))


## the furthest any vertex of the named bones (name contains one of `names`) lies from `base` along
## `dir`, in the rest pose, in the world
static func _reach(skel: Skeleton3D, meshes: Array, names: Array, base: Vector3, dir: Vector3) -> float:
	var key := hash([names, snappedf(skel.global_basis.get_scale().x, 0.0001), meshes.map(func(m: MeshInstance3D) -> int: return m.mesh.get_instance_id() if m.mesh else 0)])
	if not _reached.has(key):                      # (it goes through every vertex: the same body again is looked up)
		_reached[key] = _find_reach(skel, meshes, names, base, dir)
	return _reached[key]


static func _find_reach(skel: Skeleton3D, meshes: Array, names: Array, base: Vector3, dir: Vector3) -> float:
	var best := 0.0
	for mi in meshes:
		var m3 := mi as MeshInstance3D
		if m3.mesh == null or m3.skin == null:
			continue
		var slots := {}                                # bind slot -> [bone, bind pose] for the part's bones
		for i in m3.skin.get_bind_count():
			var bone := m3.skin.get_bind_bone(i)
			if bone < 0:
				bone = skel.find_bone(m3.skin.get_bind_name(i))
			if bone >= 0 and names.any(func(n): return skel.get_bone_name(bone).contains(n)):
				slots[i] = [bone, m3.skin.get_bind_pose(i)]
		if slots.is_empty():
			continue
		for si in m3.mesh.get_surface_count():
			var arrays := m3.mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones = arrays[Mesh.ARRAY_BONES]
			var wts = arrays[Mesh.ARRAY_WEIGHTS]
			if bones == null or verts.is_empty():
				continue
			var per: int = int(bones.size() / float(verts.size()))
			for v in verts.size():
				var slot: int = bones[v * per]
				if wts[v * per] < 0.5 or not slots.has(slot):
					continue
				var bone: int = slots[slot][0]
				var at: Vector3 = skel.global_transform * (skel.get_bone_global_rest(bone) * (slots[slot][1] as Transform3D) * verts[v])
				best = maxf(best, (at - base).dot(dir))
	return best


func _depth(bone: int) -> int:
	var d := 0
	while _skel.get_bone_parent(bone) >= 0:
		bone = _skel.get_bone_parent(bone)
		d += 1
	return d


static func _rotation(n: Node3D) -> Basis:
	return n.global_basis.orthonormalized()


static func _mask_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://patient/xray_mask.gdshader")
	return m
