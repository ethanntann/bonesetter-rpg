class_name BodyWeightThrust
extends RefCounted
## Feature: the body-weight thrust. Hands apart, you lever a limb; hands stacked on one spot, you
## lean on it. Set a hand anywhere on the body (right-click: a pin), then take hold of that same
## spot (left-click): one hand over the other, and now the mouse moves nothing. Holding Space
## leans your weight in, and a flick of the mouse straight up or straight down drops it through
## your hands (either way: it's one push, into the body). A flick to the side isn't a thrust, and
## does nothing.
## A problem is put right one way only, the way it's done on a real table. The joints in
## GameData.THRUST_JOINTS are only ever thrust: the mid-back, the lower back and the pelvis, face down,
## pressed from behind. Every other joint is only ever levered and shifted: the neck (turned, on their back),
## the lower back's twist (rolled, on their side), and every limb. So what a thrust does depends on
## what's under your hands:
## - the mid-back, lower back or pelvis, face down, stuck: your weight presses it against its stop, and in the gold band
##   it gives. It has no reflex. Its answer is the breath: they keep breathing under your hands,
##   and it only goes on the way out. Flick as they breathe out and it shifts; flick on a breath
##   in and they were braced: it springs back and they tense.
## - anywhere else: leaning does no harm (it springs under you, which is how you feel that a spot
##   is free), but a thrust there is the wrong thing and hurts the joint under your hands. On the
##   head, the neck or the belly it's worse than wrong.
## A hand on the back, face down, goes straight to that joint's spot on the spine (the upper half
## is the mid-back, below it the lower back, and at its base the pelvis). But it takes both hands: set one
## there first (right-click), then take hold of that same spot. A left-click alone always takes
## hold to lever, the back included (it turns the waist): it never starts a lean.
## How it looks: you lean right over them (Player.lean_over), dipping as your weight goes on; their
## chest presses flat under your hands (PatientLooks.weight) and drops with the thrust.

const CREAKS_AT := 0.12                  # leaning this hard, the body creaks under your weight
const SPRINGS_AT := 0.2                  # leaning this hard on a free spot, you can tell it's free
const READY_FOR := 2.5                   # ready, it waits at least this long (seconds): a whole breath
const LATE := 0.12                       # a flick this soon after the breath out ended still counts (seconds)
const BRACED_KEEPS := 0.4                # a thrust on a breath in: the joint keeps this much of what it gave...
const BRACED_TENSES := 0.2               # ...and they tense this much
const BRACED_PUSH := 0.6                 # a thrust that doesn't shift anything drives your hands down this much of a full one
const DROP := 0.9                        # a thrust drops this much extra weight through your hands...
const DROP_FADES := 5.0                  # ...gone this fast (per second)
const UPRIGHT := 0.6                     # a flick counts as a thrust if this much of it goes up or down the screen (1 = straight)
const WARN_GAP := 1.2                    # a thrust in the wrong place hurts at most this often (seconds)
const BELLY := 0.45                      # lying on their back, the trunk below this far up it (0 hips .. 1 neck) is the belly
const ON_BACK := 2                       # Patient.pose_index() when they lie on their back
## where a thrust must never go: body part -> the joint it hurts
const NEVER := {"head": "neck"}
const BELLY_HURTS := "bend"

var _t: Treatment
var _out_at := -9.0                      # (game time) when they were last breathing out
var _drop := 0.0                         # the extra weight of a thrust just made (fading)
var _said_at := -9.0


func _init(treatment: Treatment) -> void:
	_t = treatment


func reset() -> void:
	_out_at = -9.0
	_drop = 0.0
	_said_at = -9.0
	_show(false)


## your hands are stacked on a spot: you're leaning, not levering
func active() -> bool:
	return _t.hands.leaning()


## both hands are on the spot: you're over them, in position to lean and thrust. (One hand resting
## on the back, as a plain left-click on it leaves you, is not: you stand as you were)
func set_up() -> bool:
	return active() and _t.hands.stacked()


## this joint is being worked by leaning on it right now (so: no reflex, and they keep breathing)
func working(key: String) -> bool:
	return active() and _t.hands.main_joint() == key and key in GameData.THRUST_JOINTS


