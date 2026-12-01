class_name EndScreen
extends Control
## How it ended, over the darkened room. Good news is an imperial scroll (open_scroll: the day won): it
## unrolls, with its character, your rank, the day's patients and merit, and a red seal. Bad news is a
## black band across the screen with red capitals, like a boss fight lost (open_band: a patient dead,
## executed, dismissed): under it a few numbers or the day's patients, and a word of advice.
## Both end in buttons; E presses the first.

const INK := Color("#2a1a12")
const FAINT := Color("#6a4a32")
const RED := Color("#a8261c")
const CREAM := Color("#f6ead6")
const GOLD := Color("#e8b04a")
const BLOOD := Color("#b8281c")
const ASH := Color("#9a8a78")
const PAPER := preload("res://ui/title_paper.gdshader")
const STAGE := Vector2(1152, 648)        # everything is laid out on this, kept in the middle of the screen
const SCROLL := Rect2(246, 46, 660, 556) # the paper, on the stage
const ROD := 20.0                        # how thick its rods are
const UNROLLS := 0.8                     # the scroll opens in this long (seconds)
const FADES := 0.7                       # the band comes up in this long
const WIDEST := 1040.0                   # a title wider than this is set smaller

var _dim: ColorRect
var _band: TextureRect
var _stage: Control                      # what's written (rebuilt each time)
var _into: Control                       # where the next thing is put
var _paper: Control                      # the scroll's clip: grows as it unrolls
var _rod: Control                        # its lower rod, going down with it
var _buttons: Array[Button] = []
var _words: Array[String] = []           # everything written (for the tests)
var _age := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_dim = ColorRect.new()
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	_band = _gradient([[0.0, Color(0, 0, 0, 0)], [0.22, Color(0, 0, 0, 0.88)], [0.78, Color(0, 0, 0, 0.88)], [1.0, Color(0, 0, 0, 0)]], false)
	add_child(_band)
	_stage = Control.new()


## the scroll. d: {kanji, title, under (your rank), rows (see _ledger), merit}; buttons: [[label, Callable]...]
func open_scroll(d: Dictionary, buttons: Array) -> void:
	_start(Color(0.03, 0.012, 0.01, 0.62), false)
	_paper = Control.new()
	_paper.clip_contents = true
	_paper.mouse_filter = Control.MOUSE_FILTER_PASS
	_paper.position = SCROLL.position
	_stage.add_child(_paper)
	var sheet := ColorRect.new()
	sheet.size = SCROLL.size
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = PAPER
	m.set_shader_parameter("curl", 0.05)
	m.set_shader_parameter("aspect", SCROLL.size / 72.0)
	sheet.material = m
	_paper.add_child(sheet)
	_into = Control.new()                            # (what's on it is laid out on the stage, and clipped with the paper)
	_into.position = -SCROLL.position
	_into.mouse_filter = Control.MOUSE_FILTER_PASS
	_paper.add_child(_into)
	_text(d.kanji, 72, 86, RED, UiKit.BRUSH)
	_text(str(d.title).to_upper(), 172, 29, INK, UiKit.DISPLAY, 2, NAN, false, 580.0)
	_rule(346, 222, 460, 2, RED)
	_text(d.under, 230, 25, RED, UiKit.SERIF)
	var y := _ledger(d.rows, 318, 834, 282, 34, INK, FAINT, RED, Color(FAINT, 0.28))
	_text("MERIT", y + 22, 20, FAINT, UiKit.DISPLAY, 3, 318)
	_text(str(d.merit), y + 4, 46, INK, UiKit.DISPLAY, 0, 834, true)
	_seal(Vector2(786, 92))
	_row_of_buttons(buttons, 318, 834, 536, false)
	_into = _stage
	_make_rod(_stage, SCROLL.position.y - ROD * 0.6)
	_rod = _make_rod(_stage, 0.0)
	_show()


