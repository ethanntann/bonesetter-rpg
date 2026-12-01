class_name PatientPosture
extends RefCounted
## Feature: a stuck joint is held guarded, so you can see something's wrong before touching it.
## The neck and back turn away from the way they're stuck (the mid-back hunches); elbows and knees
## stay bent; a wrist is held cocked and an ankle turned; a hip lets the leg fall out; a shoulder is
## shrugged up toward the ear (also when it's dislocated). The pelvis shows nothing: its bone
## carries the whole body. A dislocated hip isn't held guarded: it lies where it fell. Freed, the joint relaxes. Tugged, a
## stuck joint flinches deeper into its guard for a moment. Each joint's guard is an angle added on
## top of its pose (Joint.posture), eased toward what's wanted (Joint.posture_want).

## guard angles (radians): turned away from the stuck way, or held at a fixed angle per axis
const AWAY := {"neck": 0.8, "twist": 0.24, "bend": 0.26, "arch": 0.18}
const HOLD := {"elbow": [0.9], "knee": [0.75], "leg": [-0.4, 0.0], "wrist": [0.5], "ankle": [0.4]}
const SHRUG := 0.45                      # how far a guarded shoulder's collarbone turns up (radians)
const EASE := 4.0                        # how quickly a posture settles (per second)
const FLINCH := 0.14                     # how far a tug jerks a joint deeper into its guard

var _patient: Patient
var _shrug := {"Left": [0.0, 0.0], "Right": [0.0, 0.0]}   # side -> [now, wanted]
var _shrug_axis := {}                    # side -> the collarbone's turn axis that lifts the shoulder


func _init(patient: Patient) -> void:
	_patient = patient


func reset() -> void:
	for side in _shrug:
		_shrug[side] = [0.0, 0.0]


## hold a stuck joint guarded (on) or let it relax (off). A guard that depends on the way it's stuck
## follows its first open wall, so call this again when that changes.
func guard(key: String, on: bool) -> void:
	var j := _patient.get_joint(key)
	if j == null:
		return
	var kind := _kind(key)
	for i in j.posture_want.size():
		j.posture_want[i] = 0.0
	var w := j.open_wall()
	if on and AWAY.has(kind) and w:
		for i in mini(w.dir.size(), j.posture_want.size()):
			j.posture_want[i] = -w.dir[i] * AWAY[kind]
	elif on and HOLD.has(kind):
		var hold: Array = HOLD[kind]
		for i in mini(hold.size(), j.posture_want.size()):
			j.posture_want[i] = hold[i]
	if kind == "arm":
		_shrug[_side(key)][1] = SHRUG if on else 0.0


## a sudden flinch (it was tugged): it jerks further into its guard, then settles back
func flinch(key: String, amount := 1.0) -> void:
	var j := _patient.get_joint(key)
	if j == null:
		return
	var w := j.open_wall()
	for i in j.posture.size():
		var away: float = -w.dir[i] if w and i < w.dir.size() else 0.0
		j.posture[i] += (away * FLINCH + randf_range(-0.03, 0.03)) * amount
	if _kind(key) == "arm":
		_shrug[_side(key)][0] += 0.25 * amount


## ease every posture toward what's wanted (each physics frame)
func ease(dt: float) -> void:
	var k := 1.0 - exp(-EASE * dt)
	for j in _patient.order:
		for i in j.posture.size():
			j.posture[i] = lerpf(j.posture[i], j.posture_want[i], k)
	for side in _shrug:
		_shrug[side][0] = lerpf(_shrug[side][0], _shrug[side][1], k)


## lift each shrugged shoulder toward the ear by turning its collarbone (before the arms are posed)
func apply_shrugs() -> void:
	var skel := _patient.skel
	for side in _shrug:
		var b := _patient.bone_index(side + "Shoulder")
		if b < 0:
			continue
		var rest_q := skel.get_bone_rest(b).basis.get_rotation_quaternion()
		var amount: float = _shrug[side][0]
		if absf(amount) < 0.001:
			skel.set_bone_pose_rotation(b, rest_q)
			continue
		if not _shrug_axis.has(side):
			_shrug_axis[side] = _lift_axis(side, b)
		skel.set_bone_pose_rotation(b, rest_q * Quaternion(_shrug_axis[side], amount))


## the collarbone turn that swings the shoulder toward the head (in the collarbone's own space)
func _lift_axis(side: String, shoulder: int) -> Vector3:
	var skel := _patient.skel
	var rest := func(bone_name: String) -> Vector3: return skel.get_bone_global_rest(_patient.bone_index(bone_name)).origin
	var clav: Vector3 = rest.call(side + "UpperArm") - skel.get_bone_global_rest(shoulder).origin
	var up: Vector3 = (rest.call("Head") - rest.call("Hips")).normalized()
	return (skel.get_bone_global_rest(shoulder).basis.inverse() * clav.cross(up)).normalized()


## "arm1", "arm-1" -> "arm"
static func _kind(key: String) -> String:
	return key.rstrip("-1")


static func _side(key: String) -> String:
	return "Right" if key.ends_with("-1") else "Left"


## how far a shoulder is shrugged now, and how far it's meant to be (side: "Left" / "Right")
func shrug(side: String) -> Vector2:
	var s: Array = _shrug.get(side, [0.0, 0.0])
	return Vector2(s[0], s[1])
