extends Node
## Makes the title art: the game's own patient on the game's own table, in a lamplit treatment room with a
## round moon window, and the game's name glowing in the middle. Everything else in the room is modelled here.
## Run this scene; it renders at twice the size, saves the picture (OUT), and quits.

const OUT := "res://assets/title/title_art.png"
const SIZE := Vector2i(1920, 1080)
const SHARPER := 2                       # rendered this many times bigger, then brought down
const EYE := Vector3(0.0, 1.46, 3.75)
const LOOK := Vector3(0.0, 1.46, 0.0)
const FOV := 36.0
const TITLE := "Bonesetter RPG"
const TITLE_AT := Vector3(0.0, 1.46, 0.42)   # (in front of everything, dead centre)
const WALL_Z := -2.3
const WINDOW := Vector3(0.0, 1.72, WALL_Z)
const WINDOW_R := 1.36

const LACQUER := Color("#4a0d0b")
const WOOD := Color("#2a130b")
const GOLD := Color("#e8b04a")
const LAMP := Color("#ff8a3c")
const MOON := Color("#a9c8ff")

var _room := Node3D.new()


func _ready() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	Sfx.set_muted(true)
	seed(4)
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var g: Treatment = main.get_node("Game")
	for path: String in ["KeyLight", "LampL", "LampR", "Floor/MeshInstance3D", "Player", "MoonWindow", "Table/Pillow"]:
		(main.get_node(path) as Node3D).visible = false
	(main.get_node("Env") as Node).queue_free()
	for l in main.get_node("MoonWindow").find_children("*", "Light3D", true, false):
		l.visible = false
	add_child(_room)
	var p := PatientGenerator.make(0)
	p.body = "man"
	p.look = {"skin": Color("#d9a97c"), "top": Color("#d8cdb4"), "bottom": Color("#5a2a22")}
	p.dislocation_chance = 0.0
	p.size = 1.0
	g.begin_visit(p)
	_floor()
	_wall()
	_beyond()
	_posts()
	for x: float in [-1.72, 1.72]:
		_lantern(Vector3(x, 2.28, -0.75), 0.2)
	for x: float in [-2.55, 2.55]:
		_lantern(Vector3(x, 2.05, -1.9), 0.15)
	_table_dressing()
	_stand(Vector3(-1.75, 0.0, -0.25))
	_candles()
	_lights()
	_title()
	_dust()
	var waited := 0
	while waited < 900 and (waited < 420 or not g.patient.is_settled()):   # (he lies down and comes to rest)
		await get_tree().physics_frame
		waited += 1
	g.patient.looks.clear()
	main.process_mode = Node.PROCESS_MODE_DISABLED   # (held still from here)
	await _lay_flat(g.patient)
	var view := _camera()
	for i in 60:                                     # (the fog and the soft light settle)
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := view.get_texture().get_image()
	img.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute(OUT.get_base_dir())
	img.save_png(OUT)
	print("TITLE ART saved ", OUT, " ", img.get_size())
	get_tree().quit()


# ---------------- the patient ----------------

const PAD_TOP := 0.8325


## the lowest point (world) of the parts whose names hold one of `names`, as they're posed now
func _lowest(model: CharacterModel, names: Array) -> float:
	var low := INF
	for part: String in model.parts():
		if not names.any(func(n: String) -> bool: return part.contains(n)):
			continue
		var mi: MeshInstance3D = model.parts()[part]
		var mesh := mi.bake_mesh_from_current_skeleton_pose()
		for i in mesh.get_surface_count():
			for v: Vector3 in mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				low = minf(low, (mi.global_transform * v).y)
	return low


