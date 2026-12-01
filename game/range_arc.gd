class_name RangeArc
extends Node3D
## A joint's range, drawn like a protractor just beyond your hand: the arc your grip traces as the
## joint turns from relaxed, with graduation ticks along it. It is drawn over everything, in
## strokes a set number of pixels wide whatever the distance, each on a dark underlay, and never
## smaller than MIN_RADIUS / MIN_RADIUS_PX: so it can't be lost against the limb it measures.
## What each mark means:
## - gold arc and ticks: how far the joint has turned. A white needle is where it is right now.
## - a bold red bar: where a stuck joint stops. This stop is the one to work on: past it a dashed
##   white line (as far as it can give) turns solid as it gives.
##   When it tenses back up (setback) the bar jumps back toward the start and settles, and the
##   solid white drains away; when it locks up tighter (red) the bar also flashes, bright and
##   wide, and settles nearer, where the stop now is. The stop and the give are drawn following
##   the real ones (eased), so a change is seen to happen, never just appears.
## - a pale bracket, fading in as you come near it: the joint's natural end of range. This one you
##   don't push. Past it a red band grows as that joint's overstretch meter fills (Overstretch):
##   at its full length (HURT_TRACK), it hurts. Nothing is drawn there until the meter has something in it.
## - a cyan stretch of arc: the other side's reach. If you've moved the matching joint the same way
##   this visit (or the neck / back the other way), a cyan track runs just inside the arc from its
##   start out to how far that one went, ending in a cyan tick; past where this one is (or stops)
##   the arc itself carries on in cyan: the range this side is missing. Nothing to compare with until you have. It never runs past this joint's own end of
##   range: the other side is remembered by rough direction, and a little to one side of the way
##   you're moving this one it may have had more room.

const SAMPLES := 32
const GRADUATION := 0.1                  # a small tick every this many radians (~6°)
const MAJOR_EVERY := 5                   # every 5th tick is longer (~30°)
const OUT := 1.12                        # drawn this much further out from the joint than your grip...
const MIN_RADIUS := 0.2                  # ...and never nearer the joint than this (metres)...
const MIN_RADIUS_PX := 110.0             # ...or than this on the screen (pixels)
const DASH := 0.02                       # dash spacing on dashed lines (radians)
const END_NEAR := 0.3                    # the natural end fades in within this of it (radians)
const HURT_TRACK := 0.155                # the red band past the natural end is this long when the overstretch meter is full (radians): it shows the meter, it isn't the rule
const MIN_SHOWN := 0.06                  # radians: a joint moved less than this shows no arc
const STOP_FOLLOWS := 9.0                # the drawn stop eases to where the real one is this fast (per second)
const GIVE_DRAINS := 2.2                 # the drawn give drains this fast when the joint tenses up (shares of it per second; it fills at once)
const RECOIL := 0.16                     # a setback knocks the drawn stop back this far (radians)...
const RECOIL_TIME := 0.55                # ...and it settles in this long (seconds)

## stroke widths and mark lengths, in pixels on the screen
const LINE := 1.5
const BOLD := 2.8
const FLAT_WIDER := 1.6                  # with no dark underlay (UiKit.edges off), strokes are drawn this much wider, to read on pale skin
const UNDER := 2.0                       # the dark underlay is this much wider than its stroke
const MINOR_TICK := 7.0
const MAJOR_TICK := 14.0
const NEEDLE := 26.0
const STOP_TICK := 40.0
const END_TICK := 36.0
const END_FOOT := 9.0                    # the natural end's bracket turns back this far at each tip
const GHOST_TICK := 30.0
const GHOST_INSET := 5.0                 # the cyan track alongside the gold one is this far inside it
const BAND := 12.0                       # the overstretch band's width

## the colours
const ARC := Color(1.0, 0.82, 0.35, 1.0)
const TICKS := Color(1.0, 0.82, 0.35, 0.85)
const NOW := Color(1.0, 1.0, 1.0)
const STOP := Color(1.0, 0.25, 0.15)
const GIVE := Color(1.0, 1.0, 1.0)
const GIVE_NOT_YET := Color(1.0, 1.0, 1.0, 0.5)
const GHOST := Color(0.45, 0.85, 1.0)
const END := Color(0.88, 0.88, 0.92, 0.95)
const HURT := Color(1.0, 0.2, 0.1, 0.95)
const SHADOW := Color(0.1, 0.04, 0.02, 0.85)

