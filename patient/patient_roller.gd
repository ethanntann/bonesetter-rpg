class_name PatientRoller
extends RefCounted
## Rolls the patient about their spine to the next position (on the back, on a side, face down,
## the other side). They turn where they lie, like a log: the trunk stays resting on the table all
## the way round (Patient keeps it there each tick), and the limbs go on colliding with the table
## and the body as they come over, so nothing floats and nothing passes through.

const DURATION := 1.5                # seconds a roll takes
const ROCK_TURN := 0.2               # a rock: they tip this far the way they'd roll (radians), and settle back...
const ROCK_TIME := 1.1               # ...in this long (seconds)

var _patient: Patient
var _from := Transform3D()
var _to := Transform3D()
var _t := -1.0                       # 0..1 while rolling (or rocking), -1 when not
var _rocking := false                # it's only a rock: there and back


func _init(patient: Patient) -> void:
	_patient = patient


func is_rolling() -> bool:
	return _t >= 0.0 and not _rocking


func cancel() -> void:
	if _t >= 0.0 and _rocking:
		_patient.global_transform = _from
	_t = -1.0
	_rocking = false


## how they lie, in quarter turns: 0 on the back, 1 / -1 on a side, 2 face down
func quarters() -> int:
	var ax := _patient.body_axes()
	var spine: Vector3 = ax[1]
	spine.y = 0.0
	if spine.length() < 0.01:
		return 0
	spine = spine.normalized()
	var side := spine.cross(Vector3.UP).normalized()
	var front: Vector3 = ax[2]
	return wrapi(roundi(atan2(front.dot(side), front.dot(Vector3.UP)) / (PI / 2.0)), -1, 3)


## they rock a little the way a roll of `dir` would turn them, and settle back as they lay
func rock(dir: int) -> void:
	if _t >= 0.0:
		return
	if _begin(dir, ROCK_TURN):
		_rocking = true


## start a roll (dir 1 or -1). False if one is already going or the body can't be rolled.
func start(dir: int) -> bool:
	if is_rolling():
		return false
	cancel()                                         # (a rock under way gives way to the roll)
	return _begin(dir, -1.0)


## set up a turn about the spine the way a roll of `dir` goes: all the way to the next position, or
## only `at_most` radians (a rock; -1: all the way)
func _begin(dir: int, at_most: float) -> bool:
	if not _patient.caps.has("torso"):
		return false
	var ax := _patient.body_axes()
	var spine: Vector3 = ax[1]
	spine.y = 0.0
	if spine.length() < 0.01:
		return false
	spine = spine.normalized()
	var turn := _turn_to_next_position(spine, ax[2], dir)
	if at_most >= 0.0:
		turn = signf(turn) * minf(absf(turn), at_most)
	var torso: Dictionary = _patient.caps.torso
	var c: Vector3 = (torso.pa + torso.pb) * 0.5
	var rot := Basis(spine, turn)
	_from = _patient.global_transform
	_to = Transform3D(rot * _from.basis, c + rot * (_from.origin - c))
	_t = 0.0
	return true


## turn them instantly onto the nearest exact position (straight on the back, side or front):
## the model's own pose can leave the body tipped part-way over
func square_up() -> void:
	var ax := _patient.body_axes()
	var spine: Vector3 = ax[1]
	spine.y = 0.0
	if spine.length() < 0.01 or not _patient.caps.has("torso"):
		return
	spine = spine.normalized()
	var side := spine.cross(Vector3.UP).normalized()
	var front: Vector3 = ax[2]
	var q := atan2(front.dot(side), front.dot(Vector3.UP)) / (PI / 2.0)
	var rot := Basis(spine, (roundf(q) - q) * PI / 2.0)
	var torso: Dictionary = _patient.caps.torso
	var c: Vector3 = (torso.pa + torso.pb) * 0.5
	_patient.global_transform = Transform3D(rot * _patient.global_basis, c + rot * (_patient.global_position - c))


## how far to turn about the spine to land exactly on the next quarter: measured from the chest
## facing up (0 = on the back, ±90° on a side, 180° face down)
static func _turn_to_next_position(spine: Vector3, front: Vector3, dir: int) -> float:
	var side := spine.cross(Vector3.UP).normalized()
	var q := atan2(front.dot(side), front.dot(Vector3.UP)) / (PI / 2.0)
	var target := floorf(q + 0.25) + 1.0 if dir > 0 else ceilf(q - 0.25) - 1.0
	return (target - q) * PI / 2.0


## move the roll on; returns true while still rolling. When it ends the patient lies down again.
func step(dt: float) -> bool:
	if _t < 0.0:
		return false
	if _rocking:
		_t = minf(1.0, _t + dt / ROCK_TIME)
		var there := sin(PI * _t)                        # there and back
		var rq := _from.basis.get_rotation_quaternion().slerp(_to.basis.get_rotation_quaternion(), there)
		_patient.global_transform = Transform3D(Basis(rq).scaled_local(_from.basis.get_scale()), _from.origin.lerp(_to.origin, there))
		if _t >= 1.0:
			_patient.global_transform = _from
			_t = -1.0
			_rocking = false
		return true
	_t = minf(1.0, _t + dt / DURATION)
	var e := smoothstep(0.0, 1.0, _t)
	var q := _from.basis.get_rotation_quaternion().slerp(_to.basis.get_rotation_quaternion(), e)
	var scale := _from.basis.get_scale()
	_patient.global_transform = Transform3D(Basis(q).scaled_local(scale), _from.origin.lerp(_to.origin, e))
	if _t >= 1.0:
		_t = -1.0
		_patient.lie_down()
	return true
