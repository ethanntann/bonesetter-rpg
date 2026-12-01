class_name Handling
extends RefCounted
## Feature: how you handle them. Moving the limb you hold too fast tenses the patient (LimbSpeed:
## the limb's own speed, not your mouse's); calm handling lets them relax. Wrench it and it's a
## hurt. Fully tense, they flinch away: they pull free of both your hands and it costs merit.
## A limb that jumps by their doing (a reflex, a jolt, a shift's fling) isn't counted against you:
## only movement your hand made lately is.

const YANK_HURT := 3.5                   # a limb wrenched this fast (m/s) is hurt, wherever in its range it is
const CALM_LIMB := 2.0                   # a limb moved this fast (m/s) is as much as a patient of ordinary nerves takes calmly
const THEIR_TWITCH := 0.15               # a jolt of theirs this strong (Treatment.jerk) moves the limb by their doing, not yours
const THEIR_JERK := 0.8                  # after a reflex or jolt, the limb's speed isn't yours for this long (seconds): it's still swinging
const MOVED_LATELY_MS := 350             # your hand counts as moving for this long after the mouse last moved it
const TENSES := 1.8                      # how strongly rushing tenses them (x their own calm_speed and tense_rate)
const EASES_HELD := 0.06                 # tension eases this fast while you hold a limb calmly (per second)...
const EASES_FREE := 0.14                 # ...and this fast with your hands off
const SAYS_SO_AT := 0.45                 # rushed and this tense, they say so...
const SAYS_SO_GAP := 3.0                 # ...at most this often (seconds)
const PAIN_GAP := 1.0                    # hurts come at most this often (seconds)
const AFTER_FLINCH := 0.6                # how tense they stay right after flinching away
const FLINCH_JERK := 1.2                 # how hard a flinch jolts the body

var _t: Treatment
var _limb := LimbSpeed.new()             # how fast the limb you hold is moving
var _theirs_until := -9.0                # (game time) until then the limb moves by their doing, not yours
var _hand_moved_at := -100000            # (ms) when your hand last moved


func _init(treatment: Treatment) -> void:
	_t = treatment


func reset() -> void:
	_limb.reset()
	_theirs_until = -9.0
	_hand_moved_at = -100000


## your hand just moved (the mouse, while holding a limb)
func hand_moved() -> void:
	_hand_moved_at = Clock.msec()


## how fast the limb you hold is moving by your doing (m/s, the recent peak)
func limb_speed() -> float:
	return _limb.speed


## call every frame
func update(dt: float) -> void:
	if _t.phase != Treatment.Phase.PLAY:
		_limb.reset()
		return
	if _t.reflex != null or _t.jerk > THEIR_TWITCH:
		_theirs_until = _t.game_time + THEIR_JERK
	var holding := _t.hands.is_holding()
	var moved_lately := Clock.msec() - _hand_moved_at < MOVED_LATELY_MS     # (held still, a limb that jumps in your hand is their own twitch)
	var by_you := holding and moved_lately and _t.game_time > _theirs_until and not _t.cine.is_playing()
	_limb.update(_t.hands.grip_point() if by_you else null, dt)
	if by_you and _limb.speed > YANK_HURT and _t.cooled("pain", PAIN_GAP):
		_limb.reset()
		_t.hurt_by(GameData.line("yank"), _t.hands.main_joint())
	var calm := LimbSpeed.calm_limit(_t.profile.calm_speed, CALM_LIMB)
	if holding and _limb.speed > calm:
		_t.tension += (_limb.speed / calm - 1.0) * _t.profile.calm_speed * _t.profile.tense_rate * TENSES * dt
		if _t.tension > SAYS_SO_AT and _t.cooled("talk", SAYS_SO_GAP):
			_t.say(GameData.line("rushed"), true)
	else:
		_t.tension -= (EASES_HELD if holding else EASES_FREE) * dt
	_t.tension = clampf(_t.tension, 0.0, 1.0)
	if _t.tension >= 1.0 and holding:
		_flinch()


## fully tense: they pull away from you
func _flinch() -> void:
	var work := _t.held_work()
	_t.hurt_joint(work[0].key if not work.is_empty() else _t.hands.main_joint())
	_t.hands.let_go()
	_t.hands.unpin()
	_t.flinches += 1
	_t.score -= GameData.FLINCH_COST
	_t.tension = AFTER_FLINCH
	_t.jerk = FLINCH_JERK
	Sfx.play("grunt")
	_t.say(GameData.line("flinch"), true)