var reading := -1.0                      # how far along its arc the joint is right now (radians; -1 = no arc)
var marks := {}                          # what is drawn right now: "stuck" / "end" / "ghost" -> the angle it's at (radians)
var points := {}                         # ...and where each is drawn (world)
var radius := 0.0                        # ...and how far from the joint the arc is drawn (metres)

var _strokes := MeshInstance3D.new()
var _lines := ImmediateMesh.new()
var _eye := Vector3.ZERO
var _pivot := Vector3.ZERO
var _per_px := 0.002                     # metres one pixel covers, a metre from the eye
var _shadow := false                     # drawing the dark underlay
var _any := false                        # something has been drawn this time
var _wall: StuckWall = null              # the stop being drawn...
var _at_shown := 0.0                     # ...where it's drawn (eased toward where it really is)...
var _give_shown := 0.0                   # ...and how much give is drawn (drains when it tenses up)
var _kick := 0.0                         # a setback just now: 1 at once, dying away
var _kick_red := false                   # ...and it locked up tighter


func _ready() -> void:
	top_level = true
	_strokes.mesh = _lines
	_strokes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_strokes.material_override = stroke_material()
	add_child(_strokes)
	visible = false


static func stroke_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = true
	m.render_priority = 9
	return m


## the joint tensed back up (red: it locked up tighter, after a fumble): the stop jumps back and
## the give drains (see the top)
func setback(red: bool) -> void:
	_kick = 1.0
	_kick_red = red


func _process(dt: float) -> void:
	_kick = maxf(0.0, _kick - dt / RECOIL_TIME)


## a stuck joint against wall w, traced by `point` (your grip), seen through `cam`. ghost: how far
## the other side went that way (0 = not known); strain: that joint's overstretch meter (0..1)
func show_wall(j: Joint, w: StuckWall, tension: float, point: Vector3, cam: Camera3D, ghost := 0.0, strain := 0.0) -> void:
	var real_at := w.at_now(tension)
	var dt := get_process_delta_time()
	if w != _wall:                                   # (a new stop: drawn where it is, at once)
		_wall = w
		_at_shown = real_at
		_give_shown = w.give
	_at_shown = lerpf(_at_shown, real_at, 1.0 - exp(-STOP_FOLLOWS * dt))
	_give_shown = w.give if w.give >= _give_shown else move_toward(_give_shown, w.give, GIVE_DRAINS * dt)
	var at := maxf(MIN_SHOWN, _at_shown - RECOIL * _kick * _kick)       # (knocked back at once, easing home)
	var far := at + StuckWall.GIVE_SHOW
	var filled := at + _give_shown * StuckWall.GIVE_SHOW
	var end := j.natural_end(w.dir)
	_begin(j, point, cam)
	reading = w.along(j.a)
	var p := _path(j, w.dir, reading, point)
	for shadow in _passes():
		_shadow = shadow
		_arc(p, 0.0, at, ARC)
		_graduations(p, at)
		_ghost(p, at, minf(ghost, end))
		_dashes(p, filled, far, GIVE_NOT_YET)
		_arc(p, at, filled, GIVE)
		_natural_end(p, end, reading, strain)
		_stuck_stop(p, at)
		_needle(p, maxf(reading, 0.0))
	_end()
	marks["stuck"] = real_at                         # (the mark stands for the real stop, wherever it's drawn on its way there)


## any joint as you move it: the arc out to where it is now, its natural end, and the other side's ghost
func show_reach(j: Joint, ghost: float, point: Vector3, cam: Camera3D, strain := 0.0) -> void:
	var now := 0.0
	for x in j.a:
		now += x * x
	now = sqrt(now)
	if now < MIN_SHOWN:
		hide_arc()
		return
	var dir: Array[float] = []
	for x in j.a:
		dir.append(x / now)
	_begin(j, point, cam)
	reading = now
	var p := _path(j, dir, now, point)
	var end := j.natural_end(dir)
	for shadow in _passes():
		_shadow = shadow
		_arc(p, 0.0, now, ARC)
		_graduations(p, now)
		_natural_end(p, end, now, strain)
		_ghost(p, now, minf(ghost, end))
		_needle(p, now)
	_end()


