class_name FlickDetector
extends RefCounted
## Watches the mouse while you hold a limb. It learns how fast you usually move, then spots a
## slash: a burst well above your own usual speed. Measuring against you (not a fixed number)
## means it works the same whatever your mouse sensitivity or DPI.

const LEARN_MOVES := 20              # moves used to learn your usual speed
const WINDOW_MS := 60                # speed is measured over this much time
const LOG_MS := 500                  # how much history is kept
const FLICK_GAP_MS := 350            # at most one flick this often

var _usual := 0.0                    # your usual speed (px/s)
var _learned := 0
var _last_flick := 0
var _last_move := 0
var _log: Array = []                 # [time ms, pixels, movement]
var _last_tick := 0                  # when the last frame was (ms; the moves since are this frame's)


## a mouse move while holding; true if it was a slash. easy: a smaller burst counts (the joint is
## ready to crack)
func feed(rel: Vector2, now: int, easy: bool) -> bool:
	_last_move = now
	_log.append([now, rel.length(), rel])
	var sp := _speed_over(WINDOW_MS, now)
	if _learned < LEARN_MOVES:
		if sp > 0.0:
			_usual = (_usual * _learned + sp) / (_learned + 1)
			_learned += 1
		return false
	if sp > (2.2 if easy else 3.2) * _usual and now - _last_flick > FLICK_GAP_MS:
		_last_flick = now
		return true
	if sp > 0.0 and sp < 3.0 * _usual and not easy:
		_usual += (sp - _usual) * 0.03                 # keep learning from ordinary moves
	return false


## call every frame: old moves are forgotten
func tick(_rdt: float, now: int) -> void:
	_last_tick = now
	while not _log.is_empty() and now - _log[0][0] > LOG_MS:
		_log.pop_front()


## your average hand speed over the last half second (px/s)
func average_speed() -> float:
	var sum := 0.0
	for q in _log:
		sum += q[1]
	return sum / (LOG_MS / 1000.0)


## which way the hand was moving just now (on screen, unit; ZERO if still): the way a slash went
func direction() -> Vector2:
	var sum := Vector2.ZERO
	for q in _log:
		if _last_move - q[0] < WINDOW_MS:
			sum += q[2]
	return sum.normalized()


## the pixels moved over the last `ms`, or over this whole frame if it was longer: after a slow frame
## all of its motion arrives at once, and it was made over the frame, not in an instant (else a
## stutter reads as a rush, or a slash)
func _speed_over(ms: int, now: int) -> float:
	var span := clampi(now - _last_tick, ms, LOG_MS) if _last_tick > 0 else ms
	var sum := 0.0
	for q in _log:
		if now - q[0] < span:
			sum += q[1]
	return sum / (span / 1000.0)
