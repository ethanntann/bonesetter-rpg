class_name ReflexBar
extends Control
## The reflex bar under a joint: a track with the target zone, your fill (or beat dots sliding to a
## line), a marker line, and the call: a word or two ("MASH").
## Data comes from Reflex.bar().
## Drawn with some body: a rounded track with a dark outline, the zone and your fill as outlined pills,
## the dots ringed and rimmed, the call in carved capitals with an outline. Every press of Space
## springs it: it pops up and wobbles back (BOUNCE), the call a little more.

const WIDTH := 300.0
const AREA := Rect2(-14, -12, WIDTH + 28, 104)   # all it draws: the track (and its dots) and the call under it
const TRACK_H := 20.0
const OUTLINE := Color(0.06, 0.02, 0.01, 0.95)
const RIM := Color(1.0, 0.95, 0.85, 0.5)
const MARKER := Color("#fff3d6")
const BOUNCE := 0.14                     # a press pops it up this much (share of its size)...
const BOUNCE_CALL := 0.3                 # ...the call this much...
const BOUNCE_DIES := 7.0                 # ...dying away this fast...
const BOUNCE_WOBBLE := 26.0              # ...wobbling this fast (radians per second)
const DOT_POP := 0.7                     # a dot you hit swells this much bigger...
const DOT_POP_TIME := 0.25               # ...and is back to its size after this long

var _d := {}
var _since := 99.0                       # seconds since the last press


func show_data(data: Dictionary, center_top: Vector2) -> void:
	_d = data
	visible = true
	size = Vector2(WIDTH, 140)
	pivot_offset = Vector2(WIDTH / 2.0, TRACK_H / 2.0)
	position = center_top - Vector2(WIDTH / 2.0, 0)
	queue_redraw()


## a press of Space: it springs
func bounce() -> void:
	_since = 0.0


## how far up the spring is now (0 at rest)
func _spring() -> float:
	return exp(-_since * BOUNCE_DIES) * cos(_since * BOUNCE_WOBBLE)


func _process(dt: float) -> void:
	if not visible:
		return
	if Input.is_action_just_pressed("press") and not TutorialCard.swallowing():
		bounce()
	_since += dt
	var s := 1.0 + BOUNCE * _spring()
	scale = Vector2(s, s)
	queue_redraw()


func _draw() -> void:
	if _d.is_empty():
		return
	var dim: float = 0.3 if _d.get("dim", false) else 1.0
	_draw_track(dim)
	_draw_zone(dim)
	if _d.has("fill"):
		_draw_fill(dim)
	if _d.has("line"):
		var x := WIDTH * float(_d.line)
		draw_rect(Rect2(x - 3, -6, 6, TRACK_H + 12), Color(OUTLINE, OUTLINE.a * dim))
		draw_rect(Rect2(x - 1.5, -4.5, 3, TRACK_H + 9), _faded(MARKER, dim))
	for b in _d.get("beats", []):
		var x: float = WIDTH * float(b[0])
		if x > -12 and x < WIDTH + 12:
			var since: float = b[2] if b.size() > 2 else -1.0
			var c := Vector2(x, TRACK_H / 2.0)
			var grow := 1.0 + DOT_POP * _pop(since)
			draw_circle(c, 10.0 * grow, Color(OUTLINE, OUTLINE.a * dim))
			draw_circle(c, 7.5 * grow, _faded(b[1], dim))
			draw_arc(c + Vector2(-1, -1) * grow, 5.0 * grow, PI * 1.05, PI * 1.6, 6, Color(RIM, RIM.a * dim), 2.0)
	_draw_call()


## how swollen a hit dot is, `since` seconds after it was hit (0..1): big at once, easing back to its
## size (0 before it's hit, and once it's back)
static func _pop(since: float) -> float:
	if since < 0.0 or since >= DOT_POP_TIME:
		return 0.0
	var u := since / DOT_POP_TIME
	return sin(PI * minf(1.0, u * 4.0) * 0.5) * (1.0 - u) * (1.0 - u)


## the call ("TAP", "MASH"): carved capitals with a dark outline, popping further than the bar on a press
func _draw_call() -> void:
	var words := str(_d.get("call", ""))
	if words == "":
		return
	var px := int(int(_d.get("call_size", 26)) * (1.0 + BOUNCE_CALL * maxf(0.0, _spring())))
	var font: Font = UiKit.DISPLAY
	var w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var at := Vector2((WIDTH - w) / 2.0, 62.0 + px * 0.35)
	draw_string_outline(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 8, OUTLINE)
	draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, _d.get("call_color", Color.WHITE))


## a rounded box, outlined
func _pill(r: Rect2, fill: Color, outline: Color, line := 2.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_corner_radius_all(int(r.size.y / 2.0))
	sb.border_color = outline
	sb.set_border_width_all(int(line))
	sb.anti_aliasing = true
	draw_style_box(sb, r)


func _draw_track(dim: float) -> void:
	_pill(Rect2(-3, -3, WIDTH + 6, TRACK_H + 6), Color(0.05, 0.02, 0.02, 0.7 * dim), Color(OUTLINE, OUTLINE.a * dim), 3.0)
	draw_line(Vector2(TRACK_H / 2.0, 2), Vector2(WIDTH - TRACK_H / 2.0, 2), Color(1, 1, 1, 0.08 * dim), 1.0)   # (a sheen along the top)


func _draw_zone(dim: float) -> void:
	var z: Array = _d.zone
	var zc: Color = _d.zone_color
	var hot: bool = _d.get("zone_hot", false)
	zc.a = (0.95 if hot else 0.6) * dim
	var r := Rect2(WIDTH * float(z[0]), 0, maxf(TRACK_H, WIDTH * (float(z[1]) - float(z[0]))), TRACK_H)
	_pill(r, zc, Color(zc.lightened(0.45), dim), 2.0)


func _draw_fill(dim: float) -> void:
	var c := Color("#7fe8a8") if _d.get("fill_ok", false) else Color("#e8ddc8")
	var w := WIDTH * clampf(float(_d.fill), 0, 1)
	if w < 2.0:
		return
	_pill(Rect2(3, 4, maxf(w - 6.0, TRACK_H - 8.0), TRACK_H - 8.0), _faded(c, dim), Color(OUTLINE, 0.7 * dim), 1.5)


static func _faded(c: Color, a: float) -> Color:
	c.a = a
	return c