## lay him on the pad by his skin: down till his hips are on it, the legs eased up to lie along it, the
## arms lifted till the hands rest on it, and a pillow under his head
func _lay_flat(patient: Patient) -> void:
	var model := patient.character()
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	for side: String in ["Left", "Right"]:
		var b := skel.find_bone(side + "UpperLeg")
		skel.set_bone_pose_rotation(b, skel.get_bone_pose_rotation(b).slerp(skel.get_bone_rest(b).basis.get_rotation_quaternion(), 0.25))
	await _posed()
	model.global_position.y -= _lowest(model, ["trunk"]) - PAD_TOP - 0.026                 # (a little above: his back and head are lower than his hips)
	await _posed()
	for side: String in ["Left", "Right"]:           # (each arm straight, and up or down till the hand lies on the pad)
		for b: String in ["LowerArm", "Hand"]:
			skel.reset_bone_pose(skel.find_bone(side + b))
		for i in 60:
			var off := (skel.global_transform * skel.get_bone_global_pose(skel.find_bone(side + "Hand"))).origin.y - (PAD_TOP + 0.03)
			if absf(off) < 0.006:
				break
			_lift_arm(skel, side, deg_to_rad(0.7) * -signf(off))
	var head := patient.bone_world(patient.bone_index("Head"))
	var silk := _mat(Color("#7a1c18"), 0.75)
	_box(Vector3(0.22, 0.036, 0.42), Vector3(head.x - 0.07, PAD_TOP + 0.018, head.z), silk)
	for edge: float in [-1.0, 1.0]:                  # (rounded off along its long edges)
		_tube(0.018, 0.42, Vector3(head.x - 0.07 + edge * 0.11, PAD_TOP + 0.018, head.z), silk, -1.0, Vector3(90, 0, 0))
	_box(Vector3(0.22, 0.004, 0.424), Vector3(head.x - 0.07, PAD_TOP + 0.018, head.z), _mat(GOLD.darkened(0.15), 0.35, 0.9))



func _posed() -> void:
	for i in 2:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw


## swing an arm up off the pad, about the length of the body
func _lift_arm(skel: Skeleton3D, side: String, by: float) -> void:
	var b := skel.find_bone(side + "UpperArm")
	var t := skel.global_transform * skel.get_bone_global_pose(b)
	var hand := skel.global_transform * skel.get_bone_global_pose(skel.find_bone(side + "Hand")).origin
	var axis := (hand - t.origin).cross(Vector3.UP).normalized()
	t.basis = Basis(axis, by) * t.basis
	var pose := skel.get_bone_global_pose(skel.get_bone_parent(b)).affine_inverse() * (skel.global_transform.affine_inverse() * t)
	skel.set_bone_pose_rotation(b, pose.basis.get_rotation_quaternion())


# ---------------- building ----------------

