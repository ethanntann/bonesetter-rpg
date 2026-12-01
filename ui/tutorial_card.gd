class_name TutorialCard
extends Control
## A pause in the tutorial: the game stops, the screen dims, and the master's few words sit in a box
## beside the thing that has just come up, with a gold ring round it in a clear patch (the force disc, a
## reflex bar, a spot on the body). E goes on (and nothing else: E does nothing in play), so a hand holding a limb never has to let go
## to read it. (Tutorial says what and when.)

signal closed

const WIDTH := 420.0
const GAP := 28.0                        # between the clear square and the panel
const DIM := Color(0.04, 0.015, 0.01, 0.55)
const HOLE := 74.0                       # the clear square round what it points at (half its side, pixels)
const SETTLE_MS := 450                   # it can't be closed this soon after it opens (a key still held from playing doesn't skip it)

var _spot: Variant = null                # what on screen it's about: a point (Vector2: a clear square and a ring), an area (Rect2: cleared, outlined), or null
const RECT_PAD := 12.0                   # an area is cleared this far round (pixels)
var _panel: PanelContainer
var _title: Label
var _body: RichTextLabel
var _foot: Label
var _opened_at := 0
var _t := 0.0
static var _swallow := 0                 # the key that went on from a pause, while it's still held down (0: none)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS          # (it runs while the game is paused)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiKit.box(Color(0.18, 0.05, 0.035, 0.96), 8, Vector4(26, 16, 26, 14)))
	_panel.custom_minimum_size = Vector2(WIDTH, 0)
	add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_panel.add_child(col)
	_title = UiKit.label(col, 22, UiKit.GOLD, UiKit.DISPLAY)
	_body = UiKit.rich(col, 19, WIDTH - 52.0)
	_body.add_theme_font_override("normal_font", UiKit.SERIF)
	_body.add_theme_color_override("default_color", UiKit.INK)
	_foot = UiKit.label(col, 14, UiKit.MUTE, UiKit.SERIF)
	_foot.text = "E to continue"
	_foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


## stop the game and explain: a title, the words (BBCode), and what on screen it's about (a screen
## point, null, or a Callable giving one: asked once this frame's screen is drawn)
func open(title: String, body: String, spot: Variant) -> void:
	_title.text = title
	_body.text = body
	_spot = spot
	_opened_at = Clock.msec()
	visible = true
	get_tree().paused = true
	_place.call_deferred()


func is_open() -> bool:
	return visible


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	closed.emit()


## the panel beside what it points at (to its left when that's right of the middle, else its right),
## level with it; in the middle of the screen when it points at nothing
func _place() -> void:
	if _spot is Callable:
		_spot = (_spot as Callable).call()
	var vs := get_viewport_rect().size
	_panel.reset_size()                              # (to this card's words, not the last one's)
	var s := _panel.get_combined_minimum_size()
	var at := (vs - s) * 0.5 - Vector2(0, 40)
	if _spot is Rect2:                               # an area (a reflex bar: wide): above it if there's room, else below; never over it
		var r: Rect2 = (_spot as Rect2).grow(RECT_PAD)
		at.x = r.get_center().x - s.x * 0.5
		at.y = r.position.y - GAP - s.y if r.position.y - GAP - s.y >= 16.0 else r.end.y + GAP
	elif _spot is Vector2:
		var c: Vector2 = _spot
		at.x = c.x - HOLE - GAP - s.x if c.x > vs.x * 0.5 else c.x + HOLE + GAP
		at.y = c.y - s.y * 0.5
	at.x = clampf(at.x, 16.0, vs.x - s.x - 16.0)
	at.y = clampf(at.y, 16.0, vs.y - s.y - 130.0)    # (clear of the bottom bar)
	_panel.position = at
	queue_redraw()


func _input(event: InputEvent) -> void:
	if _swallow != 0 and event is InputEventKey and not event.pressed and (event as InputEventKey).physical_keycode == _swallow:
		_swallow = 0                                 # (let go: it's an ordinary key again)
	if not visible:
		return
	var go: bool = event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_E
	if event is InputEventKey or event is InputEventMouseButton:
		get_viewport().set_input_as_handled()
	if go and Clock.msec() - _opened_at >= SETTLE_MS:
		_swallow = (event as InputEventKey).physical_keycode
		close()


## the key that went on from a pause is still held down: it's not pressing, tapping or jumping in the
## game (kept from when Space went on from a pause: harmless now E does nothing else)
static func swallowing() -> bool:
	if _swallow != 0 and not Input.is_physical_key_pressed(_swallow):
		_swallow = 0
	return _swallow != 0


func _process(dt: float) -> void:
	if visible:
		_t += dt
		queue_redraw()


## an area cleared out of the dim, with a gold outline round it that pulses
func _draw_area(vs: Vector2, r: Rect2) -> void:
	draw_rect(Rect2(0, 0, vs.x, maxf(r.position.y, 0.0)), DIM)
	draw_rect(Rect2(0, r.end.y, vs.x, maxf(vs.y - r.end.y, 0.0)), DIM)
	draw_rect(Rect2(0, r.position.y, maxf(r.position.x, 0.0), r.size.y), DIM)
	draw_rect(Rect2(r.end.x, r.position.y, maxf(vs.x - r.end.x, 0.0), r.size.y), DIM)
	var pulse := 0.5 + 0.5 * sin(_t * 5.0)
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.set_corner_radius_all(10)
	sb.border_color = Color(UiKit.GOLD, 0.65 + 0.35 * pulse)
	sb.set_border_width_all(3)
	draw_style_box(sb, r.grow(pulse * 4.0))


func _draw() -> void:
	var vs := get_viewport_rect().size
	if _spot is Rect2:
		_draw_area(vs, (_spot as Rect2).grow(RECT_PAD))
		return
	if not (_spot is Vector2):
		draw_rect(Rect2(Vector2.ZERO, vs), DIM)
		return
	var c: Vector2 = _spot
	var top := c.y - HOLE
	var bottom := c.y + HOLE
	draw_rect(Rect2(0, 0, vs.x, maxf(top, 0.0)), DIM)                          # (dimmed all round a clear square)
	draw_rect(Rect2(0, bottom, vs.x, maxf(vs.y - bottom, 0.0)), DIM)
	draw_rect(Rect2(0, top, maxf(c.x - HOLE, 0.0), HOLE * 2.0), DIM)
	draw_rect(Rect2(c.x + HOLE, top, maxf(vs.x - c.x - HOLE, 0.0), HOLE * 2.0), DIM)
	var pulse := 0.5 + 0.5 * sin(_t * 5.0)
	draw_arc(c, HOLE * 0.82 + pulse * 5.0, 0.0, TAU, 64, Color(UiKit.GOLD, 0.65 + 0.35 * pulse), 3.0, true)
