class_name ProtractorTicks
extends RefCounted
## Feature: the protractor clicks. As the joint you move passes each line of its range arc, a small
## woody tick sounds; the long lines (every 30°) tick fuller. Hovering on a line doesn't chatter,
## and flinging a limb past several lines doesn't rattle.

const MARGIN := 0.015                    # radians past a line before it ticks
const MIN_GAP_MS := 30                   # at most one tick this often

var _line := -1                          # the line the joint was last past (-1 = no arc)
var _key := ""                           # the joint being measured
var _last_ms := 0


## call every frame after the arc is drawn, with the joint it's measuring
func update(arc: RangeArc, key: String) -> void:
	if arc.reading < 0.0:
		_line = -1
		return
	var line := int(floor(arc.reading / RangeArc.GRADUATION))
	if key != _key or _line < 0:                 # a new arc: start counting from here
		_key = key
		_line = line
		return
	if line == _line:
		return
	var crossed := maxi(line, _line)             # the line between the two readings
	if absf(arc.reading - crossed * RangeArc.GRADUATION) < MARGIN:
		return
	_line = line
	var now := Clock.msec()
	if now - _last_ms < MIN_GAP_MS or crossed <= 0:
		return
	_last_ms = now
	Sfx.play("tick_major" if crossed % RangeArc.MAJOR_EVERY == 0 else "tick")


## when the last tick sounded (msec)
func last_tick_ms() -> int:
	return _last_ms
