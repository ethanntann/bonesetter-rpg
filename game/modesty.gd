class_name Modesty
extends RefCounted
## Feature: hands where they shouldn't be. Taking hold of, pinning or leaning on a private area (a
## woman's breasts, or anyone's buttocks) is called out. The first time in a visit they warn you ("Hey!
## Watch your hands."); every time after, they call you what you are ("You pervert!"), it costs merit, and
## they knock your hands away. It tenses them too, but only so far (TENSEST), so never to a flinch or
## a hurt by itself, and these fines never count toward their dying (Treatment._check_death). The areas are tight (not the breastbone, not the upper
## chest you pin for a shoulder, not the hips), and a spot the work on a stuck joint uses (its pin spot,
## the spot you lean on for the spine) never counts, however near those areas it lies.

const COST := 25                         # merit, from the second time on
const WARN_TENSES := 0.2                 # the first time they tense this much...
const CALLED_TENSES := 0.35              # ...and every time after, this much...
const TENSEST := 0.75                    # ...but never past this: fully tense, they'd flinch, and be hurt
const AGAIN_AFTER := 1.0                 # one grab and pin together are one offence: the next counts after this long (seconds)
const LEGIT_NEAR := 0.09                 # within this of a spot the work uses (metres, x body size), a touch is fine
## the zones, by where on a body part a touch lands (along it: 0 its start .. 1 its end; the trunk runs
## hips to neck) and which side of it (front: the way the face looks; back: away from it)
const CHEST := Vector2(0.6, 0.74)        # a woman's chest: the front of the trunk, between these (well below the upper-chest pin, at 0.85)...
const CHEST_OFF_MIDDLE := 0.25           # ...and to one side of the breastbone by at least this (share of the trunk's radius)
const CHEST_FRONT := 0.45                # ...and this far round to the front
const SEAT_TRUNK := 0.04                 # the buttocks: the back of the trunk below this...
const SEAT_THIGH := 0.3                  # ...and the back of the top of the thighs, above this
const SIDE := 0.3                        # a touch counts as front or back this far round the part (share of its radius)

var offences := 0                        # this visit

var _t
var _last := -9.0


func _init(treatment) -> void:
	_t = treatment


func reset() -> void:
	offences = 0
	_last = -9.0


## a hand has just gone on the body at `p` (on `part`): a grab, a pin, or a hand leaned on it
func touched(part: String, p: Vector3) -> void:
	if not _t.playing() or zone(part, p) == "" or _t.game_time - _last < AGAIN_AFTER:
		return
	_last = _t.game_time
	offences += 1
	Sfx.play("gasp")
	_t.tension = maxf(_t.tension, minf(TENSEST, _t.tension + (WARN_TENSES if offences == 1 else CALLED_TENSES)))
	if offences == 1:
		_t.exclaim(GameData.line("grope_warn"), true, 2.4)
		return
	_t.score -= COST
	_t.exclaim(GameData.line("grope"), true, 2.8)
	_t.ui.pop("-%d" % COST, "bad", p, -50.0, true)
	_t.ui.note("Hands where they shouldn't be: -%d" % COST)
	_t.hands.let_go()                                # (they knock your hands away)
	_t.hands.unpin()
	_t.jerk = maxf(_t.jerk, 0.8)


## the merit they've cost you this visit
func fines() -> int:
	return COST * maxi(0, offences - 1)


## the private area a point on a body part is in: "chest", "seat", or "" (none; or a spot the work uses)
func zone(part: String, p: Vector3) -> String:
	var patient: Patient = _t.patient
	if not patient.caps.has(part) or _legit(p):
		return ""
	var c: Dictionary = patient.caps[part]
	var along := patient.along_part(part, p)
	var axis := (c.pa as Vector3).lerp(c.pb, along)
	var facing: Vector3 = patient.body_axes()[2]                 # (the way the face looks)
	var side := (p - axis).dot(facing) / maxf(float(c.r), 0.001)
	var model := patient.character()
	if part == "torso":
		var across := absf((p - axis).dot(patient.body_axes()[0])) / maxf(float(c.r), 0.001)   # (how far to one side of the breastbone)
		if side > CHEST_FRONT and across >= CHEST_OFF_MIDDLE and along >= CHEST.x and along <= CHEST.y and model != null and model.body == "woman":
			return "chest"
		if side < -SIDE and along <= SEAT_TRUNK:
			return "seat"
	if (part == "thigh1" or part == "thigh-1") and side < -SIDE and along <= SEAT_THIGH:
		return "seat"
	return ""


## near a spot the work on this patient uses: a pin spot, or where a hand leans, for a joint that's
## stuck. (Not every joint's: their spots are on whichever side faces up, so on someone lying on their
## back the mid-back's would sit on the chest.)
func _legit(p: Vector3) -> bool:
	var patient: Patient = _t.patient
	var near := LEGIT_NEAR * patient.size
	for key: String in _t.problems():
		for s: Vector3 in patient.pin_spots(key):
			if s.distance_to(p) <= near:
				return true
		if key in GameData.THRUST_SPOT and _t.hands.lean_spot(key).distance_to(p) <= near:
			return true
	return false
