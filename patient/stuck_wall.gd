class_name StuckWall
extends RefCounted
## A stuck spot in a joint. Moving the joint along `dir` (one number per axis) is free until `at`,
## then it stops dead. Pressing adds `give`, which lets it go a little further; once it has given
## enough and a reflex is passed it is `primed`, and a slash cracks it. It takes `left` more cracks.

const GIVE_SHOW := 0.14              # radians a wall visibly gives at full give
const TENSE_SOONER := 0.22           # a fully tense body stops this much sooner (radians)
const FAIL_TIGHTER := 0.07           # each fumbled reflex brings the stop this much closer...
const MOST_TIGHTER := 0.21           # ...up to this much in all, per crack
const NEAR := 0.01                   # the joint is on its stop within this of it (radians)...
const NEAR_OUT := 0.06               # ...or this, for a dislocation: you slide it about on the stop, so it wavers
const NEAR_HELD := 0.1                # ...and once your hand has it there, until it's this far off it: a limb hangs and sways a little on your hand, and that isn't coming off its stop
const NEAR_SAG := 0.045               # ...and as your hand brings it there: it trails your hand by its weight (an elbow the most)
const MIN_AT := 0.15                 # the stop never comes closer than this: the joint must still move

var dir: Array[float] = []
var at := 0.0                        # where it stops (radians along dir)
var at_start := 0.0                  # where it stopped when this crack began (fumbled reflexes tighten it from here)
var how := ""                        # how the patient describes it ("swinging it out")
var left := 1                        # cracks still to go
var total := 1                       # cracks it took in all
var done := false                    # fully cracked
var out := false                     # a dislocation: the joint is out of its socket (worked by Reduction, not cracked)
var line := 0.0                      # ...and where across `dir` it lines up with its socket (radians: see across)
var line_from := 0.0                 # ...where that line lay to begin with (it moves as the joint is swung home)
var swing := 0.0                     # ...and how far along the swing home it is (0..1)

var give := 0.0                      # 0..1 how much it has given to your pressing
var steady := 0.0                    # how long you've held it in the band, everything right, with a reflex due
                                     # (seconds: enough, and it lets go without one: Treatment.earning_spare)
var spoiled := false                 # pressed into the red this shift: it won't let go without a reflex now
var shove := 0.0                     # how far lately your hand has aimed on past it while held against it
                                     # (radians of aim, fading: Patient): shoving at something that has stopped
var soft := 0.0                      # how far past it your hand can drag the joint right now (radians): the
                                     # window where dragging hurts (Treatment sets it; none while you press)
var strain := 0.0                    # how hard you are pressing into it right now (after the pin)
var stiff := 1.0                     # how much harder than usual it is to make give (x the patient's threshold)
var ready_time := 2.0                # once primed, seconds you have to slash before it tenses up again
var ready_left := -1.0               # seconds left to slash (-1 = not primed)
var close := 0.0                     # 0..1 how near the joint is to it
var contact := false                 # your hand is on it (sticky until you clearly pull away)
var against := false                 # the held limb is up against it (for the moment it hits)
var primed := false                  # given enough and reflex passed: ready for the slash
var ready := false                   # primed (or open) and touched right now
var reflexes_passed := 0
var creak_step := 0                  # give in fifths, for creaks as it gives
var off_time := 0.0                  # time a primed wall has been let go of


func _init(direction: Array[float], stop_at: float, cracks: int, description: String) -> void:
	dir = direction
	at = stop_at
	at_start = stop_at
	left = cracks
	total = cracks
	how = description


## how far joint angles reach along this wall's direction
func along(angles: Array[float]) -> float:
	var t := 0.0
	for d in dir.size():
		t += angles[d] * dir[d]
	return t


## how far joint angles sit to the side of this wall's direction (a two-axis joint; 0 for others)
func across(angles: Array[float]) -> float:
	return angles[1] * dir[0] - angles[0] * dir[1] if dir.size() == 2 else 0.0


## the joint angles `far` along this wall's direction and `side` across it
func angles_at(far: float, side: float) -> Array[float]:
	var out_angles: Array[float] = []
	for d in dir.size():
		out_angles.append(dir[d] * far)
	if dir.size() == 2:
		out_angles[0] -= dir[1] * side
		out_angles[1] += dir[0] * side
	return out_angles


## how near its stop the joint counts as on it (radians)
func near() -> float:
	return NEAR_OUT if out else (NEAR if not contact else (NEAR_HELD if against else NEAR_SAG))


## where it stops right now: a tense body stops sooner
func at_now(tension: float) -> float:
	return minf(at, maxf(MIN_AT, at - tension * TENSE_SOONER))


## the furthest the joint may go: the wall plus however much it has given
func limit(tension: float) -> float:
	return at_now(tension) + give * GIVE_SHOW


## one crack done but more to go: it frees a little range and must be worked again. room_end: the
## furthest the stop may move (short of the joint's natural end), shared among the cracks still to go
func crack_once(room_end: float) -> void:
	left -= 1
	primed = false
	ready_left = -1.0
	give = 0.0
	reflexes_passed = 0
	steady = 0.0
	spoiled = false
	creak_step = 0
	at = maxf(at, minf(at + randf_range(0.1, 0.2), at + (room_end - at) / maxf(1.0, left)))
	at_start = at


## a fumbled reflex: it gives back most of what it gave and locks up a little tighter (the stop
## comes closer)
func tighten(keep: float) -> void:
	give = maxf(0.0, give * keep)
	primed = false
	ready_left = -1.0
	at = minf(at, maxf(maxf(at_start - MOST_TIGHTER, MIN_AT), at - FAIL_TIGHTER))
