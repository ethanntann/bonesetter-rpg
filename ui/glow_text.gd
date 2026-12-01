class_name GlowText
extends Control
## Glowing text, like the web version's kanji: a bright core (in the brush font unless given another),
## soft halos of its glow colour spreading out behind it, and a dark drop under it so it reads on
## anything. No outline: the glow does that job.
## The halos are the same text drawn with wider and fainter outlines (Godot can't blur text).

## the halo rings, inside out: [outline width (x font size), opacity]
const HALOS := [[0.06, 0.55], [0.14, 0.28], [0.26, 0.14], [0.42, 0.06]]

var _core: Label
var _drop: Label
var _halos: Array[Label] = []
var _font: Font
var _px := 16


## px: font size in pixels
func _init(px: int, text := "", font: Font = null) -> void:
	_font = font if font else UiKit.BRUSH
	_px = px
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drop = _layer(px)
	_drop.add_theme_color_override("font_color", Color(0, 0, 0, 0.55))
	_drop.position = Vector2(0, px * 0.04)
	for h in HALOS:
		var l := _layer(px)
		l.add_theme_color_override("font_color", Color(0, 0, 0, 0))
		l.add_theme_constant_override("outline_size", int(px * float(h[0])))
		_halos.append(l)
	_core = _layer(px)
	set_text(text)
	set_colors(Color.WHITE, Color("#ffb020"))


func set_text(text: String) -> void:
	for l in [_drop, _core] + _halos:
		(l as Label).text = text
	var s := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _px)   # measured from the font (it may not be on screen yet)
	s.y = maxf(s.y, _font.get_height(_px))
	size = s
	custom_minimum_size = s                      # so containers make room for it
	for l in [_drop, _core] + _halos:
		(l as Label).size = s


## core: the letters; glow: the light around them. A white core glows hot (the web's perfect look).
func set_colors(core: Color, glow: Color) -> void:
	_core.add_theme_color_override("font_color", core)
	for i in _halos.size():
		_halos[i].add_theme_color_override("font_outline_color", Color(glow, float(HALOS[i][1])))


func _layer(px: int) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", px)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l
