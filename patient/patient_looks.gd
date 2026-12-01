class_name PatientLooks
extends Node3D
## How the patient looks beyond their pose: the chest breathing; an inflamed patch on each found
## stuck joint, flushing red as it's pressed (skin_flush.gdshader); a ripple running out over the
## skin from a point (skin_ripple.gdshader: a thrust's force going through them); the x-ray view (see-through flesh
## and glowing bones, with bones out of place, tight muscles and fractures as BoneAnatomy says)
## during cracks and death; and the colour draining out when they die. Created by the patient.

const DEAD_COLOR := Color(0.42, 0.44, 0.47)
const MAX_FLUSH := 5                 # flush spots the shader takes
const MAX_PARTS := 16                # body capsules the shader takes
const BONE_COLOR := Color(0.95, 0.9, 0.78)
const HOT_COLOR := Color(1.0, 0.8, 0.3)
## small bones left out of the x-ray skeleton
const SKIP_BONES := ["Thumb", "Index", "Middle", "Ring", "Little", "_End", "Toes", "Eye", "Jaw"]

const RIPPLE_REACH := 0.8                # a ripple's crest runs this far out (metres)...
const RIPPLE_HEIGHT := 0.045              # ...standing this proud of the skin at first (metres), sinking as it goes
const WEIGHT_FLATTENS := 0.05            # your full weight on their back presses the chest this much flatter

var breath := 0.0                    # chest rise 0..1
var weight := 0.0                    # your weight on their back, pressing the chest flat (0..1, more in a thrust)
var hot_bone := -1                   # this bone glows in x-ray (the joint being cracked)

var _skel: Skeleton3D
var _chest := -1
var _flesh: Array = []               # [material, its own colour, its own transparency]
var _flush: ShaderMaterial           # drawn over the skin as an extra pass
var _ripples: Array[ShaderMaterial] = []   # the ripple pass, one per skin material (in its colour)
var _ripple := {}                    # the ripple running: {at, start (usec), after, sec}; {} none
var _flush_spots := {}               # joint key -> [origin, from, to, limb radius, spread, strength, swell, swell radius, facing, own parts]
## the body's capsules now: () -> {part name: [end, other end, radius]} (world). Set by the patient: with
## them each patch shows only on its joint's own parts, not on another limb lying across it
var parts_source: Callable
var _blanch := 0.0                   # the pale spot where a limb hit its stop, fading (1 .. 0)
const BLANCH_TIME := 0.6
var _xray_skeleton: XraySkeleton     # the rigged skeleton model shown in x-ray
var _body_meshes: Array = []         # the patient model's meshes
var _tendons: XrayTendons            # tight muscle across stuck joints, in x-ray
var _sticks: Array = []              # fallback x-ray bones when there is no model: [mesh, bone, parent bone]
var _stick_mat: StandardMaterial3D
var _hot_mat: StandardMaterial3D
var _xray := -1.0
var _grey := -1.0


## take over the patient model's materials (so they can fade and grey) and find the chest
## xray_model: a rigged skeleton model to show in x-ray (null: simple sticks instead)
func setup(skel: Skeleton3D, model: Node, xray_model: PackedScene = null) -> void:
	_skel = skel
	var rig: BodyRig = model.get("rig") if model.get("rig") != null else BodyRig.new()
	_chest = rig.bone(skel, "Chest")
	_flush = ShaderMaterial.new()
	_flush.shader = preload("res://patient/skin_flush.gdshader")
	_body_meshes = model.find_children("*", "MeshInstance3D", true, false)
	for mi in _body_meshes:
		_own_materials(mi as MeshInstance3D)
	_tendons = XrayTendons.new()
	add_child(_tendons)
	if xray_model:
		_xray_skeleton = XraySkeleton.new()
		skel.add_child(_xray_skeleton)
		_xray_skeleton.rig = rig
		if not _xray_skeleton.setup(skel, xray_model):
			_xray_skeleton.queue_free()
			_xray_skeleton = null
		else:
			_xray_skeleton.set_look(0.0, Vector3.ZERO, 0.0)
			skel.skeleton_updated.connect(_xray_skeleton.follow)   # (once the pose is final: a physics-driven body's bones
			                                                       # are only posed after the physics has run)


