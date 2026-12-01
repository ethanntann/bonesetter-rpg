class_name BoneAnatomy
extends RefCounted
## What the x-ray shows going on inside a stuck joint, once you've felt it:
## - the bone sits out of place (a limb partly out of its socket, or a vertebra slipped sideways),
##   pushed back from the way it needs levering. It eases back as you press and it gives, and snaps home on the crack with a
##   small overshoot. With more cracks to go it sits less far out each time.
## - the tight muscle across the joint, on the side that stretches: a belly tapering into a tendon.
##   It bunches up and its fibres heat toward orange as you near the stop and press, and it
##   flickers white when you're too rough.
## - when the patient dies, the joint that killed them breaks: everything below it is wrenched out
##   of place and red fracture lines spread over the bone.
## The treatment calls update() every frame; it all shows only in x-ray (cracks, death, bone vision).

const SHIFT := 0.045                     # how far a stuck limb sits out of place (metres, size 1)
const SHIFT_OUT := 2.2                   # a dislocated limb sits this many times further out
const SHIFT_TRUNK := 0.018               # a stuck vertebra
const TRUNK := ["neck", "twist", "bend", "arch", "pelvis"] # these slip one bone; limbs move whole
const SNAP_IN := 0.06                    # seconds the crack takes to put it back
const SNAP_TIME := 1.2                   # seconds the overshoot rings for
const BREAK_SHIFT := 0.11                # how far a broken joint is wrenched
const BREAK_SPREAD := 0.12               # how far the fracture lines reach (metres, size 1)
const BREAK_TIME := 0.3                  # seconds they take to spread

var _patient: Patient
var _fx := {}                            # joint key -> {off, off0, snap_t, dir}
var _broken := ""                        # the joint that broke ("" = none)
var _break_t := 0.0
var _break_dir := Vector3.ZERO


func _init(patient: Patient) -> void:
	_patient = patient


func reset() -> void:
	_fx.clear()
	_broken = ""
	_patient.looks.clear_anatomy()


## the crack: the bone goes back in
func snap(key: String) -> void:
	if _fx.has(key):
		_fx[key].off0 = _fx[key].off
		_fx[key].snap_t = 0.0


## the patient died of this joint: it breaks
func break_joint(key: String) -> void:
	var j := _patient.get_joint(key)
	if j == null:
		return
	_broken = key
	_break_t = 0.0
	var limb := (j.end_w - j.pivot_w).normalized()
	_break_dir = -(_fx[key].out as Vector3) if _fx.has(key) else limb.cross(Vector3.UP).normalized()
	if _break_dir.length() < 0.5:
		_break_dir = Vector3.FORWARD


## rough_key: the joint being pressed too hard right now ("" = none)
func update(dt: float, records: Dictionary, profile: PatientProfile, tension: float, rough_key: String, time: float) -> void:
	for key in records:
		var rec: JointRecord = records[key]
		if rec.problem and key != _broken:
			_update_joint(key, rec, dt, profile, tension, key == rough_key, time)
	if _broken != "":
		_update_break(dt)


func _update_joint(key: String, rec: JointRecord, dt: float, profile: PatientProfile, tension: float, rough: bool, time: float) -> void:
	var j := _patient.get_joint(key)
	var w := j.open_wall()
	if not _fx.has(key):
		_fx[key] = {"off": 1.0, "off0": 0.0, "snap_t": -1.0, "dir": Vector3.ZERO, "out": Vector3.ZERO, "far": 1.0}
	var f: Dictionary = _fx[key]
	var sr := 0.0
	var close := 0.0
	var want := 0.0
	if w:
		sr = clampf(w.strain / (profile.threshold * w.stiff * (1.0 + tension)), 0.0, 1.0)
		close = w.close
		f.dir = _lever_dir(j, w)
		f.out = _out_dir(key, j, f.dir)
		f.far = SHIFT_OUT if w.out else 1.0
		want = float(w.left) / w.total * (1.0 - 0.55 * sr) * (1.0 - 0.4 * w.give)
	var off := _offset(f, want, dt)
	if w and close >= 0.99 and f.snap_t < 0.0:
		off += 0.06 * sin(time * 60.0)                 # trembling against the stop
	var shown: bool = rec.touched or f.snap_t >= 0.0
	var amount := (SHIFT_TRUNK if key in TRUNK else SHIFT) * _patient.size * float(f.far)
	if not j.posed:                                  # (its bone is another joint's, or carries the whole body: nothing of its own to show slipped)
		amount = 0.0
	var shift: Vector3 = (f.out as Vector3) * amount * off if shown else Vector3.ZERO
	_patient.looks.set_bone_shift(j.bone, shift, not key in TRUNK)
	if w and shown and f.snap_t < 0.0:
		_draw_tendon(key, j, f.dir, shift, sr, close, rough, time)
	else:
		_patient.looks.hide_tendon(key)


