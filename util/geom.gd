class_name Geom
## Small geometry helpers shared by the patient, the hands and the first-person body.


## distance from point p to the segment a-b
static func seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## closest approach between a ray (origin o, unit direction d) and the segment a-b:
## [distance between them, how far along the ray, how far along the segment 0..1]
static func ray_vs_segment(o: Vector3, d: Vector3, a: Vector3, b: Vector3) -> Array:
	var u := b - a
	var w := o - a
	var uu := u.dot(u)
	var ud := u.dot(d)
	var uw := u.dot(w)
	var dw := d.dot(w)
	var den := uu - ud * ud
	var t := 0.0 if den < 0.000001 else clampf((uw - ud * dw) / den, 0.0, 1.0)
	var s := maxf(0.0, (a + u * t - o).dot(d))
	t = clampf((o + d * s - a).dot(u) / maxf(uu, 0.000001), 0.0, 1.0)
	return [(o + d * s).distance_to(a + u * t), s, t]


## where a bone currently is, in the world
static func bone_world(skel: Skeleton3D, bone: int) -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(bone).origin


## a random unit-ish jitter vector, for shakes
static func jitter(amount: float) -> Vector3:
	return Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * amount


## the height of the ground under a point (NAN if there's none)
static func floor_below(world: World3D, p: Vector3, exclude: Array[RID] = [], depth := 3.0) -> float:
	var q := PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * depth)
	q.exclude = exclude
	var hit := world.direct_space_state.intersect_ray(q)
	return (hit.position as Vector3).y if hit else NAN