func _mat(color: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


func _glowing(color: Color, energy: float) -> StandardMaterial3D:
	var m := _mat(color)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _put(mesh: Mesh, at: Vector3, mat: Material, turn := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.rotation_degrees = turn
	_room.add_child(mi)
	return mi


func _box(size: Vector3, at: Vector3, mat: Material, turn := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _put(b, at, mat, turn)


func _tube(r: float, h: float, at: Vector3, mat: Material, top := -1.0, turn := Vector3.ZERO) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = r
	c.top_radius = r if top < 0.0 else top
	c.height = h
	return _put(c, at, mat, turn)


func _ball(r: float, h: float, at: Vector3, mat: Material) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	return _put(s, at, mat)


func _torus(inner: float, outer: float, at: Vector3, mat: Material, turn := Vector3.ZERO) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 96
	t.ring_segments = 24
	return _put(t, at, mat, turn)


## planks running toward you, each its own shade
func _floor() -> void:
	var x := -5.0
	while x < 5.0:
		var w := randf_range(0.2, 0.27)
		_box(Vector3(w - 0.008, 0.04, 9.0), Vector3(x + w / 2.0, -0.02, 0.0), _mat(WOOD.lightened(randf_range(0.0, 0.1)), randf_range(0.3, 0.5)))
		x += w


## a lacquered wall with a round window, its frame, and a rail along the bottom
func _wall() -> void:
	var solid := CSGCombiner3D.new()
	_room.add_child(solid)
	var slab := CSGBox3D.new()
	slab.size = Vector3(12.0, 6.0, 0.16)
	slab.position = Vector3(0, 2.6, WALL_Z)
	slab.material = _mat(Color("#2b0a0c"), 0.75)
	solid.add_child(slab)
	var hole := CSGCylinder3D.new()
	hole.operation = CSGShape3D.OPERATION_SUBTRACTION
	hole.radius = WINDOW_R
	hole.height = 1.0
	hole.sides = 128
	hole.rotation_degrees = Vector3(90, 0, 0)
	hole.position = WINDOW
	hole.material = _mat(LACQUER, 0.5)
	solid.add_child(hole)
	_torus(WINDOW_R - 0.03, WINDOW_R + 0.13, WINDOW + Vector3(0, 0, 0.08), _mat(WOOD.lightened(0.04), 0.4), Vector3(90, 0, 0))
	_torus(WINDOW_R + 0.12, WINDOW_R + 0.16, WINDOW + Vector3(0, 0, 0.12), _mat(GOLD.darkened(0.25), 0.35, 0.9), Vector3(90, 0, 0))
	_box(Vector3(12, 0.5, 0.1), Vector3(0, 0.25, WALL_Z + 0.12), _mat(WOOD, 0.5))
	_box(Vector3(12, 0.035, 0.13), Vector3(0, 0.51, WALL_Z + 0.12), _mat(GOLD.darkened(0.35), 0.4, 0.8))

## what is outside the window: the game's own night (MoonWindow)
func _beyond() -> void:
	var window := MoonWindow.new()                   # (never put in the room itself: only its night is wanted)
	window._night()
	for part in window.get_children():
		window.remove_child(part)
		_room.add_child(part)
		(part as Node3D).position.z += WALL_Z
		var sky := (part as MeshInstance3D).material_override as ShaderMaterial
		sky.set_shader_parameter("bright", 0.62)     # (this picture is developed brighter than the game, and the name has to stand out)
		sky.set_shader_parameter("moon_way", Vector3(0.07, 0.148, -1.0))   # (well inside the window, from this camera)
		sky.set_shader_parameter("moon_size", 0.05)
	window.free()


## pillars and a beam framing the picture
func _posts() -> void:
	for x: float in [-3.05, 3.05]:
		_tube(0.17, 5.0, Vector3(x, 2.5, -1.35), _mat(LACQUER.lightened(0.05), 0.28))
		_torus(0.15, 0.2, Vector3(x, 0.32, -1.35), _mat(GOLD.darkened(0.3), 0.35, 0.9))
		_tube(0.25, 0.24, Vector3(x, 0.12, -1.35), _mat(Color("#3a3330"), 0.8), 0.21)
	_box(Vector3(9, 0.26, 0.26), Vector3(0, 3.17, -1.35), _mat(LACQUER, 0.3))
	_box(Vector3(9, 0.03, 0.28), Vector3(0, 3.03, -1.35), _mat(GOLD.darkened(0.3), 0.4, 0.8))


## a paper lantern: a lit, ribbed body, caps, a cord and a tassel, and its light
func _lantern(at: Vector3, r: float) -> void:
	_ball(r, r * 1.7, at, _glowing(Color("#d8381a"), 0.75))
	for k in 9:
		var y := lerpf(-0.72, 0.72, k / 8.0) * r * 0.85
		var ring := r * sqrt(maxf(0.0, 1.0 - pow(y / (r * 0.85), 2.0)))
		_torus(ring - 0.002, ring + 0.005, at + Vector3(0, y, 0), _glowing(Color("#7a1608"), 0.5))
	for s: float in [1.0, -1.0]:
		_tube(r * 0.42, r * 0.2, at + Vector3(0, s * r * 0.86, 0), _mat(GOLD.darkened(0.2), 0.35, 0.9))
	_tube(0.006, 3.0, at + Vector3(0, r + 1.5, 0), _mat(Color("#1a0a06")))
	_tube(r * 0.05, r * 0.5, at + Vector3(0, -r * 1.15, 0), _mat(GOLD.darkened(0.2), 0.4, 0.8))
	_tube(r * 0.17, r * 0.75, at + Vector3(0, -r * 1.75, 0), _mat(Color("#b02014"), 0.9), r * 0.06)
	_glim(at + Vector3(0, -0.02, 0.3), LAMP, 0.75 * r / 0.2, 3.4)


func _glim(at: Vector3, color: Color, energy: float, reach: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.position = at
	_room.add_child(l)


## a red hanging with gold edges on the table's front
func _table_dressing() -> void:
	for y: float in [0.72, 0.755]:
		_box(Vector3(2.4, 0.012, 0.01), Vector3(0.05, y, 0.428), _mat(GOLD.darkened(0.2), 0.35, 0.9))
	_box(Vector3(0.74, 0.46, 0.012), Vector3(0.05, 0.575, 0.432), _mat(Color("#6e1512"), 0.9))
	_box(Vector3(0.74, 0.03, 0.014), Vector3(0.05, 0.36, 0.433), _mat(GOLD.darkened(0.15), 0.4, 0.8))
	_torus(0.1, 0.115, Vector3(0.05, 0.575, 0.438), _mat(GOLD, 0.35, 0.9), Vector3(90, 0, 0))


## a small stand with a bronze censer, smoke rising
func _stand(at: Vector3) -> void:
	_tube(0.2, 0.03, at + Vector3(0, 0.62, 0), _mat(WOOD.lightened(0.04), 0.4))
	_tube(0.035, 0.6, at + Vector3(0, 0.3, 0), _mat(WOOD, 0.5))
	_tube(0.14, 0.04, at + Vector3(0, 0.02, 0), _mat(WOOD, 0.5))
	var bronze := _mat(Color("#8a6a35"), 0.35, 0.95)
	_ball(0.1, 0.15, at + Vector3(0, 0.71, 0), bronze)
	_torus(0.075, 0.1, at + Vector3(0, 0.755, 0), bronze)
	for i in 3:
		var tip := at + Vector3(-0.03 + i * 0.03, 0.9, 0)
		_tube(0.004, 0.26, tip - Vector3(0, 0.06, 0), _mat(Color("#5a3a22")))
		_ball(0.007, 0.014, tip + Vector3(0, 0.07, 0), _glowing(Color("#ff5a20"), 6.0))
	for i in 46:                                     # a thread of smoke, widening as it climbs
		var u := i / 45.0
		var s := Glow.billboard(Glow.dot_texture(), Color(0.75, 0.7, 0.7, 0.07 * (1.0 - u)), lerpf(0.03, 0.2, u), true, false)
		s.position = at + Vector3(0.05 * sin(u * 9.0) * (0.3 + u), 0.98 + u * 1.1, 0.04 * cos(u * 7.0))
		_room.add_child(s)


## candles on the floor and by the wall, each with its flame
func _candles() -> void:
	seed(9)                                          # (their heights don't depend on what came before)
	for c: Vector3 in [Vector3(1.68, 0, -0.95), Vector3(2.0, 0, -0.85), Vector3(1.86, 0, -1.3), Vector3(2.35, 0, -1.2), Vector3(-2.3, 0, -0.95), Vector3(-1.62, 0, -1.1), Vector3(-2.12, 0, -1.3)]:
		var h := randf_range(0.14, 0.34)
		_tube(0.04, h, c + Vector3(0, h / 2.0, 0), _glowing(Color("#d8b98a"), 0.12))
		_tube(0.075, 0.015, c + Vector3(0, 0.008, 0), _mat(Color("#6a4a22"), 0.4, 0.9))
		_ball(0.014, 0.07, c + Vector3(0, h + 0.035, 0), _glowing(Color("#ffc060"), 2.5))
		var halo := Glow.billboard(Glow.dot_texture(), Color(1.0, 0.55, 0.2, 0.16), 0.4, true, false)
		halo.position = c + Vector3(0, h + 0.04, 0)
		_room.add_child(halo)
		_glim(c + Vector3(0, h + 0.08, 0), Color("#ffa050"), 0.3, 1.5)


func _spot(at: Vector3, toward: Vector3, color: Color, energy: float, angle: float, reach: float, fog: float) -> void:
	var s := SpotLight3D.new()
	s.position = at
	s.light_color = color
	s.light_energy = energy
	s.spot_range = reach
	s.spot_angle = angle
	s.shadow_enabled = true
	s.light_volumetric_fog_energy = fog
	_room.add_child(s)
	s.look_at(toward)


func _lights() -> void:
	_spot(Vector3(-0.2, 3.2, 1.1), Vector3(-0.1, 0.9, 0.0), Color("#ffd2a0"), 2.0, 30.0, 6.0, 0.9)    # a pool of warm light on the patient
	_spot(Vector3(1.6, 3.6, -5.2), Vector3(-0.2, 0.9, 0.0), MOON, 6.0, 26.0, 11.0, 1.4)              # the moon through the window: a cool edge from behind
	_glim(Vector3(0.0, 1.3, 2.4), Color("#ff9a60"), 0.4, 3.6)                                         # a little on the table's front
	_glim(TITLE_AT + Vector3(0, -0.12, 0.05), Color("#ffb648"), 0.3, 1.8)                             # the letters' own light, falling on him


## the name, in letters that glow
func _title() -> void:
	var font := FontVariation.new()
	font.base_font = UiKit.DISPLAY
	font.variation_opentype = {"wght": 800}
	font.spacing_glyph = 2
	var words := TextMesh.new()
	words.text = TITLE
	words.font = font
	words.font_size = 64
	words.pixel_size = 0.0049
	words.depth = 0.03
	words.curve_step = 0.3
	var m := _mat(Color(1.7, 1.28, 0.62))
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	_put(words, TITLE_AT, m).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## motes drifting in the light
func _dust() -> void:
	for i in 130:
		var mote := Glow.billboard(Glow.dot_texture(), Color(1.0, 0.75, 0.4, randf_range(0.1, 0.5)), randf_range(0.008, 0.026), true, false)
		mote.position = Vector3(randf_range(-2.6, 2.6), randf_range(0.3, 2.8), randf_range(-1.8, 1.4))
		_room.add_child(mote)


func _camera() -> SubViewport:
	var view := SubViewport.new()
	view.size = SIZE * SHARPER
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.positional_shadow_atlas_size = 4096
	add_child(view)
	var cam := Camera3D.new()
	cam.fov = FOV
	view.add_child(cam)
	cam.look_at_from_position(EYE, LOOK)
	cam.current = true
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#07030a")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#7a5a6a")
	e.ambient_light_energy = 0.42
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.05
	e.glow_enabled = true
	e.glow_intensity = 0.32
	e.glow_strength = 0.95
	e.glow_bloom = 0.0
	e.glow_hdr_threshold = 1.0
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	var levels := [0.0, 0.3, 0.7, 1.0, 1.0, 0.8, 0.5]
	for i in 7:
		e.set_glow_level(i, levels[i])
	e.ssao_enabled = true
	e.ssao_intensity = 2.5
	e.ssil_enabled = true
	e.volumetric_fog_enabled = true
	e.volumetric_fog_density = 0.016
	e.volumetric_fog_albedo = Color("#c8a0a0")
	e.volumetric_fog_ambient_inject = 0.1
	e.volumetric_fog_length = 14.0
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.06
	e.adjustment_saturation = 1.08
	cam.environment = e
	return view
