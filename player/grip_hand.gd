class_name GripHand
extends RefCounted
## Your gripping hand: takes hold of the joints a body part moves (an upper arm moves the shoulder;
## a forearm the elbow and, less, the shoulder; a hand or foot its wrist or ankle first, then the rest) and moves them so the spot you hold follows the mouse
## the way you see it on screen. The head and back turn steadily along one screen direction instead.

## body part (patient capsule) -> [joints it moves, how much each takes part]
const RESIST := 0.35                   # past a joint's natural end, this much of your hand's movement gets through...
const FIRM_AT := 0.3                    # ...less and less, until this far past it (radians; where it hurts)...
const RESIST_FLOOR := 0.5               # ...where only this share of it does
const GRAB := {
	"uparm1": [["arm1"], [1.0]], "forearm1": [["elbow1", "arm1"], [1.0, 0.5]], "hand1": [["wrist1", "elbow1", "arm1"], [1.0, 0.5, 0.3]],
	"uparm-1": [["arm-1"], [1.0]], "forearm-1": [["elbow-1", "arm-1"], [1.0, 0.5]], "hand-1": [["wrist-1", "elbow-1", "arm-1"], [1.0, 0.5, 0.3]],
	"thigh1": [["leg1"], [1.0]], "shin1": [["knee1", "leg1"], [1.0, 0.5]], "foot1": [["ankle1", "knee1", "leg1"], [1.0, 0.5, 0.25]],
	"thigh-1": [["leg-1"], [1.0]], "shin-1": [["knee-1", "leg-1"], [1.0, 0.5]], "foot-1": [["ankle-1", "knee-1", "leg-1"], [1.0, 0.5, 0.25]],
	"head": [["neck"], [1.0]],
	"torso": [["twist"], [1.0]],                        # on their side; on back or front it bends instead
}
const STEADY := 0.15                     # with the joint you hold up against its stop, the ones above it take only this share of their part: pushing on at it doesn't swing the whole limb off somewhere
const TURN_PER_PX := 0.0045              # head / back: radians per pixel of mouse
const ON_SIDE := 1                       # Patient.pose_index() when they lie on a side
const FACE_DOWN := 0                     # ...and face down
const UPPER_BACK := 0.45                 # face down, the back from this far up it (0 hips .. 1 neck) is the mid-back
const LOW_BACK := 0.2                    # ...and from this far up it, the lower back; below that, the pelvis
const ON_SPOT := 0.15                    # stacked hands this near a joint's sore spot (metres, size 1) are on it
const FLING_PX := 120.0                  # a fling moves the held joints as a mouse move this long would...
const FLING_SPEED := 9.0                 # ...but at once: this much speed per radian of it

var held: Array[String] = []             # the joints you're holding (the first is the main one)
var weights: Array[float] = []           # how much each takes part
var leaning := false                     # your hand rests on a spot to lean on (not holding a limb to lever): the mouse moves nothing
var on_spot := false                     # ...and that spot is a joint's sore spot (the main joint's)
var part := ""                           # the body part your hand is on
var lead_to_stuck := false               # anywhere on a limb works its stuck joint (the lessons: a forearm or hand moves a stuck shoulder as the upper arm would)

var _patient: Patient
var _cam: Camera3D
var _bone := -1                          # the bone the spot you grabbed sits on
var _local := Vector3.ZERO               # that spot, in the bone's space
var _turn_dir := Vector2.ZERO            # head / back: the screen direction that turns it (fixed per grab)


func _init(patient: Patient, cam: Camera3D) -> void:
	_patient = patient
	_cam = cam


func is_holding() -> bool:
	return not held.is_empty()


func main_joint() -> String:
	return held[0] if is_holding() else ""


## the spot you're holding, on the skin (it moves with the bone under it)
func point() -> Vector3:
	return _patient.bone_transform(_bone) * _local if _bone >= 0 else Vector3.ZERO


## take hold where you aimed (a BodyAim.pick result); false if that part can't be grabbed
func grab(hit: Dictionary) -> bool:
	if hit.is_empty() or not GRAB.has(hit.part):
		return false
	_hold_joints_for(hit.part, hit.point, false)     # (one hand always levers: the back too, which turns at the waist)
	if not is_holding():
		return false
	leaning = false
	on_spot = false
	part = hit.part
	_grip_at(hit.part, hit.point)
	_turn_dir = _turn_direction(_patient.get_joint(main_joint()))
	return true


