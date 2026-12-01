class_name Effects
## One-shot visual effects.


## a burst of glowing sparks at a point: they fly out, slow, fall a little, shrink and fade
## (and clean themselves up)
static func burst(parent: Node, at: Vector3, count: int, color: Color, speed: float) -> void:
	var ps := CPUParticles3D.new()
	ps.one_shot = true
	ps.emitting = false
	ps.amount = count
	ps.lifetime = 0.9
	ps.explosiveness = 1.0
	ps.randomness = 0.5
	ps.direction = Vector3.UP
	ps.spread = 80.0
	ps.initial_velocity_min = speed * 0.4
	ps.initial_velocity_max = speed
	ps.gravity = Vector3(0, -1.2, 0)
	ps.damping_min = 0.5
	ps.damping_max = 1.0
	ps.scale_amount_min = 0.6
	ps.scale_amount_max = 1.4
	ps.scale_amount_curve = _shrink()
	ps.color_ramp = _fade(color)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.035, 0.035)
	var mat := Glow.material(Glow.dot_texture(), Color.WHITE, true)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	quad.material = mat
	ps.mesh = quad
	parent.add_child(ps)
	ps.global_position = at
	ps.emitting = true
	ps.finished.connect(ps.queue_free)


## white-hot at birth, then the colour, then gone
static func _fade(color: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 0.9, 1))
	g.set_color(1, Color(color.r, color.g, color.b, 0))
	g.add_point(0.2, color)
	return g


static func _shrink() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(1, 0.2))
	return c

