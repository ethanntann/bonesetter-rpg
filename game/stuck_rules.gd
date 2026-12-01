class_name StuckRules
extends RefCounted
## The rules of pressing a stuck joint, every frame.
## Holding a limb against its wall and pressing (Space) strains it. A pin that holds (within reach of
## a best spot: FULL_PIN) turns that strain into `give`. One that doesn't turns none of it: the body
## just slides along the table, the joint gives nothing, and no reflex comes. There's no half-held. Once it has given enough
## and a reflex has been passed, the wall is primed for the slash. Pressing too hard is too rough.
## The treatment reacts to the signals; the results of the last frame are in the fields below.

signal found(key: String)                ## your hand felt a stuck spot for the first time
signal hit_wall(key: String)             ## the held limb just ran into its stop
signal gave_way                          ## the joint gave a little (a creak)
signal rough_warning                     ## pressing too hard: first warning
signal rough_hurt                        ## pressing too hard for too long
signal tensed_again(key: String)         ## primed, but you didn't slash in time: it tensed back up

const PUSH := 0.6                        # strain from full pressure
const FULL_PIN := 0.65                   # a pin this good (Patient.hold_quality) holds; any worse and it doesn't hold at all
const LEAK_SPEED := 0.35                 # how fast leaked force slides the body (m/s)
const GIVE_RATE := 0.6                   # how fast give builds once you strain past GIVE_AT (not opened by a reflex)
const GIVE_AT := 0.55                    # strain (as a share of the threshold) at which a joint starts to give
const RETENSE_GIVE := 0.5                # what's left of the give when a primed joint tenses back up
const PRIMED_GIVE := 0.85                # give needed (with the reflex passed) to be ready
const CAP_BEFORE_REFLEX := 0.6           # give can't pass this until the reflex is passed

var strain_max := 0.0                    # hardest strain on any wall (1 = enough to give)
var wall_close := 0.0                    # how near the held joint is to its wall (0..1)
var leaking := false                     # your force is sliding the body
var slipping := false                    # ...even though you have a pin (a poor one)
var rough_now := false
var last_ready_time := -9.0
var last_rough_time := -9.0              # (game time) you last pressed into the red: the body braces a while after

var _patient: Patient
var _hands: Hands
var _rough_time := 0.0
var _rough_warned := false
var _now := 0.0


func _init(patient: Patient, hands: Hands) -> void:
	_patient = patient
	_hands = hands


func update(records: Dictionary, p: PatientProfile, press: float, tension: float, reflex_key: String,
		open_key: String, now: float, dt: float) -> void:
	_now = now
	strain_max = 0.0
	wall_close = 0.0
	leaking = false
	slipping = false
	rough_now = false
	for key in records:
		var j := _patient.get_joint(key)
		for w in j.walls:
			if w.done:
				continue
			var near := j.leaned_on or w.along(j.a) > w.at_now(tension) - w.near()    # (leaned on: pressed against its stop where it lies)
			if j.grab:
				wall_close = maxf(wall_close, 1.0 if j.leaned_on else clampf(w.along(j.a) / w.at_now(tension), 0, 1))
			var hit := j.grab and near
			if hit and not w.against:
				w.against = true
				hit_wall.emit(key)
			elif not j.grab or (not j.leaned_on and w.along(j.a) < w.at_now(tension) - StuckWall.NEAR_HELD):
				w.against = false                      # clearly pulled away: the next touch is a new hit
			if hit:
				_press(records[key], j, w, p, press, tension, reflex_key == key, open_key == key, now, dt)
			else:
				_ease_off(w, dt)


## while your hand stays calm, the "too rough" warning is forgotten
func relax(average_hand_speed: float, p: PatientProfile, dt: float) -> void:
	if rough_now:
		return
	_rough_time = maxf(0.0, _rough_time - dt * 0.7)
	if average_hand_speed < p.rough_speed * 0.4 and _rough_time == 0.0:
		_rough_warned = false


