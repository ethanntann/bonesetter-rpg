class_name NeighbourTugs
extends RefCounted
## Feature: tugs. Moving a joint briskly tugs its stuck neighbours (GameData.NEIGHBOURS): the stuck
## one flinches deeper into its guard (a stuck shoulder jerks up when you swing the neck), a twitch
## sounds, the skin over the stuck one flushes for a moment (Inflammation shows it, felt yet or not)
## and the patient says it pulls there, not where your hands are. An honest clue to where the problem is.

const SPEED := 1.2                       # a held joint turning this fast (rad/s) tugs its stuck neighbours
const EVERY := 1.6                       # seconds between tugs of the same joint
const FLUSH_FADE := 0.5                  # the tugged joint's skin flush fades this fast (per second: 2 s)

var _t: Treatment
var _cool := {}                          # stuck joint key -> seconds until it can be tugged again
var _flush := {}                         # stuck joint key -> its skin flushing after a tug (1 .. 0, fading)


func _init(treatment: Treatment) -> void:
	_t = treatment


func reset() -> void:
	_cool.clear()
	_flush.clear()


func update(dt: float) -> void:
	for k in _cool:
		_cool[k] -= dt
	for k in _flush:
		_flush[k] = maxf(0.0, float(_flush[k]) - dt * FLUSH_FADE)
	var moved := _t.hands.main_joint()
	var mj := _t.patient.get_joint(moved)
	if mj == null:
		return
	var speed := 0.0
	for v in mj.v:
		speed = maxf(speed, absf(v))
	if speed < SPEED:
		return
	for key in _t.problems_left():
		if not GameData.tugs(moved, key) or _cool.get(key, 0.0) > 0.0:
			continue
		_cool[key] = EVERY
		_t.patient.posture.flinch(key, clampf(speed / (SPEED * 2.0), 0.6, 1.4))
		Sfx.play("twitch")
		_flush[key] = 1.0
		var words := GameData.tug_line(GameData.region(key))
		_t.say(words, true)
		_t.ui.note("\"%s\"" % words)


## how strongly this joint's skin flushes from a tug just now (1 .. 0)
func flush(key: String) -> float:
	return float(_flush.get(key, 0.0))


## this stuck joint was tugged lately (it can't be again for a moment)
func tugged_lately(key: String) -> bool:
	return float(_cool.get(key, 0.0)) > 0.0