func hide_arc() -> void:
	visible = false
	reading = -1.0
	marks.clear()


func _begin(j: Joint, point: Vector3, cam: Camera3D) -> void:
	visible = true
	global_transform = Transform3D.IDENTITY
	_eye = cam.global_position
	_pivot = j.pivot_w
	_per_px = 2.0 * tan(deg_to_rad(cam.fov) * 0.5) / maxf(cam.get_viewport().get_visible_rect().size.y, 1.0)
	radius = maxf(maxf((point - _pivot).length() * OUT, MIN_RADIUS), MIN_RADIUS_PX * _px(_pivot))
	marks.clear()
	points.clear()
	_any = false
	_lines.clear_surfaces()
	_lines.surface_begin(Mesh.PRIMITIVE_TRIANGLES)


func _end() -> void:
	if not _any:                             # (a surface with nothing in it is an error to end)
		_shadow = false
		_stroke(_pivot, _pivot + Vector3.UP * 0.001, Color(0, 0, 0, 0), 1.0)
	_lines.surface_end()


## how many metres a pixel covers at world point `at`
func _px(at: Vector3) -> float:
	return _per_px * maxf(at.distance_to(_eye), 0.05)


## draw everything twice: a dark underlay under every stroke (for contrast), then the real one; or
## once, flat, without UiKit.edges
static func _passes() -> Array[bool]:
	return [true, false] if UiKit.edges else [false]


## where the arc is at a given angle along dir: your grip's path as the joint turns, pushed out to `radius`
func _path(j: Joint, dir: Array[float], now: float, point: Vector3) -> Callable:
	var reach := (point - j.pivot_w).normalized() * radius
	return func(angle: float) -> Vector3:
		return j.pivot_w + WallMaker.turn_along(j, dir, angle - now) * reach


## where a stuck joint stops: a bold red bar across the arc; just after it locked up tighter, a
## flash: brighter, wider and longer, with a red glow
func _stuck_stop(p: Callable, at: float) -> void:
	if _kick > 0.0 and _kick_red:
		var glow := _kick * _kick
		_tick(p, at, STOP_TICK * (1.0 + glow), Color(HURT, 0.45 * glow), true, BOLD * (1.0 + 3.0 * glow))
		_tick(p, at, STOP_TICK * (1.0 + 0.5 * glow), STOP.lerp(Color(1.0, 0.9, 0.85), glow), true, BOLD + 3.0 * glow)
		return
	_tick(p, at, STOP_TICK, STOP, true, BOLD)
	points["stuck"] = p.call(at)


## where the joint is right now: a white needle across the arc
func _needle(p: Callable, now: float) -> void:
	var c: Vector3 = p.call(now)
	var across := _across(p, now, c) * NEEDLE * 0.5 * _px(c)
	_stroke(c - across, c + across, NOW, LINE)


## the natural end of range, faded in as `now` (where the joint is) comes near it: a pale bracket;
## past it a red band as long as this joint's overstretch meter is full (strain, 0..1)
func _natural_end(p: Callable, end: float, now: float, strain: float) -> void:
	var near := 1.0 - smoothstep(0.05, END_NEAR, end - now)
	if end == INF or end <= MIN_SHOWN or near <= 0.01:
		return
	var bar := Color(END, END.a * near)
	var c: Vector3 = p.call(end)
	var px := _px(c)
	var across := _across(p, end, c) * END_TICK * 0.5 * px
	var back := -_along(p, end, c) * END_FOOT * px       # (the bracket's feet point back along the arc: a wall you come up against)
	_stroke(c - across, c + across, bar, BOLD)
	_stroke(c - across, c - across + back, bar, BOLD)
	_stroke(c + across, c + across + back, bar, BOLD)
	marks["end"] = end
	points["end"] = c
	var a := end + 0.004
	while a < end + HURT_TRACK * clampf(strain, 0.0, 1.0):   # a solid band: short marks packed side by side
		_tick(p, a, BAND, Color(HURT, near), true, BOLD)
		a += 0.008


