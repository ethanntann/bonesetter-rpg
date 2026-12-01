class_name Effects
## One-shot visual effects.


## a burst of glowing sparks at a point: they fly out, slow, fall a little, shrink and fade. Small and
## not too bright: they add up, and many at one spot would white it out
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
	ps.mesh = _spark_mesh()
	parent.add_child(ps)
	ps.global_position = at
	ps.emitting = true
	ps.finished.connect(ps.queue_free)


static var _spark: QuadMesh              # every spark's (kept: a material made again is a shader made again, and in a browser that stops the game)


static func _spark_mesh() -> QuadMesh:
	if _spark != null:
		return _spark
	var quad := QuadMesh.new()
	quad.size = Vector2(0.02, 0.02)
	var mat := Glow.material(Glow.dot_texture(), Color.WHITE, true)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	quad.material = mat
	_spark = quad
	return quad


## pale at birth, then the colour, then gone
static func _fade(color: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(color.lightened(0.35), 0.5))
	g.set_color(1, Color(color.r, color.g, color.b, 0))
	g.add_point(0.2, Color(color, 0.6))
	return g


static func _shrink() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(1, 0.2))
	return c