## how far out of place it is now: following `want`, or snapping home after a crack
func _offset(f: Dictionary, want: float, dt: float) -> float:
	if f.snap_t >= 0.0:
		f.snap_t += dt
		var t: float = f.snap_t
		if t < SNAP_IN:
			f.off = f.off0 * (1.0 - t / SNAP_IN)
		else:
			f.off = -0.35 * exp(-(t - SNAP_IN) * 5.0) * sin((t - SNAP_IN) * 18.0)
		if t >= SNAP_TIME:
			f.snap_t = -1.0
			f.off = 0.0
		return f.off
	f.off = lerpf(f.off, want, 1.0 - exp(-6.0 * dt))
	return f.off


## the tight muscle on the side that stretches when you lever it: its belly on the body side, its
## tendon crossing the joint to insert past it (on the bone that's out of place, so it moves with it)
func _draw_tendon(key: String, j: Joint, lever: Vector3, shift: Vector3, sr: float, close: float, rough: bool, time: float) -> void:
	var s := _patient.size
	var parent := _patient.skel.get_bone_parent(j.bone)
	var toward_body := (Geom.bone_world(_patient.skel, parent) - j.pivot_w).normalized() if parent >= 0 else -lever
	var toward_end := (j.end_w - j.pivot_w).normalized()
	var side := -lever * 0.03 * s
	var a := j.pivot_w + toward_body * 0.2 * s + side
	var b := j.pivot_w + toward_end * 0.07 * s + side + shift
	# it bunches up as it guards against your pressing, and twitches at the stop
	var width := 0.048 * s * (1.0 + 0.2 * close + 0.3 * sr) * (1.0 + 0.04 * sin(time * (3.0 + 9.0 * close)))
	_patient.looks.set_tendon(key, a, b, width, clampf(sr * 0.85 + close * 0.15, 0.0, 1.0), 1.0 if rough else 0.0, 0.85 + 0.15 * close)


## which way the bone sits out of place: a limb partly out of its socket (a gap opens along the
## bone) and pushed back from the way it needs levering; a vertebra just slips sideways
static func _out_dir(key: String, j: Joint, lever: Vector3) -> Vector3:
	if key in TRUNK:
		return -lever
	var along := (j.end_w - j.pivot_w).normalized()
	return (along * 0.8 - lever * 0.6).normalized()


## which way the far end moves when the joint is levered toward its stop (world, unit)
static func _lever_dir(j: Joint, w: StuckWall) -> Vector3:
	var arm := j.end_w - j.pivot_w
	var moved := WallMaker.turn_along(j, w.dir, 0.1) * arm - arm
	return moved.normalized() if moved.length() > 0.0001 else Vector3.ZERO


func _update_break(dt: float) -> void:
	var j := _patient.get_joint(_broken)
	_break_t += dt
	var wrench := 1.0 - exp(-14.0 * _break_t)
	_patient.looks.set_bone_shift(j.bone, -_break_dir * BREAK_SHIFT * _patient.size * wrench, true)
	_patient.looks.hide_tendon(_broken)
	var spread := BREAK_SPREAD * _patient.size * smoothstep(0.0, BREAK_TIME, _break_t)
	_patient.looks.set_fracture(j.pivot_w, spread, 1.0)


## this joint's bone is snapping home after a crack (or has)
func snapped(key: String) -> bool:
	return _fx.has(key) and float(_fx[key].snap_t) >= 0.0