## the joint a hand at `p` on a body part would lean on, if that part is only ever leaned on (the
## back, unless they lie on their side: face down its upper half is the mid-back, then the lower
## back, then the pelvis; any other way up it's the lower back); "" for anywhere else
func lean_joint(on_part: String, p: Vector3) -> String:
	if on_part != "torso" or _patient.pose_index() == ON_SIDE:
		return ""
	if _patient.pose_index() != FACE_DOWN:
		return "bend"
	var up := _patient.along_part(on_part, p)
	return "arch" if up >= UPPER_BACK else ("bend" if up >= LOW_BACK else "pelvis")


## the spot on the spine your hand goes to for a joint you lean on (world)
func lean_spot(key: String) -> Vector3:
	var c: Dictionary = _patient.caps.torso
	return (c.pa as Vector3).lerp(c.pb, GameData.THRUST_SPOT[key]) + Vector3.UP * float(c.r) * 0.9


## set this hand on top of your other one, at `p` on a body part: you lean on that spot. It works
## the joint whose sore spot is under it (the nearest joint otherwise, which a thrust does nothing to)
func grab_stacked(on_part: String, p: Vector3) -> bool:
	if not GRAB.has(on_part):
		return false
	_hold_joints_for(on_part, p, true)               # (the mid-back, face down on the upper back)
	var key := main_joint() if main_joint() in GameData.THRUST_JOINTS else ""
	var near := INF
	if key == "":
		release()
		for j: Joint in _patient.order:
			var d := p.distance_to(_patient.pressure_point(j) if j.is_stuck() else j.pivot_w)
			if d < near:
				near = d
				key = j.key
		held.append(key)
		weights.append(1.0)
		_patient.hold_joint(key)
	leaning = true
	on_spot = near == INF or near <= ON_SPOT * _patient.size
	part = on_part
	_bone = _patient.bone_for_point(on_part, p)
	_local = _patient.bone_transform(_bone).affine_inverse() * p
	_turn_dir = Vector2.ZERO
	return true


func release() -> void:
	leaning = false
	on_spot = false
	part = ""
	for key in held:
		_patient.release_joint(key)
	held.clear()
	weights.clear()


## follow the mouse (m: its movement in pixels). follow: how closely; max_turn: most a joint turns
## per movement (radians)
func drag(m: Vector2, follow: float, max_turn: float) -> void:
	if leaning:
		return
	if _turn_dir != Vector2.ZERO:
		var step := clampf(_turn_dir.dot(m) * TURN_PER_PX, -2.0 * max_turn, 2.0 * max_turn)
		var j := _patient.get_joint(main_joint())
		_step_target(j, 0, step)
	else:
		_drag_limb(m, follow, max_turn)


## a sharp jolt in a screen direction (a slash): the held joints are flung that way, then your grip
## pulls them back. power: 1 for a crack, less for a slash that doesn't crack
func fling(dir: Vector2, power: float) -> void:
	if not is_holding() or dir == Vector2.ZERO or leaning:
		return
	if _turn_dir != Vector2.ZERO:
		var j := _patient.get_joint(main_joint())
		j.v[0] += _turn_dir.dot(dir) * FLING_PX * TURN_PER_PX * FLING_SPEED * power
		return
	var cols := _screen_columns()
	if cols.is_empty():
		return
	var d := GrabMath.solve(cols, dir * FLING_PX, 1.0)
	for k in cols.size():
		var j: Joint = cols[k][0]
		j.v[cols[k][1]] += d[k] * FLING_SPEED * power


## take hold of the joints this body part moves. The back moves the way it naturally can from how
## they lie: on their side it twists (a lumbar roll). Otherwise your hand rests on it to lean: on
## the mid-back (face down, the upper half) or the lower back (GameData.THRUST_JOINTS).
func _hold_joints_for(part: String, p: Vector3, to_lean: bool) -> void:
	var keys: Array = GRAB[part][0]
	var w: Array = GRAB[part][1]
	if to_lean and lean_joint(part, p) != "":
		keys = [lean_joint(part, p)]
		w = [1.0]
	held.clear()
	weights.clear()
	if lead_to_stuck and not to_lean:              # (a stuck joint up the limb from where you hold it: that one is worked, the limb moving as one)
		for n in range(1, keys.size()):
			var j := _patient.get_joint(keys[n])
			if j != null and j.is_stuck() and not _patient.get_joint(keys[0]).is_stuck():
				keys = [keys[n]]
				w = [1.0]
				break
	for n in keys.size():
		if _patient.get_joint(keys[n]) != null:
			held.append(keys[n])
			weights.append(w[n])
			_patient.hold_joint(keys[n])


