class_name FlickStreak
extends Control
## An animated flick: a bright streak sweeping across a point (your grip), over and over, its head
## leading and its tail fading behind it, to show "flick the mouse". It sweeps diagonally for a
## shift (any direction will do), or straight down for a thrust (`angle`), which only goes up or down. Drawn in code; a brush
## stroke texture could replace the line later.

const LENGTH := 300.0                    # how far the streak travels (pixels)
const PERIOD := 0.7                      # seconds per sweep (then a short pause)
const SWEEP := 0.45                      # the part of the period the streak is moving
const TAIL := 140.0                       # the trail behind its head (pixels)
const SEGMENTS := 16
const GLOW_WIDTH := 26.0                 # the soft glow at its head (pixels), thinning along the tail...
const CORE_WIDTH := 8.0                  # ...and the white core inside it
const COLOR := Color(0.55, 0.85, 1.0)
const ANGLE := -0.5                      # radians: up and to the right (a shift: any way will do)
const STRAIGHT_DOWN := PI / 2.0          # ...and straight down the screen (a thrust)

var angle := ANGLE                       # the way it sweeps

var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(dt: float) -> void:
	if visible:
		_t = fmod(_t + dt, PERIOD)
		queue_redraw()


func _draw() -> void:
	var u := _t / PERIOD
	if u > SWEEP:
		return
	var s := ease(u / SWEEP, 0.4)                # fast start, easing out: a flick
	var dir := Vector2.from_angle(angle)
	var head := dir * (LENGTH * (s - 0.5))
	for i in SEGMENTS:                           # the tail: thinner and fainter toward its end
		var a := float(i) / SEGMENTS
		var b := float(i + 1) / SEGMENTS
		var p0 := head - dir * TAIL * s * a
		var p1 := head - dir * TAIL * s * b
		var fade := (1.0 - a) * (1.0 - u / SWEEP * 0.5)
		draw_line(p0, p1, Color(COLOR, 0.25 * fade), GLOW_WIDTH * (1.0 - a) + 3.0, true)
		draw_line(p0, p1, Color(Color.WHITE, 0.9 * fade), CORE_WIDTH * (1.0 - a) + 1.5, true)
