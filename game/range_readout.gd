class_name RangeReadout
extends RefCounted
## Feature: measuring range. While you move a joint, a protractor arc (RangeArc) shows how far it
## has turned, ticking at each line (ProtractorTicks). On a stuck joint you've felt, it shows the
## stop and how far it can give. The game remembers how far you've moved every joint (RangeMemory),
## so the other side's reach shows as a ghost: compare left with right to find what's stuck.
## No arc while both hands lean on a spot (a thrust): that presses, it doesn't turn anything.

var _t: Treatment
var _arc: RangeArc
var _memory := RangeMemory.new()
var _ticks := ProtractorTicks.new()


## arc: the arc to draw on (already in the scene)
func _init(treatment: Treatment, arc: RangeArc) -> void:
	_t = treatment
	_arc = arc


func reset() -> void:
	_memory.clear()


## remember how far the held joints are moved (call while playing)
func record() -> void:
	for key in _t.hands.held:
		var j := _t.patient.get_joint(key)
		if j:
			_memory.record(j)


func update() -> void:
	var hands := _t.hands
	var work := _t.held_work()
	var j: Joint = work[0] if not work.is_empty() else _t.patient.get_joint(hands.main_joint())
	var cam := _t.player.cam
	var strain: float = _t.stretch.level_of(j.key) if j else 0.0
	var playing := _t.phase == Treatment.Phase.PLAY and not _t.thrust.active()   # (leaning your weight on a spot turns nothing: no arc)
	if not work.is_empty() and playing and _t.record(j.key).touched:
		var w: StuckWall = work[1]
		_arc.show_wall(j, w, _t.tension, hands.grip_point(), cam, _memory.other_side(j.key, w.dir), strain)
	elif hands.is_holding() and j and playing:
		_arc.show_reach(j, _memory.other_side(j.key, j.a), hands.grip_point(), cam, strain)
	else:
		_arc.hide_arc()
	_ticks.update(_arc, j.key if j else "")


## the arc is showing, and how far along it the joint is (radians; -1: no arc)
func arc_reading() -> float:
	return _arc.reading if _arc.visible else -1.0


## the joint you're working tensed back up (red: it locked up tighter): its stop jumps back
func setback(red: bool) -> void:
	_arc.setback(red)


## what the arc is marking right now: "stuck" / "end" / "ghost" -> the angle it's drawn at (radians)
func marks() -> Dictionary:
	return _arc.marks if _arc.visible else {}


## how far from the joint the arc is drawn (metres)
func arc_radius() -> float:
	return _arc.radius


## where a mark of the range arc is drawn right now ("stuck": the red bar, "end": the pale bracket;
## RangeArc.points), or null
func mark_point(which: String) -> Variant:
	return _arc.points.get(which) if _arc.visible else null


## how far the matching joint went the matching way (RangeMemory.other_side)
func other_side(key: String, dir: Array) -> float:
	return _memory.other_side(key, dir)


## when the protractor last ticked (msec)
func last_tick_ms() -> int:
	return _ticks.last_tick_ms()
