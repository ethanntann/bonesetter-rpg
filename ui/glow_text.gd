class_name GlowText
extends Control
## Glowing text: a bright core (in the brush font unless given another) with a thin dark edge, so it reads
## on anything, and a soft halo of its glow colour spreading out behind that. The glow stays faint: it's
## there for warmth, and the letters must stay clear of it.
## The halos are the same text drawn with wider and fainter outlines (Godot can't blur text).

## the halo rings, inside out: [outline width (x font size), opacity]
const HALOS := [[0.3, 0.1], [0.18, 0.16]]
const EDGE := 0.09                       # the dark edge's width (x font size)...
const EDGE_COLOR := Color(0.07, 0.02, 0.01, 0.85)

var _core: Label
var _drop: Label
var _halos: Array[Label] = []
var _font: Font
var _px := 16
var _core_color := Color(0, 0, 0, 0)
var _glow_color := Color(0, 0, 0, 0)


## px: font size in pixels
func _init(px: int, text := "", font: Font = null) -> void:
	_font = font if font else UiKit.BRUSH
	_px = px
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for h in HALOS:
		var l := _layer(px)
		l.add_theme_color_override("font_color", Color(0, 0, 0, 0))
		l.add_theme_constant_override("outline_size", int(px * float(h[0])))
		_halos.append(l)
	_drop = _layer(px)
	_drop.add_theme_color_override("font_color", Color(0, 0, 0, 0.55))
	_drop.add_theme_color_override("font_outline_color", EDGE_COLOR)
	_drop.add_theme_constant_override("outline_size", maxi(2, int(px * EDGE)))
	_drop.position = Vector2(0, px * 0.03)
	_core = _layer(px)
	set_text(text)
	set_colors(Color.WHITE, Color("#ffb020"))


func set_text(text: String) -> void:
	if text == _core.text and size != Vector2.ZERO:  # (asked every frame: shaping it again is slow)
		return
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
	if _core_color == core and _glow_color == glow:
		return
	_core_color = core
	_glow_color = glow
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
