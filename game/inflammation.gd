class_name Inflammation
extends RefCounted
## Feature: inflammation. Every stuck joint you've felt shows an inflamed patch on its pressure point
## (the sore spot of skin over it): a soft, warm swelling that throbs gently and grows angrier each
## time you hurt that joint. Pressing it flushes the skin red, spreading out from the patch and,
## the harder you press, wrapping more of the joint (skin_flush.gdshader, through PatientLooks).
## A stuck joint tugged from elsewhere (NeighbourTugs) flushes for a moment too, felt yet or not.

const PATCH := 0.07                      # the inflamed patch's radius (metres, x body size)
const THROB := 1.6                       # throbs per second (radians: x TAU)

var _t: Treatment


func _init(treatment: Treatment) -> void:
	_t = treatment


func update() -> void:
	for key in _t.records:
		_update_joint(key)


func _update_joint(key: String) -> void:
	var j := _t.patient.get_joint(key)
	var rec: JointRecord = _t.records[key]
	var known: bool = _t.phase == Treatment.Phase.PLAY and j.is_stuck() and rec.touched
	var pressure := 0.0
	for w in j.walls:
		if not w.done:
			pressure = maxf(pressure, clampf(w.strain / (_t.profile.threshold * w.stiff), 0.0, 1.0))
	var tugged: float = _t.tugs.flush(key) if _t.phase == Treatment.Phase.PLAY and j.is_stuck() else 0.0
	var flush := maxf(pressure if known else 0.0, tugged)
	var throb := 0.5 + 0.5 * sin(_t.game_time * THROB * TAU + key.length())
	var swell := minf(1.0, 0.75 + 0.12 * throb + 0.1 * rec.hurt) if known else 0.0
	var radius := PATCH * _t.patient.size * (1.0 + 0.1 * throb + 0.3 * flush)
	var span := _span(j, flush)
	_t.patient.looks.set_skin(key, _t.patient.pressure_point(j), _t.patient.pressure_side(j), swell, radius, span[0], span[1], _t.patient.joint_radius(j), 0.025 + 0.06 * flush, flush, _t.patient.own_parts(j))


## the stretch of the body around a joint, as two points: a little way back toward the body and
## further out along the limb (more of it the harder you press)
static func _span(j: Joint, pressure: float) -> Array:
	var along := j.end_w - j.pivot_w
	var dir := along.normalized() if along.length() > 0.001 else Vector3.UP
	var reach := minf(along.length() * 0.6, 0.12 + 0.08 * pressure)
	return [j.pivot_w - dir * 0.05, j.pivot_w + dir * reach]
