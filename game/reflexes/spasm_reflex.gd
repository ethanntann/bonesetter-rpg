class_name SpasmReflex
extends Reflex
## Spasm: when it flashes, freeze. No taps, no mouse, but keep holding. Your pressure drains away;
## the moment it's empty the muscle goes slack, and you must slash right then to crack it.

const FREEZE_GRACE := 0.2                # after the cue you have this long to stop
const MOVE_ALLOWED := 40.0               # pixels of mouse movement tolerated while frozen
const SLACK_PRESS := 0.04                # pressure counted as empty
const SLASH_TIME := 0.55                 # how long it stays slack
const PERFECT_SLASH := 0.25
const TENSE_SHORTER := 0.4               # fully tense, it stays slack this much less long
const LEARN_LONGER := 1.6                # learning it (the lessons, or the first time you meet it): it stays slack this much longer

var moved := 0.0                         # mouse movement while you should be frozen
var slack_at := -1.0                     # when it went slack (-1 = not yet)


func _setup() -> void:
	window_end = CUE + 6.0


func _on_cue() -> void:
	host.jerk = 1.3
	Sfx.play("grunt")


func mouse_moved(rel: Vector2) -> void:
	if cued and not done and slack_at < 0.0 and t > CUE + FREEZE_GRACE:
		moved += rel.length()


func _run(dt: float, taps: int, flicked: bool) -> void:
	if not cued:
		return
	if slack_at < 0.0:
		_seize(dt, taps, flicked)
	else:
		_slack(taps, flicked)


## the muscle clenches: pressure drains, the limb trembles, and you must not move
func _seize(dt: float, taps: int, flicked: bool) -> void:
	host.press = maxf(0.0, host.press - host.press * 2.6 * dt)
	host.jerk = maxf(host.jerk, 0.35)
	var j: Joint = host.joint(key)
	for d in j.v.size():
		j.v[d] += randf_range(-1.0, 1.0) * 6.0 * dt
	var frozen := t > CUE + FREEZE_GRACE
	if frozen and taps > 0:
		_lose("Fought it")
	elif frozen and (moved > MOVE_ALLOWED or flicked):
		_lose("Moved")
	elif frozen and host.press < SLACK_PRESS:
		slack_at = t


## slack: slash now
func _slack(taps: int, flicked: bool) -> void:
	var since := t - slack_at
	if flicked:
		_win(0 if since <= PERFECT_SLASH else 1)
		host.crack_held_wall(key)
	elif taps > 0:
		_lose("Pressed")
	elif since > SLASH_TIME * (1.0 - TENSE_SHORTER * tense) * (LEARN_LONGER if learn else 1.0):
		_lose("Too late")


func wants_slash() -> bool:
	return not done and slack_at >= 0.0



func _zone() -> Array:
	if not cued:
		return [0.0, 1.0]
	return [0.0, 0.05]


func _call(hot: bool) -> String:
	if not hot:
		return ""
	return "FLICK" if slack_at >= 0.0 else "FREEZE"
