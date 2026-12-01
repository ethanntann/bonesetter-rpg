class_name MoonWindow
extends Node3D
## The treatment room's walls: dark lacquer, the far one with a round window in it, and outside it the night:
## a gradient of sky, a moon and stars. The moonlight is a real light out there, so it falls through the
## window onto the table. (The same window as in the title art, tools/title_art.)
## The node stands at the middle of the wall's foot, facing +z, into the room.

const WALL := Vector2(14.0, 7.0)         # the wall's size (the floor's width)
const ROOM_DEEP := 9.8                   # from it to the wall opposite
const THICK := 0.16
const SKY := preload("res://game/night_sky.gdshader")
const MIDDLE := 1.72                     # how high the window's middle is
const RADIUS := 1.36
const MOON_WAY := Vector3(0.1, 0.17, -1.0)   # which way the moon is
const LIGHT_FROM := Vector3(1.7, 3.9, -3.7)
const LIGHT_TO := Vector3(-0.1, 0.85, 2.8)   # the table's middle, from here
const LIGHT := Color("#a9c8ff")
const LIGHT_ENERGY := 2.2
const GOLD := Color("#e8b04a")
const WOOD := Color("#2a130b")
const WALL_COLOR := Color("#2b0a0c")


func _ready() -> void:
	_wall()
	_frame()
	_other_walls()
	_ceiling()
	_night()
	_moonlight()


func _mat(color: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


func _put(mesh: Mesh, at: Vector3, mat: Material, turn := Vector3.ZERO, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.rotation_degrees = turn
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## the wall, with the round hole through it, and a solid body so you can't walk through
func _wall() -> void:
	var mid := Vector2(0, MIDDLE)
	var corner := Vector2(WALL.x / 2.0, WALL.y)
	var angles: Array[float] = []
	for i in 128:
		angles.append(TAU * i / 128.0)
	for c: Vector2 in [Vector2(corner.x, corner.y), Vector2(-corner.x, corner.y), Vector2(-corner.x, 0), Vector2(corner.x, 0)]:
		angles.append(fposmod((c - mid).angle(), TAU))            # (so the wall's corners are square)
	angles.sort()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in angles.size():
		var a := Vector2.from_angle(angles[i])
		var b := Vector2.from_angle(angles[(i + 1) % angles.size()])
		var ia := mid + a * RADIUS
		var ib := mid + b * RADIUS
		var oa := mid + a * _to_edge(a)
		var ob := mid + b * _to_edge(b)
		for v: Vector2 in [ia, ob, oa, ia, ib, ob]:               # the face, into the room
			st.set_normal(Vector3.BACK)
			st.add_vertex(Vector3(v.x, v.y, 0))
		for e: Array in [[ia, 0.0, a], [ia, -THICK, a], [ib, -THICK, b], [ia, 0.0, a], [ib, -THICK, b], [ib, 0.0, b]]:   # the hole's inside
			st.set_normal(Vector3(-e[2].x, -e[2].y, 0))
			st.add_vertex(Vector3(e[0].x, e[0].y, e[1]))
	var m := _mat(WALL_COLOR, 0.75)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_put(st.commit(), Vector3.ZERO, m).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	_solid(Vector3(0, 0, -0.2), WALL.x, 0.0)


## how far from the window's middle the wall's edge is, that way
func _to_edge(way: Vector2) -> float:
	var out := INF
	if absf(way.x) > 0.0001:
		out = minf(out, WALL.x / 2.0 / absf(way.x))
	if way.y > 0.0001:
		out = minf(out, (WALL.y - MIDDLE) / way.y)
	elif way.y < -0.0001:
		out = minf(out, MIDDLE / -way.y)
	return out


## the window's wooden frame with a thin gold ring, and a panel with a gold rail along the wall's foot
func _frame() -> void:
	var wood := _mat(WOOD.lightened(0.04), 0.6)
	wood.metallic_specular = 0.15                    # (or the moon behind it glints along its rim)
	for ring: Array in [[RADIUS - 0.05, RADIUS + 0.13, 0.0, wood], [RADIUS + 0.12, RADIUS + 0.16, 0.04, _mat(GOLD.darkened(0.25), 0.35, 0.9)]]:
		var t := TorusMesh.new()
		t.inner_radius = ring[0]
		t.outer_radius = ring[1]
		t.rings = 128
		t.ring_segments = 20
		_put(t, Vector3(0, MIDDLE, ring[2]), ring[3], Vector3(90, 0, 0))
	_foot(Vector3.ZERO, WALL.x, 0.0)


## a panel along a wall's foot, with a gold rail on it
func _foot(at: Vector3, long: float, turn: float) -> void:
	var out := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(turn)) * 0.05
	for bar: Array in [[Vector3(long, 0.24, 0.1), 0.12, _mat(WOOD, 0.5)], [Vector3(long, 0.03, 0.13), 0.25, _mat(GOLD.darkened(0.35), 0.4, 0.8)]]:
		var b := BoxMesh.new()
		b.size = bar[0]
		_put(b, at + out + Vector3(0, bar[1], 0), bar[2], Vector3(0, turn, 0), false)


## the other three walls, plain and solid, and the ceiling (they throw no shadow: the room's light comes from over them)
func _other_walls() -> void:
	for w: Array in [[Vector3(-WALL.x / 2.0, 0, ROOM_DEEP / 2.0), ROOM_DEEP, 90.0], [Vector3(WALL.x / 2.0, 0, ROOM_DEEP / 2.0), ROOM_DEEP, -90.0], [Vector3(0, 0, ROOM_DEEP), WALL.x, 180.0]]:
		var q := QuadMesh.new()
		q.size = Vector2(w[1], WALL.y)
		_put(q, (w[0] as Vector3) + Vector3(0, WALL.y / 2.0, 0), _mat(WALL_COLOR, 0.75), Vector3(0, w[2], 0), false)
		_foot(w[0], w[1], w[2])
		_solid((w[0] as Vector3) + Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(w[2])) * 0.2, w[1], w[2])


