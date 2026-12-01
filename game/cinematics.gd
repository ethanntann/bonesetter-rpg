class_name Cinematics
extends Node
## Time and camera for the dramatic moments: each shift plays in slow motion, seen through your own
## eyes (the view turns a little toward the joint and closes in, your hands in sight); a perfect read freezes time for a blink (hit-stop); a reflex you see for
## the first time runs slower; and death plays out with the camera on the broken joint.
## Also drives the patient's x-ray look during these moments.

const DEATH_FOV := 34.0
const TURN_IN := 0.4                     # a shift turns your view this much of the way toward the joint

var _cam: Camera3D
var _head: Node3D
var _patient: Node3D                      # the patient (anything with `looks`)
var _fov0 := 70.0
var view_scale := 1.0                    # the view angle, as a share of the usual (the game sets it: closer in to read your notes)
var _shot := {}                          # the crack being shown: {t, focus, dur, small}
var _hitstop := 0.0
var _cam_dir := Vector3.ZERO             # where the camera looks from, fixed per shot
var _xray := 0.0
var _away := false                       # the camera has left your eyes (a death): your arms are hidden


func setup(cam: Camera3D, patient: Node3D) -> void:
	_cam = cam
	_head = cam.get_parent()
	_patient = patient
	_fov0 = cam.fov


## a crack: slow motion and the camera swooping to the joint (small = one of several cracks); the
## patient turns see-through with their bones showing, unless not xray
func play_crack(focus: Vector3, small: bool, bone: int, xray := true) -> void:
	_shot = {"t": 0.0, "focus": focus, "dur": 1.0 if small else 2.2, "small": small, "xray": xray}
	_cam_dir = Vector3.ZERO
	(_patient.get("looks") as PatientLooks).hot_bone = bone


func hitstop(sec: float) -> void:
	_hitstop = maxf(_hitstop, sec)


func is_playing() -> bool:
	return not _shot.is_empty()


## seconds of the current shot still to play (0 if none)
func time_left() -> float:
	return 0.0 if _shot.is_empty() else float(_shot.dur) - float(_shot.t)


## your arms are hidden while the camera is away from your eyes (only as they die: a shift is seen
## through your eyes, your hands on the limb)
func arms_visible() -> bool:
	return not _away


func reset() -> void:
	_shot = {}
	_hitstop = 0.0
	_cam_dir = Vector3.ZERO
	Engine.time_scale = 1.0


## advance the moment and set how fast time runs. death_t < 0 when nobody is dying.
## Returns the time scale.
func update_time(rdt: float, learning_reflex: bool, death_t: float) -> float:
	var ts := 1.0
	if not _shot.is_empty():
		_shot.t += rdt
		var d: float = _shot.dur
		ts = 0.06 if _shot.t < d * 0.55 else (0.3 if _shot.t < d * 0.8 else 1.0)
		if _shot.t > d:
			_shot = {}
			(_patient.get("looks") as PatientLooks).hot_bone = -1
	if learning_reflex and _shot.is_empty():
		ts = 0.4
	if _hitstop > 0.0:
		_hitstop -= rdt
		ts = 0.03
	if death_t >= 0.0:
		ts = 0.3 if death_t < 0.45 else (0.12 if death_t < 1.7 else (0.45 if death_t < 2.4 else 1.0))
	Engine.time_scale = ts
	return ts


## the camera: at your eyes, swooping to a crack, or on the broken joint (death_focus) as they die
func update_camera(rdt: float, death_focus: Variant, death_t: float, crunched: bool) -> void:
	var fov := _fov0 * view_scale
	var k := 0.0
	var focus := Vector3.ZERO
	var dist := 0.5
	var t := 0.0
	var shake := 0.0
	if not _shot.is_empty():
		var d: float = _shot.dur
		t = _shot.t
		k = clampf(t / (d * 0.12), 0, 1) * clampf((d - t) / (d * 0.22), 0, 1)
		focus = _shot.focus
		dist = 0.95 if _shot.small else 0.75
		fov -= (10.0 if _shot.small else 20.0) * maxf(0.0, 1.0 - t / (d * 0.8))
		shake = maxf(0.0, (0.008 if _shot.small else 0.016) * (1.0 - t / 0.3))
	elif death_focus != null:
		focus = death_focus
		k = 1.0
		t = death_t
		dist = 1.0 - 0.25 * clampf(death_t / 2.4, 0, 1)
		fov = DEATH_FOV
		shake = 0.022 * maxf(0.0, 1.0 - (death_t - 0.45) / 0.7) if crunched else 0.0
	_away = k > 0.0 and death_focus != null and _shot.is_empty()
	if _away:
		_swoop(focus, dist, t, k, shake)
	elif k > 0.0:
		_close_in(focus, k, shake)
	else:
		_cam.transform = Transform3D.IDENTITY
	_cam.fov += (fov - _cam.fov) * (1.0 - exp(-rdt * 12.0))


## a shift, through your eyes: the view turns part way toward the joint (k = 1: as far as it goes) and
## shakes with the snap; the field of view closes in (update_camera)
func _close_in(focus: Vector3, k: float, shake: float) -> void:
	var at := _head.global_position
	var look := Basis.looking_at(focus - at, Vector3.UP) if (focus - at).length() > 0.05 else _head.global_basis
	var q := _head.global_basis.get_rotation_quaternion().slerp(look.get_rotation_quaternion(), k * TURN_IN)
	_cam.global_transform = Transform3D(Basis(q), at + Geom.jitter(shake))


## blend from your eyes (k = 0) to a slowly circling view of `focus` (k = 1)
func _swoop(focus: Vector3, dist: float, t: float, k: float, shake: float) -> void:
	if _cam_dir == Vector3.ZERO:
		_cam_dir = _head.global_position - focus
		_cam_dir.y = maxf(_cam_dir.y, 0.45 * _cam_dir.length())
		_cam_dir = _cam_dir.normalized()
	var pos := _head.global_position.lerp(focus + _cam_dir.rotated(Vector3.UP, t * 0.3) * dist, k) + Geom.jitter(shake)
	var look := Basis.looking_at(focus - pos, Vector3.UP)
	var q := _head.global_basis.get_rotation_quaternion().slerp(look.get_rotation_quaternion(), k)
	_cam.global_transform = Transform3D(Basis(q), pos)


## x-ray during cracks and the first moments of death (or always, with bone vision on); grey as
## they die
func update_looks(rdt: float, death_t: float, grey: float, bone_vision := false) -> void:
	var want := 1.0 if (bone_vision or (not _shot.is_empty() and _shot.xray) or (death_t >= 0.0 and death_t < 2.8)) else 0.0
	_xray += (want - _xray) * (1.0 - exp(-rdt * 9.0))
	(_patient.get("looks") as PatientLooks).set_look(_xray if _xray > 0.01 else 0.0, grey)