func _press(rec: JointRecord, j: Joint, w: StuckWall, p: PatientProfile, press: float, tension: float,
		in_reflex: bool, open: bool, now: float, dt: float) -> void:
	var touching := w.contact
	var push := press * PUSH if touching else 0.0
	if touching:
		_touch(rec, j.key)
	var hold := _hands.pin_hold(j.key)
	var leak := 1.0 - pin_holds(hold)
	w.strain = push * (1.0 - leak)
	if not _position_ok(j.key):                      # (it can't give the way they lie: RollGuide has them lead you to turn them)
		w.strain = 0.0
	if push * leak > 0.03:
		leaking = true
		slipping = slipping or hold > 0.15
		_patient.slide_body(_patient.push_dir(j, w), LEAK_SPEED * push * leak / (p.size * p.size), dt)
	var sr := w.strain / (p.threshold * w.stiff * (1.0 + tension))
	strain_max = maxf(strain_max, sr)
	if not in_reflex:
		_build_give(w, sr, open, p, dt)
	if touching:
		_check_rough(press, w, p, dt)
	_creak(w)
	w.give = minf(w.give, 1.0)
	w.off_time = 0.0
	if w.give >= PRIMED_GIVE and w.reflexes_passed >= p.need_reflexes and not w.primed:
		w.primed = true
		w.ready_left = w.ready_time
	if w.primed:
		w.ready_left -= dt
		if w.ready_left <= 0.0:                    # you waited too long: it tenses back up
			w.primed = false
			w.ready_left = -1.0
			w.give = RETENSE_GIVE
			tensed_again.emit(j.key)
	if w.primed:
		w.give = maxf(w.give, PRIMED_GIVE)
	w.ready = touching and (w.primed or (open and w.give >= 0.4))
	if w.ready:
		last_ready_time = now


func _touch(rec: JointRecord, key: String) -> void:
	if not rec.touched:
		rec.touched = true
		rec.found = true
		found.emit(key)


func _position_ok(key: String) -> bool:
	return GameData.pose_ok(key, _patient.pose_index())


## strain past the threshold builds give (fast while the joint is open after a reflex); without
## enough strain it fades. It can't pass CAP_BEFORE_REFLEX until the body has been answered.
func _build_give(w: StuckWall, sr: float, open: bool, p: PatientProfile, dt: float) -> void:
	var rate := 0.0
	if sr > (0.3 if open else GIVE_AT):
		rate = (2.6 if open else GIVE_RATE) * minf(maxf(sr, 0.8 if open else 0.0), 1.6)
	elif not open:
		rate = -1.2
	w.give = maxf(0.0, w.give + rate * dt)
	if w.reflexes_passed < p.need_reflexes and not open:
		w.give = minf(w.give, CAP_BEFORE_REFLEX)


## does a pin this good hold? 1 if it does, 0 if not (what give_press takes as `pin`)
static func pin_holds(hold: float) -> float:
	return 1.0 if hold >= FULL_PIN else 0.0


## the Space pressure at which wall w starts to give: higher for a tight spot, a tense patient, and a
## poor pin (pin: how well it holds, 0..1 of FULL_PIN); above 1 it can't be pressed enough
static func give_press(w: StuckWall, p: PatientProfile, tension: float, pin: float) -> float:
	return GIVE_AT * p.threshold * w.stiff * (1.0 + tension) / (PUSH * maxf(pin, 0.01))


## the Space pressure past which pressing wall w is too rough: a band (the patient's) above where it
## gives with a good pin and a calm patient, and never past their hard limit. Tension and a poor pin
## raise what it takes to give but not this, so they squeeze the band.
static func rough_press(w: StuckWall, p: PatientProfile) -> float:
	return minf(p.hard, give_press(w, p, 0.0, 1.0) + p.band)


func _check_rough(press: float, w: StuckWall, p: PatientProfile, dt: float) -> void:
	if press <= rough_press(w, p):
		return
	rough_now = true
	last_rough_time = _now
	_rough_time += dt
	if not _rough_warned:
		_rough_warned = true
		rough_warning.emit()
	elif _rough_time > 0.5:
		_rough_time = 0.0
		rough_hurt.emit()


func _creak(w: StuckWall) -> void:
	var step := int(w.give * 5.0)
	if step > w.creak_step:
		gave_way.emit()
	w.creak_step = step


## not pressing: a primed wall stays primed for a moment, otherwise give fades
func _ease_off(w: StuckWall, dt: float) -> void:
	w.ready = false
	w.strain = 0.0
	if w.primed:
		w.off_time += dt
		if w.off_time > 1.0:
			w.primed = false
			w.ready_left = -1.0
	else:
		w.give = maxf(0.0, w.give - 1.5 * dt)
