class_name BodyAim
## Aiming at the patient's body: which part is under the crosshair (and where on its skin), and
## which part a point lies on. The body parts are the patient's capsules.


## the body part under the screen's centre, within `reach` of the camera:
## {part, t (0..1 along it), point (on its skin, where you're looking)}, or {} if none.
## slack: metres of forgiveness around each part
static func pick(cam: Camera3D, patient: Patient, reach: float, slack: float) -> Dictionary:
	var center := cam.get_viewport().get_visible_rect().size / 2.0
	var o := cam.project_ray_origin(center)
	var d := cam.project_ray_normal(center)
	var nearest := reach
	var out := {}
	for part_name in patient.caps:
		var c: Dictionary = patient.caps[part_name]
		var hit := Geom.ray_vs_segment(o, d, c.pa, c.pb)
		if hit[0] <= c.r + slack and hit[1] < nearest:
			nearest = hit[1]
			out = {"part": part_name, "t": hit[2], "point": _skin_point(o, d, c, hit)}
	return out


## the point on a part's skin that a ray (from o along d) lands on: where the line of sight goes
## into the capsule, so looking at the top of the back puts your hand on top of it, not on the side
## nearest you. hit: Geom.ray_vs_segment's answer for this part ([how near the ray passes its axis,
## how far along the ray, how far along the axis])
static func _skin_point(o: Vector3, d: Vector3, c: Dictionary, hit: Array) -> Vector3:
	var r: float = c.r
	var miss: float = hit[0]
	var inside := sqrt(maxf(0.0, r * r - miss * miss))       # how far before its nearest pass the ray goes in (none if it only grazes by)
	var seen: Vector3 = o + d * maxf(0.0, float(hit[1]) - inside)
	var u: Vector3 = c.pb - c.pa
	var along := clampf((seen - c.pa).dot(u) / maxf(u.length_squared(), 0.000001), 0.0, 1.0)
	var axis_pt: Vector3 = (c.pa as Vector3) + u * along
	var out := seen - axis_pt
	if out.length() < 0.0001:
		out = o - axis_pt
	return axis_pt + out.normalized() * r


## which body part a world point lies on (the closest capsule surface)
static func part_near(patient: Patient, p: Vector3) -> String:
	var best := ""
	var bd := INF
	for n in patient.caps:
		var c: Dictionary = patient.caps[n]
		var d: float = Geom.seg_dist(p, c.pa, c.pb) - float(c.r)
		if d < bd:
			bd = d
			best = n
	return best
