class_name ProblemSetter
extends RefCounted
## Feature: what's wrong with them. Once a new patient lies settled on the table, some of their
## joints are made stuck (PatientGenerator chose how many and which may be): each gets its stuck
## spots (WallMaker), a guarding posture, and its own difficulty (how hard to make it give, how
## long it stays ready to slash). A shoulder may come in dislocated instead (Reduction). After a
## joint is freed, the tightness may shift to a neighbour.

## how much harder than usual a stuck spot is to make give (x the patient's threshold): usually as
## usual, sometimes tighter. Never so tight that it needs more pressure than MOST_PRESS or than
## STIFF_ROOM of their "too rough" (so there's always a band to hold Space in before it's too rough).
const STIFFNESS := [1.0, 1.0, 1.0, 1.2, 1.35, 1.5]
const STIFF_ROOM := 0.85
const MOST_PRESS := 0.55
const READY_TIME := Vector2(1.0, 3.0)    # once primed, how long you have to slash (seconds)
const SHIFT_DELAY_MS := 1400             # after a full crack, how long before the tightness moves

var _t: Treatment
var _needed := false                     # problems still to make for this visit
var _shift := {}                         # {at (msec), key}: tightness about to move here


func _init(treatment: Treatment) -> void:
	_t = treatment


## a new visit: make its problems once the patient has settled
func reset() -> void:
	_needed = true
	_shift = {}


## tightness is about to move to another joint
func shift_pending() -> bool:
	return not _shift.is_empty()


func physics_update() -> void:
	if not _t.patient.is_settled():
		return
	if _needed and _t.phase == Treatment.Phase.PLAY:
		_needed = false
		_make_problems()
	if not _shift.is_empty() and Clock.msec() >= _shift.at:
		_shift_tightness()


## a joint was fully freed: the tightness may move on to a free neighbour
func after_freed(key: String) -> void:
	if randf() >= _t.profile.shift_chance:
		return
	var free: Array = GameData.NEIGHBOURS.get(key, []).filter(func(k): return _t.patient.get_joint(k) != null and not _t.patient.get_joint(k).is_stuck())
	if not free.is_empty():
		_shift = {"at": Clock.msec() + SHIFT_DELAY_MS, "key": free.pick_random()}


func _make_problems() -> void:
	var p := _t.profile
	var pool := p.pool.duplicate()
	pool.shuffle()
	var made := 0
	for key in pool:
		if made >= p.problem_count:
			break
		var dislocated: bool = key in GameData.CAN_DISLOCATE and randf() < p.dislocation_chance
		if _make_stuck(key, randf() < p.two_way_chance, p.talk == "specific", dislocated):
			made += 1
	_t.ui.set_patient(p.display_name, p.mood, CardText.complaint(p, _t.problems(), _t.patient))
	_t.refresh_todo()


func _shift_tightness() -> void:
	var key: String = _shift.key
	_shift = {}
	if not _make_stuck(key, false, true):
		_t.finish_if_free()
		return
	Sfx.play("shiftd")
	_t.ui.pop("The tightness shifted", "jade", _t.pivot(key), -40.0)
	_t.say(GameData.line("tightness_moved") % GameData.region(key))
	_t.refresh_todo()


## make joint `key` stuck (or, `dislocated`, put it out of its socket); false if it has no stuck
## spot that works here
func _make_stuck(key: String, two_way: bool, told: bool, dislocated := false) -> bool:
	var walls := _t.patient.make_walls(key, two_way and not dislocated, Vector2i(1, 1) if dislocated else _t.profile.cracks, _in_position(key))
	if walls.is_empty() and dislocated and key in Reduction.LIFTED:
		walls = [Reduction.lifted_wall()]            # (a leg's own stop is set by Reduction.dislocate: it needs no stuck spot found first)
	if walls.is_empty():
		return false
	_roll_difficulty(walls)
	var j := _t.patient.get_joint(key)
	if dislocated:
		Reduction.dislocate(_t.patient, j, walls[0])
	j.walls = walls
	_t.patient.set_pressure_point(j, _sore_side(key))
	_t.patient.posture.guard(key, not dislocated or key.begins_with("arm"))    # (a hip that's out isn't held guarded: it lies where it fell, and its line was found from there. A shoulder's guard is only its shrug)
	var rec := _t.record(key)
	rec.problem = true
	rec.found = told
	return true


## each stuck spot rolls how tight it is to make give, and how long it stays ready to slash
func _roll_difficulty(walls: Array[StuckWall]) -> void:
	var p := _t.profile
	var most_press := minf(MOST_PRESS, p.hard * STIFF_ROOM)
	var most := most_press * StuckRules.PUSH / (StuckRules.GIVE_AT * p.threshold)
	for w in walls:
		w.stiff = minf(STIFFNESS.pick_random(), most)   # (under 1 eases a patient too stiff to tap through)
		w.ready_time = randf_range(READY_TIME.x, READY_TIME.y)


## the side of the body the pressure point goes on: whichever will face up when the joint is worked
## (the front for most, the back for joints worked face down)
func _sore_side(key: String) -> Vector3:
	var front: Vector3 = _t.patient.body_axes()[2]
	return -front if key in GameData.SPOT_ON_BACK else front


## is the patient lying the way this joint needs to be worked? (if not, its stuck spot is made
## without checking it can be reached from here: you'll roll them first)
func _in_position(key: String) -> bool:
	if key.begins_with("knee"):                      # (a knee can't bend where the leg lies: the heel is on the table. You lift the leg first, so where it lies now says nothing)
		return false
	return GameData.pose_ok(key, _t.patient.pose_index())