## the band. d: {kanji, title, under, stats ([[number, word]...]) or rows + merit, advice, note (under
## the buttons)}; buttons as for the scroll
func open_band(d: Dictionary, buttons: Array) -> void:
	_start(Color(0.015, 0.008, 0.008, 0.72), true)
	_text(d.kanji, 62, 130, Color(BLOOD, 0.8), UiKit.BRUSH)
	_text(str(d.title).to_upper(), 232, 60, BLOOD, UiKit.DISPLAY, 7)
	_rule(346, 318, 460, 1, Color(CREAM, 0.5))
	_text(d.get("under", ""), 324, 19, Color("#b8a692"), UiKit.SERIF)
	if d.has("rows"):
		var y := _ledger(d.rows, 346, 806, 366, 28, CREAM, ASH, Color("#e04a36"), Color(CREAM, 0.08))
		_text("MERIT", y + 12, 16, ASH, UiKit.DISPLAY, 3, 346)
		_text(str(d.merit), y + 2, 30, CREAM, UiKit.DISPLAY, 0, 806, true)
		_row_of_buttons(buttons, 346, 806, 572, true)
	else:
		var stats: Array = d.get("stats", [])
		for i in stats.size():
			var mid := STAGE.x / 2.0 + (i - (stats.size() - 1) / 2.0) * 120.0
			_text(str(stats[i][0]), 392, 34, CREAM, UiKit.DISPLAY, 0, mid - _wide(str(stats[i][0]), UiKit.DISPLAY, 34) / 2.0)
			_text(stats[i][1], 434, 15, ASH, UiKit.SERIF, 0, mid - _wide(stats[i][1], UiKit.SERIF, 15) / 2.0)
		_text(d.get("advice", ""), 486, 17, ASH, UiKit.SERIF)
		var half := 96.0 * buttons.size()
		_row_of_buttons(buttons, STAGE.x / 2.0 - half, STAGE.x / 2.0 + half, 540, true)
		_text(d.get("note", ""), 590, 15, Color("#8a7a68"), UiKit.SERIF)
	_show()


## everything written on it (for the tests)
func text() -> String:
	return "\n".join(_words) if visible else ""


func button_labels() -> Array:
	return _buttons.map(func(b: Button) -> String: return b.text)


# ---------------- putting it together ----------------

func _start(dim: Color, band: bool) -> void:
	if is_instance_valid(_stage):
		_stage.queue_free()
	_stage = Control.new()
	_stage.size = STAGE
	_stage.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_stage)
	_into = _stage
	_paper = null
	_rod = null
	_buttons.clear()
	_words.clear()
	_dim.color = dim
	_band.visible = band


func _show() -> void:
	_age = 0.0
	visible = true
	_process(0.0)
	if not _buttons.is_empty():
		_buttons[0].grab_focus.call_deferred()


func _process(dt: float) -> void:
	if not visible:
		return
	_age += dt
	_stage.position = (size - STAGE) / 2.0
	_band.position = Vector2(0, _stage.position.y + 206)
	_band.size = Vector2(size.x, 150)
	var up := clampf(_age / FADES, 0.0, 1.0)
	up = up * up * (3.0 - 2.0 * up)
	modulate.a = up if _paper == null else 1.0       # (the scroll unrolls, already written; the room darkens behind it)
	_dim.modulate.a = up if _paper != null else 1.0
	if _paper != null:
		var open := 1.0 - pow(1.0 - clampf(_age / UNROLLS, 0.0, 1.0), 3.0)
		_paper.size = Vector2(SCROLL.size.x, SCROLL.size.y * open)
		_rod.position.y = SCROLL.position.y + SCROLL.size.y * open - ROD * 0.4


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_E):
		return
	get_viewport().set_input_as_handled()
	if not _buttons.is_empty():
		_buttons[0].pressed.emit()


static func _wide(s: String, font: Font, px: int) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


## a line of writing: in the middle, or from x (or up to it: right)
func _text(s: String, y: float, px: int, color: Color, font: Font, spacing := 0, x := NAN, right := false, widest := WIDEST) -> void:
	if s == "":
		return
	_words.append(s)
	var f: Font = font
	if spacing != 0:
		var v := FontVariation.new()
		v.base_font = font
		v.spacing_glyph = spacing
		f = v
	while px > 12 and is_nan(x) and _wide(s, f, px) > widest:
		px -= 1
	var l := Label.new()
	l.text = s
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	_into.add_child(l)
	var w := _wide(s, f, px)
	l.position = Vector2((STAGE.x - w) / 2.0 if is_nan(x) else (x - w if right else x), y)


## the day's patients, a line each: [name, what they are, walked out, merit]; where the next line would be
func _ledger(rows: Array, x0: float, x1: float, y: float, step: float, ink: Color, faint: Color, bad: Color, line: Color) -> float:
	for r: Array in rows:
		_text(r[0], y, 19, ink, UiKit.SERIF, 0, x0)
		_text(r[1], y + 1, 17, faint, UiKit.SERIF, 0, x0 + 78)
		_text("walked out" if r[2] else "died", y + 1, 17, faint if r[2] else bad, UiKit.SERIF, 0, x1 - 96, true)
		_text(str(int(r[3])), y, 19, ink if int(r[3]) >= 0 else bad, UiKit.SERIF, 0, x1, true)
		var under := ColorRect.new()
		under.color = line
		under.mouse_filter = Control.MOUSE_FILTER_IGNORE
		under.position = Vector2(x0, y + step - 3)
		under.size = Vector2(x1 - x0, 1)
		_into.add_child(under)
		y += step
	return y


