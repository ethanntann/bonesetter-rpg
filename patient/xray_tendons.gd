class_name XrayTendons
extends Node3D
## In x-ray, a stuck joint's tight muscle: a fusiform muscle belly on the body side tapering into a
## tendon that crosses the joint and inserts past it (xray_tendon.gdshader draws its fibres and
## heat). PatientLooks owns it; the treatment says where each one runs and how strained it is.

const AROUND := 14                       # mesh segments around
const ALONG := 28                        # and along
const TENDON_WIDTH := 0.16               # tendon thickness, against the belly's widest

var strength := 0.0                      # how far into x-ray (0 hidden .. 1)

var _mesh: ArrayMesh
var _tendons := {}                       # joint key -> [mesh instance, material, alpha]


func _ready() -> void:
	top_level = true
	_mesh = _build_mesh()


## the muscle for joint `key` runs from `a` (body side) to `b` (where its tendon inserts), its belly
## `width` thick at most. heat and rough 0..1.
func set_tendon(key: String, a: Vector3, b: Vector3, width: float, heat: float, rough: float, alpha: float) -> void:
	var along := b - a
	if along.length() < 0.001:
		hide_tendon(key)
		return
	var t: Array = _tendons[key] if _tendons.has(key) else _make(key)
	var y := along.normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	(t[0] as MeshInstance3D).global_transform = Transform3D(Basis(x * width, along, z * width), a)
	var mat: ShaderMaterial = t[1]
	mat.set_shader_parameter("heat", heat)
	mat.set_shader_parameter("rough", rough)
	t[2] = alpha
	_show(t)


func hide_tendon(key: String) -> void:
	if _tendons.has(key):
		_tendons[key][2] = 0.0
		_show(_tendons[key])


func clear() -> void:
	for key in _tendons:
		hide_tendon(key)


func _process(_dt: float) -> void:
	for t in _tendons.values():
		_show(t)


func _show(t: Array) -> void:
	var a: float = t[2] * strength
	(t[1] as ShaderMaterial).set_shader_parameter("alpha", a)
	(t[0] as MeshInstance3D).visible = a > 0.01


func _make(key: String) -> Array:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://patient/xray_tendon.gdshader")
	mat.render_priority = 5
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	_tendons[key] = [mi, mat, 0.0]
	return _tendons[key]


## how much of the muscle is belly (1) rather than tendon (0) at v (0 body end .. 1 insertion):
## a short tendon at the body end, the belly, then a long tendon to the insertion
static func belly_at(v: float) -> float:
	return smoothstep(0.02, 0.22, v) * (1.0 - smoothstep(0.42, 0.68, v))


## a unit lathe along +y (0..1), radius up to 0.5 at the belly, shaped by belly_at
func _build_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in ALONG + 1:
		var v := float(i) / ALONG
		var b := belly_at(v)
		var shape := sin(PI * clampf((v - 0.02) / 0.66, 0.0, 1.0))      # rounder belly
		var r := 0.5 * lerpf(TENDON_WIDTH, 1.0, b * shape)
		if i == 0 or i == ALONG:
			r *= 0.6                                                     # taper to the attachment
		for k in AROUND + 1:
			var ang := TAU * k / AROUND
			var radial := Vector3(cos(ang), 0.0, sin(ang))
			verts.append(radial * r + Vector3.UP * v)
			normals.append(radial)
			uvs.append(Vector2(float(k) / AROUND, v))
			uv2s.append(Vector2(b, 0.0))
	for i in ALONG:
		for k in AROUND:
			var p := i * (AROUND + 1) + k
			var q := p + AROUND + 1
			idx.append_array([p, p + 1, q, q, p + 1, q + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m