## they're breathing out (or only just were): the moment a thrust goes through
func on_out_breath() -> bool:
	return _t.game_time - _out_at <= LATE


## the stuck spot under your stacked hands that a thrust puts right, as [joint, wall] ([] if
## there's none: nothing stuck there, or a joint that's levered, not thrust)
func work() -> Array:
	var key: String = _t.hands.main_joint()
	if not active() or not key in GameData.THRUST_JOINTS or not GameData.pose_ok(key, _t.patient.pose_index()):
		return []                                    # (and only from behind: face up, hands on the trunk are on the chest or belly, not the spine)
	return _t.held_work()


## the joint a thrust here would hurt ("" if it's a safe place for one)
func danger() -> String:
	if not active():
		return ""
	var part: String = _t.hands.held_part()
	if NEVER.has(part):
		return NEVER[part]
	var on_belly: bool = part == "torso" and _t.patient.pose_index() == ON_BACK and _t.patient.along_part(part, _t.hands.grip_point()) < BELLY
	return BELLY_HURTS if on_belly else ""


## call every frame, after the pressing rules: the joint under your hands is pressed where it lies,
## owes no reflex, and only shows ready on the breath out
func update(dt: float) -> void:
	_drop = maxf(0.0, _drop - DROP_FADES * dt)
	_show(set_up())
	for j: Joint in _t.patient.order:
		j.leaned_on = false
	var held := work()
	if held.is_empty() and set_up() and _t.press > CREAKS_AT and _t.cooled("strain", 0.16 + 0.25 * (1.0 - _t.press)):
		Sfx.play("creak", linear_to_db(clampf(_t.press, 0.2, 1.0)) + 6.0)    # (a spot with nothing to give still creaks under your weight)
	if held.is_empty() or danger() != "":
		return
	if _t.breathing.breathing_out():
		_out_at = _t.game_time
	var w: StuckWall = held[1]
	(held[0] as Joint).leaned_on = true
	w.reflexes_passed = _t.profile.need_reflexes     # (the breath is its answer: no reflex is owed)
	w.ready_time = maxf(w.ready_time, READY_FOR)
	if w.ready and not on_out_breath():
		w.ready = false


## a flick of the mouse while your hands are stacked (dir: the way it went on screen, y down):
## a thrust, if it went up or down
func slash(dir: Vector2) -> void:
	var hurts := danger()
	var held := work()
	var said := _t.game_time - _said_at > WARN_GAP
	if not set_up():                                 # one hand resting there: no thrust to make
		return
	if absf(dir.y) < UPRIGHT:                        # sideways: not a thrust
		if not held.is_empty() and (held[1] as StuckWall).primed:
			_t.refuse()
		return
	if hurts != "" or held.is_empty():               # somewhere a thrust must never go, or where there's nothing for one to put right
		_push()
		if said:
			_said_at = _t.game_time
			_t.hurt_by(GameData.line("thrust_bad" if hurts != "" else "thrust_wrong"), hurts if hurts != "" else _t.hands.main_joint())
		return
	var j: Joint = held[0]
	var w: StuckWall = held[1]
	if not w.primed:
		_t.refuse()
		return
	_drop = DROP
	if on_out_breath():
		_t.crack_held_wall(j.key)                    # (your hands drive down in the shift itself)
		return
	_t.hands.fling(Vector2.DOWN, BRACED_PUSH)
	w.tighten(BRACED_KEEPS)
	_t.tension = minf(1.0, _t.tension + BRACED_TENSES)
	_t.jerk = maxf(_t.jerk, 0.6)
	Sfx.play("strain")
	_t.setback(true)                                 # (it locked up tighter: on the arc and the meter, no words)
	_t.say(GameData.line("thrust_braced"), true)


## a thrust with nothing to shift: your hands still drive down, and the body takes it
func _push() -> void:
	_drop = DROP
	_t.hands.fling(Vector2.DOWN, BRACED_PUSH)


## how it looks: you lean over the spot with your weight on it, and their chest presses flat
func _show(on: bool) -> void:
	var weight := (_t.press + _drop) if on else _drop
	_t.patient.looks.weight = clampf(weight, 0.0, 1.5) if not on or _t.hands.held_part() == "torso" else 0.0
	_t.player.lean_over = _t.hands.grip_point() if on else null
	_t.player.lean_sink = weight
