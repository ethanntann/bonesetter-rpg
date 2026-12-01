class_name PullReflex
extends Reflex
## Tug of war: they tug the limb away during the windup, then pull against you. Mash Space to drag
## the bar from the bottom to the top before time runs out, against them pulling it back. Fast is perfect.

const TAP_PULL := 0.16                   # each tap drags the bar this far: about five taps a second wins the easiest patient, six and a half
                                         # the hardest (taps_needed). At 0.11 it took seven and a half to nine, more than most hands can do

const TENSE_STRONGER := 0.25            # fully tense, they pull back this much harder (more and the hardest patient needs more taps than a hand can give)

const LEARN_WEAKER := 0.6               # learning it (the lessons, or the first time you meet it): they pull back only this hard...
const LEARN_LONGER := 1.35              # ...and you have this much longer

var tug := 0.0


func _setup() -> void:
	window_end = CUE + _time()


## how many taps a second it takes to win against this patient, tapping evenly for the whole time
static func taps_needed(p: PatientProfile, tense_now := 0.0) -> float:
	return (1.0 + p.tug_drain * (1.0 + TENSE_STRONGER * tense_now) * p.tug_time) / TAP_PULL / p.tug_time


## they tug the limb back from the wall in pulses as the windup builds
func _wind(dt: float) -> void:
	if sin(host.game_time * 9.0) > 0.5:
		_yank(-1.6 * (t / CUE) * dt)


func _on_cue() -> void:
	Sfx.play("strain")
	host.jerk = 0.8
	_yank(-1.5)


func _run(dt: float, taps: int, _flicked: bool) -> void:
	if not cued:
		return
	tug = clampf(tug - profile.tug_drain * (1.0 + TENSE_STRONGER * tense) * (LEARN_WEAKER if learn else 1.0) * dt + TAP_PULL * taps, 0.0, 1.0)
	host.jerk = maxf(host.jerk, 0.2)
	var elapsed := t - CUE
	if tug >= 1.0:
		_win(0 if elapsed <= _time() * 0.6 else 1)
	elif elapsed > _time():
		_lose("Too slow")


## how long you have to win it
func _time() -> float:
	return profile.tug_time * (LEARN_LONGER if learn else 1.0)


func _yank(amount: float) -> void:
	var j: Joint = host.joint(key)
	var w := j.open_wall()
	if w:
		j.push(w.dir, amount)



func _zone() -> Array:
	return [0.93, 1.0] if cued else [0.0, 1.0]


func _call(hot: bool) -> String:
	return "MASH" if hot else ""


func _fill_bar(data: Dictionary, press: float) -> void:
	var x := tug if cued else press
	data.fill = x
	data.fill_ok = x >= data.zone[0] and x <= data.zone[1]