## the other side's reach: a cyan track just inside the arc from its start out to it, the arc
## carried on in cyan from `upto` out to it if it went further, and a cyan tick where it got to
func _ghost(p: Callable, upto: float, ghost: float) -> void:
	if ghost < MIN_SHOWN:
		return
	marks["ghost"] = ghost
	_arc(p, 0.0, ghost, GHOST, GHOST_INSET)
	if ghost > upto + 0.02:
		_arc(p, upto, ghost, GHOST)
	_tick(p, ghost, GHOST_TICK, GHOST, true, BOLD)


## a solid stretch of the arc (or of a track `inset` pixels inside it)
func _arc(p: Callable, from: float, to: float, color: Color, inset := 0.0) -> void:
	if to - from < 0.001:
		return
	var n := maxi(2, int(SAMPLES * (to - from)) + 2)
	var prev := _inside(p, from, inset)
	for i in range(1, n):
		var cur := _inside(p, lerpf(from, to, float(i) / (n - 1)), inset)
		_line(prev, cur, color)
		prev = cur


## the arc's point at `angle`, moved `inset` pixels in toward the joint
func _inside(p: Callable, angle: float, inset: float) -> Vector3:
	var c: Vector3 = p.call(angle)
	if inset == 0.0:
		return c
	return c - _across(p, angle, c) * inset * _px(c)


## a dashed stretch of the arc
func _dashes(p: Callable, from: float, to: float, color: Color) -> void:
	var a := from
	while a < to - 0.001:
		_arc(p, a, minf(a + DASH * 0.5, to), color)
		a += DASH


## protractor marks along the range
func _graduations(p: Callable, to: float) -> void:
	var k := 1
	while k * GRADUATION < to - 0.01:
		_tick(p, k * GRADUATION, MAJOR_TICK if k % MAJOR_EVERY == 0 else MINOR_TICK, TICKS, false, LINE * 0.8)
		k += 1


## a short mark across the arc at `angle`, `length` pixels long (centred on it, or to the outside for graduations)
func _tick(p: Callable, angle: float, length: float, color: Color, centred: bool, width: float) -> void:
	var c: Vector3 = p.call(angle)
	var across := _across(p, angle, c) * length * _px(c)
	if centred:
		_stroke(c - across * 0.5, c + across * 0.5, color, width)
	else:
		_stroke(c, c + across, color, width)


## the direction the arc runs at `angle`
func _along(p: Callable, angle: float, c: Vector3) -> Vector3:
	return (c - p.call(angle - 0.01)).normalized()


## the direction across the arc at `angle`, as you see it, pointing away from the joint
func _across(p: Callable, angle: float, c: Vector3) -> Vector3:
	var across := _along(p, angle, c).cross(_eye - c).normalized()
	return across if across.dot(c - _pivot) >= 0.0 else -across


## a stroke of the arc (see _stroke)
func _line(a: Vector3, b: Vector3, color: Color) -> void:
	_stroke(a, b, color, LINE)


## a stroke from a to b, `width` pixels wide on the screen whatever the distance, facing you. In
## the underlay pass it is drawn dark and wider instead, so every stroke gets a dark edge
func _stroke(a: Vector3, b: Vector3, color: Color, width: float) -> void:
	var mid := (a + b) * 0.5
	var run := b - a
	var side := run.cross(_eye - mid)
	if side.length_squared() < 1e-12:
		return
	var w := width + UNDER if _shadow else width * (1.0 if UiKit.edges else FLAT_WIDER)
	var c := Color(SHADOW, SHADOW.a * color.a) if _shadow else color
	side = side.normalized() * w * 0.5 * _px(mid)
	var grow := run.normalized() * (UNDER * 0.5 * _px(mid) if _shadow else 0.0)   # (the underlay also sticks out past the ends)
	var corners := [a - grow - side, a - grow + side, b + grow + side, b + grow - side]
	for i: int in [0, 1, 2, 0, 2, 3]:
		_lines.surface_set_color(c)
		_lines.surface_add_vertex(corners[i])
	_any = true
