class_name Reduction
extends RefCounted
## Feature: a dislocation, and putting it back (a reduction). A shoulder or hip (GameData.CAN_DISLOCATE)
## that has come out of its socket hardly moves at all, and it isn't shifted with a flick: jerking it does nothing but
## frighten them. It goes back in three steps, all on the force meter over the joint:
##   1. Traction. Pin the body (that's your counter-pull), bring the limb to where it stops and hold
##      Space: a steady pull, in the gold band as for any joint. The muscles holding it out tire.
##   2. Lining up. They only tire while the bone sits in line with its socket. Slide the limb
##      sideways along the stop until the needle on the meter's rim sits on the gold mark.
##   3. The swing home. Once the muscles have let go, the line itself starts to move back toward
##      where the limb lay, wandering to either side as it goes: keep pulling and follow it, the
##      needle on the mark all the way. The line only moves while you're on it, so you can't rush
##      it; get well off it and the muscles grab again. At the end of the swing the bone slides in.
##      (As a real reduction goes: traction until the muscles relax, then the limb is turned
##      gently to walk the bone over the rim. Nothing is let go until it's in.)
## There is no reflex. A dislocation is a StuckWall with `out` set (and `line`, where across its
## direction the joint lines up); the pressing rules (StuckRules) run it as they do any stuck spot,
## and this class adds the three things above.

const LIFTED := ["leg1", "leg-1"]        # joints whose stop is always found by lifting the limb (see dislocate)
const LIFT_LEAN := 0.3                   # ...give or take this much to either side (radians)
const OUT_AT := 0.22                     # a dislocated joint stops this soon (radians): it hardly moves
const LINE := Vector2(0.3, 0.5)          # how far to the side the line lies (radians), either way...
const LINE_NEAREST := 0.25               # ...or this, if the limb can't get that far from how they lie. Never nearer: it must be found
const LINE_WIDTH := 0.1                  # within this of the line (radians), it's lined up
const NEEDLE_FULL := 0.6                 # the meter's needle is hard over this far off the line (radians)
const OFF_LINE_LOSES := 0.12             # off the line, what the muscles had given comes back this fast (per second)
const HOME := 0.0                        # where the swing ends (radians across): back where the limb lay
const SWING_TIME := 6.0                  # the swing home takes this long with your needle on the mark all the way (seconds)
const WANDER := 0.14                     # on the way the mark wanders this far to either side of the straight path (radians: more than LINE_WIDTH, so you have to follow)...
const WANDERS := 2.0                     # ...this many times there and back, dying away as it nears home
const GRABS_AT := 0.3                    # this far off the line mid-swing (radians), the muscles grab again...
const GRAB_KEEPS := 0.5                  # ...keeping this much of what they'd given
const GRAB_TENSES := 0.1                 # ...and they tense this much
const READY_FOR := 18.0                  # let go, the muscles stay let go at least this long (seconds): time for the swing
const WARN_GAP := 1.5                    # a flick is answered at most this often (seconds)
const FLICK_TENSES := 0.06               # ...and tenses them this much

var _t: Treatment
var _kept := -1.0                        # what the worked joint had given last frame (-1: not working one)
var _warned_at := -9.0


func _init(treatment: Treatment) -> void:
	_t = treatment


func reset() -> void:
	_kept = -1.0
	_warned_at = -9.0


## a stuck spot for a joint in LIFTED to be dislocated from, when none could be found for it
static func lifted_wall() -> StuckWall:
	var up: Array[float] = [0.0, -1.0]
	return StuckWall.new(up, OUT_AT, 1, "")


## turn a joint's stuck spot into a dislocation: it stops almost at once, takes one reduction, and
## lines up somewhere to the side that the limb can reach
static func dislocate(patient: Patient, j: Joint, w: StuckWall) -> void:
	w.out = true
	if j.key in LIFTED:                              # a leg is brought to its stop by lifting it, so its line lies to one side or the other:
		var lean := randf_range(-LIFT_LEAN, LIFT_LEAN)   # a line that needed it held at some height couldn't be kept (the knee sags, the heel finds the table)
		var lifting: Array[float] = [sin(lean), -cos(lean)]
		w.dir = lifting
	w.left = 1
	w.total = 1
	w.at = minf(w.at, OUT_AT)
	w.at_start = w.at
	w.how = "out of its socket"
	if _place_line(patient, j, w):
		return
	if j.axes.size() == 2 and not j.key in LIFTED:   # (no line the limb can reach this way: turn the way it's out until one can)
		var first: Array[float] = w.dir.duplicate()
		for k in range(1, 12):
			var th := TAU * k / 12.0
			var turned: Array[float] = [first[0] * cos(th) - first[1] * sin(th), first[0] * sin(th) + first[1] * cos(th)]
			w.dir = turned
			if _place_line(patient, j, w):
				return
		w.dir = first
	# (no way checked out: take the side that lifts the limb, which is the freer one)
	w.line = LINE_NEAREST * (1.0 if _end_height(j, w.angles_at(w.at, LINE_NEAREST)) >= _end_height(j, w.angles_at(w.at, -LINE_NEAREST)) else -1.0)
	w.line_from = w.line