## hold the spot you clicked on the skin, carried by the bone the held joint turns
func _grip_at(part: String, p: Vector3) -> void:
	if part == "head":
		_bone = _patient.bone_index("Head")
	elif part == "torso":
		_bone = _patient.get_joint(main_joint()).bone
	else:
		_bone = _patient.bone_for_point(part, p)
	_local = _patient.bone_transform(_bone).affine_inverse() * p


## a joint that turns one way only (head, back) turns at a steady rate as the mouse moves along
## the screen direction that turns it, so one swipe turns the head across. ZERO for limbs.
func _turn_direction(j: Joint) -> Vector2:
	if held.size() != 1 or j.axes.size() != 1 or j.axis_w.is_empty():
		return Vector2.ZERO
	var p := point()
	var p2: Vector3 = j.pivot_w + Basis(j.axis_w[0], 0.05) * (p - j.pivot_w)
	var sd := _cam.unproject_position(p2) - _cam.unproject_position(p)
	return sd.normalized() if sd.length() > 0.5 else Vector2.ZERO


## limbs: every held joint's axes share the work so the grip follows the mouse on screen; an axis
## at the end of its range drops out (the others take over) but your hand keeps forcing it
func _drag_limb(m: Vector2, follow: float, max_turn: float) -> void:
	var cols := _screen_columns()
	if cols.is_empty():
		return
	var d := GrabMath.solve(cols, m, follow)
	var free: Array = []
	for k in cols.size():
		if GrabMath.at_limit(cols[k][0], cols[k][1], d[k]):
			_force_past_limit(cols[k][0], cols[k][1], d[k], max_turn)
		else:
			free.append(cols[k])
	if free.size() < cols.size():
		cols = free
		if cols.is_empty():
			return
		d = GrabMath.solve(cols, m, follow)
	for k in cols.size():
		_step_target(cols[k][0], cols[k][1], clampf(d[k], -max_turn, max_turn))


## how the grip moves on screen per radian of each held axis: [joint, axis, Vector2, weight]
func _screen_columns() -> Array:
	var p := point()
	var s0 := _cam.unproject_position(p)
	var e := 0.03
	var cols: Array = []
	var main := _patient.get_joint(main_joint())
	var on_stop := main != null and main.open_wall() != null and main.open_wall().contact
	for n in held.size():
		var j := _patient.get_joint(held[n])
		if j == null or j.axis_w.is_empty():
			continue
		for i in j.axis_w.size():
			var p2: Vector3 = j.pivot_w + Basis(j.axis_w[i], e) * (p - j.pivot_w)
			cols.append([j, i, (_cam.unproject_position(p2) - s0) / e, weights[n] * (STEADY if n > 0 and on_stop else 1.0)])
	return cols


## move a held axis's target; turning back answers at once (no unwinding what overshot)
func _step_target(j: Joint, axis: int, step: float) -> void:
	var t := j.tg.duplicate()
	if (t[axis] - j.a[axis]) * step < 0.0:
		t[axis] = j.a[axis]
	t[axis] = _resisted(j, axis, t[axis], t[axis] + step)
	_patient.set_target(j.key, t)


func _force_past_limit(j: Joint, axis: int, step: float, max_turn: float) -> void:
	var t := j.tg.duplicate()
	t[axis] = _resisted(j, axis, t[axis], t[axis] + clampf(step, -max_turn, max_turn))
	_patient.set_target(j.key, t)


## past a joint's natural end your hand meets more and more resistance, so a stray swipe while you
## move them about can't force it far: only a steady push gets it to where it hurts
func _resisted(j: Joint, axis: int, from: float, to: float) -> float:
	var lo: float = j.lim[axis].x
	var hi: float = j.lim[axis].y
	if to > hi and to > from:
		var start := maxf(from, hi)
		return start + (to - start) * _give_past(start - hi)
	if to < lo and to < from:
		var start := minf(from, lo)
		return start + (to - start) * _give_past(lo - start)
	return to


## how much of your hand's movement gets through, this far past the end
func _give_past(over: float) -> float:
	return RESIST * clampf(1.0 - over / FIRM_AT, RESIST_FLOOR, 1.0)