func _ceiling() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(WALL.x, ROOM_DEEP)
	_put(q, Vector3(0, WALL.y, ROOM_DEEP / 2.0), _mat(WALL_COLOR.darkened(0.4), 0.9), Vector3(90, 0, 0), false)


func _solid(at: Vector3, long: float, turn: float) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(long + 0.8, WALL.y, 0.4)
	shape.shape = box
	body.position = at + Vector3(0, WALL.y / 2.0, 0)
	body.rotation_degrees = Vector3(0, turn, 0)
	body.add_child(shape)
	add_child(body)


## the night: one pane filling the window, showing a sky that's endlessly far away (night_sky.gdshader).
## Nothing else is out there, so there's nothing to see round the edges of
func _night() -> void:
	var m := ShaderMaterial.new()
	m.shader = SKY
	m.set_shader_parameter("moon_way", MOON_WAY)
	var pane := CylinderMesh.new()
	pane.top_radius = RADIUS + 0.04
	pane.bottom_radius = RADIUS + 0.04
	pane.height = 0.01
	pane.radial_segments = 96
	_put(pane, Vector3(0, MIDDLE, -THICK + 0.02), m, Vector3(90, 0, 0), false)


## the moon's light, from outside, through the window, onto the table
func _moonlight() -> void:
	var s := SpotLight3D.new()
	s.light_color = LIGHT
	s.light_energy = LIGHT_ENERGY
	s.spot_range = 12.0
	s.spot_angle = 30.0
	s.spot_attenuation = 0.5
	s.shadow_enabled = true
	s.shadow_bias = 0.05
	add_child(s)
	s.look_at_from_position(to_global(LIGHT_FROM), to_global(LIGHT_TO))