## put the line to one side of wall w that the limb can reach, far out or else nearer in; false if neither
## side can be reached either way
static func _place_line(patient: Patient, j: Joint, w: StuckWall) -> bool:
	for far: float in [randf_range(LINE.x, LINE.y), LINE_NEAREST]:
		# of the two sides, try first the one that lifts the limb: the other presses it toward what it lies on
		var sides := [1.0, -1.0]
		if _end_height(j, w.angles_at(w.at, -far)) > _end_height(j, w.angles_at(w.at, far)):
			sides = [-1.0, 1.0]
		for side: float in sides:
			if WallMaker.reaches(patient, j, w.angles_at(w.at + StuckWall.GIVE_SHOW, side * far)):
				w.line = side * far
				w.line_from = w.line
				return true
	return false


## how high the far end of a joint's limb would be with the joint at these angles (world)
static func _end_height(j: Joint, angles: Array[float]) -> float:
	var turn: Array[float] = []
	for d in angles.size():
		turn.append(angles[d] - j.a[d])
	return (j.pivot_w + WallMaker.turn_along(j, turn, 1.0) * (j.end_w - j.pivot_w)).y


## the dislocation you're working, as [joint, wall] ([] if you aren't)
func work() -> Array:
	var held := _t.held_work()
	return held if not held.is_empty() and (held[1] as StuckWall).out else []


## your hands are on a dislocated joint
func active() -> bool:
	return not work().is_empty()


## how far off the line the joint is, for the meter's needle (-1..1, 0 on the line)
func needle() -> float:
	var held := work()
	return clampf(_off(held[0], held[1]) / NEEDLE_FULL, -1.0, 1.0) if not held.is_empty() else 0.0


## the worked joint sits in line with its socket
func lined_up() -> bool:
	var held := work()
	return not held.is_empty() and absf(_off(held[0], held[1])) <= LINE_WIDTH


## call every frame, after the pressing rules
func update(dt: float) -> void:
	for key: String in _t.problems():
		for w: StuckWall in _t.patient.get_joint(key).walls:
			if w.out and not w.done:
				w.reflexes_passed = _t.profile.need_reflexes     # (no reflex is owed)
				w.ready_time = maxf(w.ready_time, READY_FOR)
				w.ready = false                                  # (and it's never ready for a flick)
	var held := work()
	if held.is_empty():
		_kept = -1.0
		return
	var j: Joint = held[0]
	var w: StuckWall = held[1]
	if _kept < 0.0:
		_kept = w.give
	j.clamp_target()                                 # (sliding it about to find the line never takes it past its range)
	if not lined_up():                               # off the line the muscles don't tire: they recover
		w.give = minf(w.give, maxf(0.0, _kept - OFF_LINE_LOSES * dt))
	_kept = w.give
	if w.primed:
		_swing(j, w, dt)


## the muscles have let go: the line swings home while you stay on it, pulling
func _swing(j: Joint, w: StuckWall, dt: float) -> void:
	if absf(_off(j, w)) > GRABS_AT:                  # rushed ahead of it (or let it drift): they grab again
		w.primed = false
		w.ready_left = -1.0
		w.give = GRAB_KEEPS
		_kept = w.give
		_t.tension = minf(1.0, _t.tension + GRAB_TENSES)
		Sfx.play("strain")
		_t.setback(false)
		return
	if not (lined_up() and j.at_wall and _pulling(j, w)):
		return
	w.swing = minf(1.0, w.swing + dt / SWING_TIME)
	w.line = _line_at(w, w.swing)
	if w.swing >= 1.0:
		_kept = -1.0
		_t.crack_held_wall(j.key)                    # the swing is done: it slides home


## where the line lies this far along the swing home (0..1): the straight path back to where the
## limb lay, with a wander to either side that dies away as it gets there
static func _line_at(w: StuckWall, along: float) -> float:
	return lerpf(w.line_from, HOME, along) + WANDER * sin(along * TAU * WANDERS) * (1.0 - along)


## how far along the swing home is (0..1; 0 until the muscles let go)
func swing_done() -> float:
	var held := work()
	return (held[1] as StuckWall).swing if not held.is_empty() and (held[1] as StuckWall).primed else 0.0


## your pull is in the gold band: enough to count, and not too rough
func _pulling(j: Joint, w: StuckWall) -> bool:
	var pin := StuckRules.pin_holds(_t.hands.pin_hold(j.key))
	return _t.press >= StuckRules.give_press(w, _t.profile, _t.tension, pin) and _t.press <= StuckRules.rough_press(w, _t.profile)


## a flick of the mouse on a dislocated joint: it doesn't go back that way
func slash(j: Joint, w: StuckWall) -> void:
	if _t.game_time - _warned_at < WARN_GAP:
		return
	_warned_at = _t.game_time
	_t.tension = minf(1.0, _t.tension + FLICK_TENSES)
	_t.refuse()



## how far the joint is from its line (radians, signed)
static func _off(j: Joint, w: StuckWall) -> float:
	return w.across(j.a) - w.line
