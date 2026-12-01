class_name BoneIK
## Bone posing helpers for the first-person body: two-bone IK (arms, legs) and keeping a bone level.


## bend upper + lower so the end bone reaches `target`, with the middle joint toward `pole`
static func two_bone(skel: Skeleton3D, upper: int, lower: int, end: int, target: Vector3, pole: Vector3) -> void:
	# start from the rest pose each time so nothing drifts
	skel.set_bone_pose_rotation(upper, skel.get_bone_rest(upper).basis.get_rotation_quaternion())
	skel.set_bone_pose_rotation(lower, skel.get_bone_rest(lower).basis.get_rotation_quaternion())
	var s := Geom.bone_world(skel, upper)
	var l1 := s.distance_to(Geom.bone_world(skel, lower))
	var l2 := Geom.bone_world(skel, lower).distance_to(Geom.bone_world(skel, end))
	var to_t := target - s
	var d := clampf(to_t.length(), 0.05, (l1 + l2) * 0.999)
	var dir := to_t.normalized()
	# the middle joint: on the triangle upper-middle-end, swung toward the pole
	var along := (l1 * l1 + d * d - l2 * l2) / (2.0 * d)
	var off := sqrt(maxf(0.0, l1 * l1 - along * along))
	var pole_dir := pole - s
	pole_dir = (pole_dir - dir * pole_dir.dot(dir)).normalized()
	aim(skel, upper, lower, s + dir * along + pole_dir * off)
	aim(skel, lower, end, s + dir * d)


## turn bone b (its parent stays as is) so that its child bone ends up at `want`
static func aim(skel: Skeleton3D, b: int, child: int, want: Vector3) -> void:
	var gb := skel.global_basis.orthonormalized()
	var pose_b := skel.get_bone_global_pose(b)
	var from_dir := (gb * (skel.get_bone_global_pose(child).origin - pose_b.origin)).normalized()
	var to_dir := (want - skel.global_transform * pose_b.origin).normalized()
	if from_dir.is_zero_approx() or to_dir.is_zero_approx():
		return
	var turn_skel := gb.inverse() * Basis(Quaternion(from_dir, to_dir)) * gb
	var p := skel.get_bone_parent(b)
	var parent_basis := skel.get_bone_global_pose(p).basis if p >= 0 else Basis.IDENTITY
	skel.set_bone_pose_rotation(b, (parent_basis.inverse() * turn_skel * pose_b.basis).get_rotation_quaternion())


## turn a hand so its palm faces `palm` and its fingers point along `fingers` (world directions),
## whatever the arm is doing. finger: a bone at the base of a finger (which way the fingers run).
## palm_rest: which way the palm faces in the model's rest pose, in the skeleton's space (a T-pose: down)
static func face_palm(skel: Skeleton3D, hand: int, finger: int, palm: Vector3, fingers: Vector3, palm_rest := Vector3.DOWN) -> void:
	var rest := skel.get_bone_global_rest(hand)
	var f0 := (skel.get_bone_global_rest(finger).origin - rest.origin).normalized()
	var p0 := (palm_rest - f0 * palm_rest.dot(f0)).normalized()
	var to_skel := skel.global_basis.orthonormalized().inverse()
	var f1 := (to_skel * fingers).normalized()
	var p1 := to_skel * palm
	p1 = (p1 - f1 * p1.dot(f1)).normalized()
	if f0.is_zero_approx() or p0.is_zero_approx() or f1.is_zero_approx() or p1.is_zero_approx():
		return
	var turn := Basis(f1, p1, f1.cross(p1)) * Basis(f0, p0, f0.cross(p0)).inverse()
	var parent := skel.get_bone_global_pose(skel.get_bone_parent(hand)).basis.orthonormalized()
	skel.set_bone_pose_rotation(hand, (parent.inverse() * turn * rest.basis.orthonormalized()).get_rotation_quaternion())


## turn a bone back to how it sits in the rest pose (in skeleton space), whatever its parents do
static func keep_rest_orientation(skel: Skeleton3D, bone: int, rest_basis: Basis) -> void:
	var p := skel.get_bone_parent(bone)
	skel.set_bone_pose_rotation(bone, (skel.get_bone_global_pose(p).basis.inverse() * rest_basis).get_rotation_quaternion())