func _gradient(stops: Array, across: bool) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(stops.map(func(s: Array) -> float: return s[0]))
	g.colors = PackedColorArray(stops.map(func(s: Array) -> Color: return s[1]))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_to = Vector2(1, 0) if across else Vector2(0, 1)
	t.width = 256 if across else 4
	t.height = 4 if across else 256
	var x := TextureRect.new()
	x.mouse_filter = Control.MOUSE_FILTER_IGNORE
	x.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	x.stretch_mode = TextureRect.STRETCH_SCALE
	x.texture = t
	return x


## a line fading out toward its ends
func _rule(x: float, y: float, w: float, thick: float, color: Color) -> void:
	var r := _gradient([[0.0, Color(color, 0)], [0.5, color], [1.0, Color(color, 0)]], true)
	_into.add_child(r)
	r.position = Vector2(x, y)
	r.size = Vector2(w, thick)


## one of the scroll's rods, with its gold ends
func _make_rod(on: Control, y: float) -> Control:
	var rod := Control.new()
	rod.mouse_filter = Control.MOUSE_FILTER_IGNORE
	on.add_child(rod)
	rod.position = Vector2(SCROLL.position.x - 14, y)
	var long := SCROLL.size.x + 28.0
	var wood := _gradient([[0.0, Color("#2a0f08")], [0.35, Color("#8a4a26")], [0.6, Color("#5a2a16")], [1.0, Color("#1c0a05")]], false)
	rod.add_child(wood)
	wood.size = Vector2(long, ROD)
	for x: float in [-16.0, long - 4.0]:
		var cap := _gradient([[0.0, Color("#6a4a12")], [0.35, Color("#f0c868")], [0.6, Color("#b07a28")], [1.0, Color("#4a3008")]], false)
		rod.add_child(cap)
		cap.position = Vector2(x, -3)
		cap.size = Vector2(20, ROD + 6)
	return rod


## the red seal, stamped a little askew
func _seal(at: Vector2) -> void:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = Color(RED, 0.8)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(6)
	p.add_theme_stylebox_override("panel", sb)
	p.size = Vector2(60, 60)
	p.position = at
	p.pivot_offset = p.size / 2.0
	p.rotation = 0.14
	_into.add_child(p)
	var l := Label.new()
	l.text = "骨"
	l.add_theme_font_override("font", UiKit.BRUSH)
	l.add_theme_font_size_override("font_size", 44)
	l.add_theme_color_override("font_color", Color(RED, 0.8))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## buttons side by side from x0 to x1: the first is the way on, and has the focus
func _row_of_buttons(buttons: Array, x0: float, x1: float, y: float, dark: bool) -> void:
	var gap := 14.0
	var shares: Array = buttons.map(func(b: Array) -> float: return 60.0 + _wide(str(b[0]), UiKit.SERIF, 17))
	var all := 0.0
	for s: float in shares:
		all += s
	var room := x1 - x0 - gap * (buttons.size() - 1)
	var x := x0
	for i in buttons.size():
		var w: float = room * float(shares[i]) / all
		var btn := Button.new()
		btn.text = str(buttons[i][0])
		btn.add_theme_font_override("font", UiKit.SERIF)
		btn.add_theme_font_size_override("font_size", 17)
		var main := i == 0
		for state: String in ["normal", "hover", "pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.set_corner_radius_all(4)
			sb.set_border_width_all(1)
			sb.border_color = Color(CREAM, 0.35) if dark else Color(FAINT, 0.7)
			sb.bg_color = Color("#4a0f0b") if main else Color(0, 0, 0, 0)
			if state in ["hover", "pressed"]:
				sb.bg_color = Color("#6a1a12") if main else Color(RED, 0.18)
			elif state == "focus":
				sb.draw_center = false
				sb.border_color = GOLD
				sb.set_border_width_all(2)
			btn.add_theme_stylebox_override(state, sb)
		for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			btn.add_theme_color_override(c, CREAM if main or dark else INK)
		btn.pressed.connect(buttons[i][1])
		_into.add_child(btn)
		btn.position = Vector2(x, y)
		btn.size = Vector2(w, 42)
		_buttons.append(btn)
		x += w + gap
