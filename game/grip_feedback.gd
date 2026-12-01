class_name GripFeedback
extends RefCounted
## Feature: what your grip feels. The dot at your hand shows the state of the joint you hold:
## resting against its stop, straining, too rough, or ready to slash (pulsing faster as the time to
## slash runs out). Your hand trembles as you strain. (Nothing marks where to pin: the hint line
## names the part of the body, and the force meter tells you whether your pin holds.)

var _t: Treatment


func _init(treatment: Treatment) -> void:
	_t = treatment


func update() -> void:
	var hands := _t.hands
	var rules := _t.rules
	var holding := hands.is_holding()
	var strain := rules.strain_max
	hands.shake = (0.0015 + 0.006 * pow(clampf(strain, 0, 1.6), 2)) * (2.0 if rules.rough_now else 1.0) if holding and (strain > 0.1 or rules.rough_now) else 0.0
	var work := _t.held_work()
	var w: StuckWall = work[1] if not work.is_empty() else null
	var j: Joint = work[0] if not work.is_empty() else _t.patient.get_joint(hands.main_joint())
	var now := Clock.msec() / 1000.0
	if not holding or _t.phase != Treatment.Phase.PLAY:
		hands.set_force(0)
	elif w and w.ready:
		var hurry := 1.0 - clampf(w.ready_left / maxf(w.ready_time, 0.01), 0.0, 1.0) if w.ready_left >= 0.0 else 0.0
		hands.set_force(4, 1.5 + 0.4 * sin(now * (20.0 + 40.0 * hurry)))
	elif rules.rough_now or _t.pain_flash() > 0.6 or _t.stretch.level > Overstretch.WARN:
		hands.set_force(3, 1.2)
	elif strain > 0.55:
		hands.set_force(2, 0.9 + 0.8 * (w.give if w else 0.0) + 0.1 * sin(now * 30.0))
	elif j and j.at_wall:
		hands.set_force(1, 0.7 + 0.5 * _t.press)
	else:
		hands.set_force(0)
