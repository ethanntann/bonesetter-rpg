class_name Breathing
extends RefCounted
## Feature: the patient breathes. The chest rises and falls, faster when they're tense. As your hand
## (the spot under the crosshair, or the limb you hold) nears a stuck joint the breath turns quick
## and shallow: getting warmer. Pressing a stuck joint against its stop, they hold their breath, and
## let it out with an exhale when you ease off. A breathing reflex adds its own rhythm on top.

const NEAR_FROM := 0.06                  # metres (x body size) from a stuck joint: fully "near"...
const NEAR_TO := 0.32                    # ...fading out by this far
const HELD_IN := 0.85                    # how full the chest stays while they hold their breath

var _t: Treatment
var _phase := 0.0                        # where in the breath cycle they are (radians)
var _held := 0.0                         # 0 breathing .. 1 holding it in
var _near := 0.0                         # 0..1 how close your hand is to a stuck joint


func _init(treatment: Treatment) -> void:
	_t = treatment


func reset() -> void:
	_held = 0.0
	_near = 0.0


## call every frame; `alive` 1 while they live, fading to 0 as they die
func update(dt: float, alive: float) -> void:
	_near = move_toward(_near, _nearness(), dt * 2.0)
	var hold_in := 1.0 if _pressing_sore_spot() else 0.0
	_held = move_toward(_held, hold_in, dt * (4.0 if hold_in > 0.0 else 2.5))
	_phase += dt * (1.4 + 2.6 * _t.tension + 2.8 * _near) * (1.0 - _held)
	var depth := 1.0 - 0.5 * _near               # quick and shallow near a sore spot
	var chest := lerpf((0.5 - 0.5 * cos(_phase)) * depth, HELD_IN, _held)
	var reflex_chest := _t.reflex.chest() if _t.reflex else 0.0
	_t.patient.looks.breath = (chest * 0.7 + reflex_chest * 1.2) * alive


## how close your hand is to the nearest stuck joint (0 far .. 1 on it)
func _nearness() -> float:
	if not _t.playing():
		return 0.0
	var at: Variant = _t.hands.hand_point()
	var size := _t.patient.size
	var best := 0.0
	for key in _t.problems_left():
		var j := _t.patient.get_joint(key)
		if at != null:
			best = maxf(best, 1.0 - smoothstep(NEAR_FROM * size, NEAR_TO * size, (at as Vector3).distance_to(j.pivot_w)))
		if key in _t.hands.held and j.open_wall():
			best = maxf(best, j.open_wall().close * 0.9)
	return best


## you're pressing a stuck joint against its stop
func _pressing_sore_spot() -> bool:
	if _t.phase != Treatment.Phase.PLAY:
		return false
	var work := _t.held_work()
	if work.is_empty() or _t.thrust.working(work[0].key):    # (under a thrust they keep breathing: it goes on the breath out)
		return false
	return work[0].at_wall and (_t.press > 0.15 or _t.rules.strain_max > 0.2)


## they're on the way out of a breath (the chest falling), and not holding it
func breathing_out() -> bool:
	return sin(_phase) < 0.0 and _held < 0.5


## how much they're holding their breath (0 breathing .. 1 holding it in)
func held() -> float:
	return _held
