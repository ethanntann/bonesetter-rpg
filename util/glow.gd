class_name Glow
## Soft glowing billboards for in-world feedback: a glowing dot (force dot, sparks, inflammation)
## and a ring (pin marker, pin hints). Textures are drawn once in code and shared.

static var _dot: Texture2D
static var _ring: Texture2D


## a soft round glow, bright in the middle and fading to nothing at the edge
static func dot_texture() -> Texture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.25, Color(1, 1, 1, 0.75))
		g.add_point(0.6, Color(1, 1, 1, 0.18))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 128
		t.height = 128
		_dot = t
	return _dot


## a thin glowing ring with a fainter inner ring
static func ring_texture() -> Texture2D:
	if _ring == null:
		var n := 128
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var r := Vector2(x + 0.5 - n / 2.0, y + 0.5 - n / 2.0).length() / (n / 2.0)
				var a := maxf(_band(r, 0.78, 0.07), 0.55 * _band(r, 0.45, 0.04))
				a = maxf(a, 0.35 * _band(r, 0.78, 0.2))           # soft halo around the outer ring
				img.set_pixel(x, y, Color(1, 1, 1, a))
		_ring = ImageTexture.create_from_image(img)
	return _ring


static func _band(r: float, center: float, half_width: float) -> float:
	return clampf(1.0 - absf(r - center) / half_width, 0.0, 1.0)


## a camera-facing glowing quad. additive: glows like light (sparks, force dot); otherwise it
## tints what's behind it. on_top: drawn over everything; otherwise hidden behind closer things.
static func billboard(tex: Texture2D, color: Color, size: float, additive := true, on_top := true) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = material(tex, color, additive, on_top)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func material(tex: Texture2D, color: Color, additive := true, on_top := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.no_depth_test = on_top
	m.albedo_texture = tex
	m.albedo_color = color
	m.render_priority = 10
	return m


## set a billboard's colour (alpha = strength)
static func tint(mi: MeshInstance3D, color: Color) -> void:
	(mi.material_override as StandardMaterial3D).albedo_color = color