## for the impact frame (ImpactMasks): on, the body is also drawn on render layer body_layer and the
## skeleton on bone_layer alone (plain); off, back as they were. False if there's no skeleton model.
func impact_mask(on: bool, body_layer: int, bone_layer: int) -> bool:
	if _xray_skeleton == null:
		return false
	for mi in _body_meshes:
		(mi as MeshInstance3D).set_layer_mask_value(body_layer, on)
	_xray_skeleton.set_mask(on, bone_layer)
	return true


func _own_materials(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var m := mi.get_active_material(s)
		if m is BaseMaterial3D:
			var copy: BaseMaterial3D = m.duplicate()
			var last: Material = copy                    # the ripple and the flush go after any pass the material already has (an outline, say)
			while last.next_pass != null:
				last.next_pass = last.next_pass.duplicate()
				last = last.next_pass
			var ripple := ShaderMaterial.new()
			ripple.shader = preload("res://patient/skin_ripple.gdshader")
			ripple.set_shader_parameter("albedo", copy.albedo_color)
			if copy.albedo_texture:
				ripple.set_shader_parameter("albedo_tex", copy.albedo_texture)
				ripple.set_shader_parameter("use_tex", 1.0)
			_ripples.append(ripple)
			last.next_pass = ripple
			ripple.next_pass = _flush
			mi.set_surface_override_material(s, copy)
			_flesh.append([copy, copy.albedo_color, copy.transparency])    # (...and how see-through it was made: hair cards, lashes)


## take the model's materials over again (it has been dressed in new ones)
func take_materials() -> void:
	_flesh.clear()
	_ripples.clear()
	for mi in _body_meshes:
		_own_materials(mi as MeshInstance3D)
	_xray = -1.0                                     # (so the next set_look applies to them)
	_grey = -1.0
	set_look(0.0, 0.0)


## xray 0..1: the body turns see-through and its bones show. grey 0..1: the colour drains out
func set_look(xray: float, grey: float) -> void:
	if absf(xray - _xray) < 0.002 and absf(grey - _grey) < 0.002:
		return
	_xray = xray
	_grey = grey
	for f in _flesh:
		var m: BaseMaterial3D = f[0]
		var c: Color = (f[1] as Color).lerp(DEAD_COLOR, grey)
		c.a = (f[1] as Color).a * (1.0 - 0.82 * xray)
		m.albedo_color = c
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if xray > 0.01 else (f[2] as BaseMaterial3D.Transparency)
		var r := _ripple_of(m)
		if r:
			r.set_shader_parameter("albedo", c)
	if _xray_skeleton:
		return
	if xray > 0.01 and _sticks.is_empty():
		_make_sticks()
	for st in _sticks:
		(st[0] as MeshInstance3D).visible = xray > 0.02
	if _stick_mat:
		_stick_mat.albedo_color.a = xray
		_hot_mat.albedo_color.a = xray


## a joint's skin: an inflamed patch of `swell` (0 = none .. 1) and `swell_radius` (metres) on
## `origin` (its pressure point), and a flush of `strength` (0 = none .. 1) growing out of it as it's
## pressed, wrapping the stretch of bone from `from` to `to` on a limb this thick (radius), spreading
## this far over the skin (metres)
## facing: which way the skin at origin faces (only skin facing that way shows the patch, not a limb lying over it)
## parts: the body parts (parts_source names) whose skin it shows on ([] = any skin near it)
func set_skin(key: String, origin: Vector3, facing: Vector3, swell: float, swell_radius: float, from: Vector3, to: Vector3, limb_radius: float, spread: float, strength: float, parts: Array = []) -> void:
	if strength <= 0.01 and swell <= 0.01:
		_flush_spots.erase(key)
	else:
		_flush_spots[key] = [origin, from, to, limb_radius, spread, strength, swell, swell_radius, facing, parts]


## the skin goes pale for a moment around `at` (a limb ran into its stop)
func blanch(at: Vector3, radius: float) -> void:
	_blanch = 1.0
	_flush.set_shader_parameter("blanch_point", at)
	_flush.set_shader_parameter("blanch_radius", radius)


func _push_flush() -> void:
	var origins := PackedVector4Array()
	var seg_a := PackedVector4Array()
	var seg_b := PackedVector4Array()
	var strengths := PackedFloat32Array()
	var swells := PackedFloat32Array()
	var facings := PackedVector3Array()
	var masks := PackedInt32Array()
	var index := _push_parts()
	for f in _flush_spots.values():
		if seg_a.size() >= MAX_FLUSH:
			break
		origins.append(Vector4(f[0].x, f[0].y, f[0].z, f[7]))
		swells.append(f[6])
		facings.append(f[8])
		var mask := 0
		for n in f[9]:
			if index.has(n):
				mask |= 1 << int(index[n])
		masks.append(mask)
		seg_a.append(Vector4(f[1].x, f[1].y, f[1].z, f[3]))
		seg_b.append(Vector4(f[2].x, f[2].y, f[2].z, f[4]))
		strengths.append(f[5])
	while seg_a.size() < MAX_FLUSH:
		origins.append(Vector4.ZERO)
		seg_a.append(Vector4.ZERO)
		seg_b.append(Vector4.ZERO)
		strengths.append(0.0)
		swells.append(0.0)
		facings.append(Vector3.UP)
		masks.append(0)
	_flush.set_shader_parameter("facings", facings)
	_flush.set_shader_parameter("own_mask", masks)
	_flush.set_shader_parameter("origins", origins)
	_flush.set_shader_parameter("swells", swells)
	_flush.set_shader_parameter("seg_a", seg_a)
	_flush.set_shader_parameter("seg_b", seg_b)
	_flush.set_shader_parameter("strengths", strengths)


## the body's capsules to the shader; returns part name -> its index there
func _push_parts() -> Dictionary:
	var index := {}
	if not parts_source.is_valid():
		_flush.set_shader_parameter("part_count", 0)
		return index
	var a := PackedVector4Array()
	var b := PackedVector3Array()
	var parts: Dictionary = parts_source.call()
	for n in parts:
		if a.size() >= MAX_PARTS:
			break
		var c: Array = parts[n]
		index[n] = a.size()
		a.append(Vector4(c[0].x, c[0].y, c[0].z, c[2]))
		b.append(c[1])
	var count := a.size()
	while a.size() < MAX_PARTS:
		a.append(Vector4.ZERO)
		b.append(Vector3.ZERO)
	_flush.set_shader_parameter("part_a", a)
	_flush.set_shader_parameter("part_b", b)
	_flush.set_shader_parameter("part_count", count)
	return index


## x-ray anatomy (see BoneAnatomy): a bone drawn out of place, the tight muscle across a stuck joint, a fracture
func set_bone_shift(bone: int, offset: Vector3, chain: bool) -> void:
	if _xray_skeleton:
		_xray_skeleton.set_shift(bone, offset, chain)


func set_tendon(key: String, a: Vector3, b: Vector3, width: float, heat: float, rough: float, alpha: float) -> void:
	_tendons.set_tendon(key, a, b, width, heat, rough, alpha)


func hide_tendon(key: String) -> void:
	_tendons.hide_tendon(key)


func set_fracture(point: Vector3, radius: float, amount: float) -> void:
	if _xray_skeleton:
		_xray_skeleton.set_fracture(point, radius, amount)


func clear_anatomy() -> void:
	if _xray_skeleton:
		_xray_skeleton.clear_shifts()
		_xray_skeleton.set_fracture(Vector3.ZERO, 0.0, 0.0)
	if _tendons:
		_tendons.clear()


func clear() -> void:
	clear_anatomy()
	_flush_spots.clear()
	hot_bone = -1
	breath = 0.0
	weight = 0.0
	set_look(0.0, 0.0)


## a ripple of flesh running out over the skin from `at` (world): it starts `after` seconds from now
## and runs for `sec` (real time: slow motion doesn't drag it)
func ripple(at: Vector3, after: float, sec: float) -> void:
	_ripple = {"at": at, "start": Clock.usec(), "after": after, "sec": maxf(sec, 0.01)}


func _process(dt: float) -> void:
	if _skel == null:
		return
	_run_ripple()
	if _chest >= 0:
		_skel.set_bone_pose_scale(_chest, Vector3.ONE * (1.0 + 0.04 * breath) * (1.0 - WEIGHT_FLATTENS * weight))
	if _flush:
		_push_flush()
		_blanch = maxf(0.0, _blanch - dt / BLANCH_TIME)
		_flush.set_shader_parameter("blanch_amount", _blanch * _blanch)
	if _tendons:
		_tendons.strength = maxf(_xray, 0.0)
	if _xray_skeleton:
		var hot := Geom.bone_world(_skel, hot_bone) if hot_bone >= 0 else Vector3.ZERO
		_xray_skeleton.set_look(maxf(_xray, 0.0), hot, 0.12 if hot_bone >= 0 else 0.0)
	elif _xray > 0.02:
		_place_sticks()


func _make_sticks() -> void:
	_stick_mat = _unshaded(BONE_COLOR)
	_hot_mat = _unshaded(HOT_COLOR)
	for b in _skel.get_bone_count():
		var p := _skel.get_bone_parent(b)
		var bname := _skel.get_bone_name(b)
		if p < 0 or SKIP_BONES.any(func(x): return bname.contains(x)):
			continue
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.012
		cyl.bottom_radius = 0.012
		cyl.height = 1.0
		cyl.radial_segments = 6
		mi.mesh = cyl
		mi.material_override = _stick_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.top_level = true
		add_child(mi)
		_sticks.append([mi, b, p])


## each x-ray bone runs from its parent bone to itself
func _place_sticks() -> void:
	for st in _sticks:
		var mi: MeshInstance3D = st[0]
		var a := Geom.bone_world(_skel, st[2])
		var b := Geom.bone_world(_skel, st[1])
		var d := b - a
		mi.visible = d.length() >= 0.001
		if not mi.visible:
			continue
		var y := d.normalized()
		var x := y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
		mi.global_transform = Transform3D(Basis(x, y * d.length(), x.cross(y)), (a + b) * 0.5)
		mi.material_override = _hot_mat if (st[2] == hot_bone or st[1] == hot_bone) else _stick_mat


static func _unshaded(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.albedo_color = c
	return m


## a joint's skin spot as set_skin last left it ([] if it shows nothing): [origin, from, to, limb radius,
## spread, strength, swell, swell radius, facing, parts]
func skin_spot(key: String) -> Array:
	return _flush_spots.get(key, [])


## how see-through the body is now (0 flesh .. 1 x-ray)
func xray() -> float:
	return _xray


## the ripple pass in skin material m's chain (null if it has none)
func _ripple_of(m: Material) -> ShaderMaterial:
	var p := m.next_pass
	while p != null:
		if p in _ripples:
			return p
		p = p.next_pass
	return null


## move the ripple's crest on, or end it
func _run_ripple() -> void:
	if _ripple.is_empty():
		return
	var t: float = (Clock.usec() - int(_ripple.start)) / 1000000.0 - float(_ripple.after)
	var life := t / float(_ripple.sec)
	var height := 0.0 if t < 0.0 else RIPPLE_HEIGHT * sqrt(maxf(0.0, 1.0 - life))
	if life >= 1.0:
		_ripple = {}
		height = 0.0
	for r in _ripples:
		r.set_shader_parameter("height", height)
		if height > 0.0:
			r.set_shader_parameter("center", _ripple.at)
			r.set_shader_parameter("radius", RIPPLE_REACH * (1.0 - pow(1.0 - clampf(life, 0.0, 1.0), 1.5)))
