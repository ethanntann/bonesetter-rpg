class_name NameReveal
extends Control
## Who has just come in, announced like a boss: their name large in carved capitals across the middle
## of the screen, a gold rule drawn out from the centre under it, and what they are beneath ("Gao" /
## "Imperial Guard"). It comes up, holds, and fades. A grand one (the Emperor) is gold, bigger, and
## stays longer. The tutorial's parts are announced the same way ("First touch" / "Part 1 of 6").

const INK := Color("#f6ead6")
const GOLD := Color("#e8b04a")
const FAINT := Color("#c9b08f")
const SHADOW := Color(0.0, 0.0, 0.0, 0.75)
const NAME_SIZE := 64
const GRAND_SIZE := 84
const UNDER_SIZE := 24
const RULE_WIDE := 560.0                 # the rule at full length (pixels)
const RULE_GROW := 0.45                  # the rule draws out in this long (seconds)
const FADE_IN := 0.35
const FADE_OUT := 0.7
const HEIGHT := 0.4                      # its middle, down the screen (share of the height)

var _name: Label
var _under: Label
var _age := -1.0                         # seconds since it came up (-1: not showing)
var _hold := 2.0
var _grand := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name = _line(NAME_SIZE, INK, UiKit.DISPLAY)
	_under = _line(UNDER_SIZE, FAINT, UiKit.SERIF)
	visible = false


func _line(px: int, color: Color, font: Font) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", SHADOW)
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.add_theme_constant_override("shadow_outline_size", 8)
	add_child(l)
	return l


## announce `who` (big) and `what` beneath; it holds `sec` seconds after coming up
func reveal(who: String, what: String, sec := 2.0, grand := false) -> void:
	_grand = grand
	_name.text = who.to_upper()
	_under.text = what
	_name.add_theme_font_size_override("font_size", GRAND_SIZE if grand else NAME_SIZE)
	_name.add_theme_color_override("font_color", GOLD if grand else INK)
	_under.add_theme_color_override("font_color", GOLD if grand else FAINT)
	_hold = sec
	_age = 0.0
	visible = true


func is_showing() -> bool:
	return _age >= 0.0


## the words shown (for the tests)
func text() -> String:
	return "%s / %s" % [_name.text, _under.text] if is_showing() else ""


## "Gao, imperial guard" -> ["Gao", "Imperial Guard"]
static func split(display_name: String) -> Array:
	var parts := display_name.split(", ", true, 1)
	return [parts[0], (parts[1] if parts.size() > 1 else "").capitalize()]


func _process(dt: float) -> void:
	if _age < 0.0:
		return
	_age += dt
	var total := FADE_IN + _hold + FADE_OUT
	if _age >= total:
		_age = -1.0
		visible = false
		return
	var a := minf(1.0, _age / FADE_IN) * minf(1.0, (total - _age) / FADE_OUT)
	modulate.a = a
	var mid := size.y * HEIGHT
	var settle := 1.0 - minf(1.0, _age / (FADE_IN + 0.4))          # (it drifts up into place as it comes)
	_name.reset_size()
	_name.position = Vector2((size.x - _name.size.x) / 2.0, mid - _name.size.y - 8.0 + 12.0 * settle * settle)
	_under.reset_size()
	_under.position = Vector2((size.x - _under.size.x) / 2.0, mid + 14.0)
	queue_redraw()


func _draw() -> void:
	if _age < 0.0:
		return
	var grow := 1.0 - pow(1.0 - minf(1.0, _age / RULE_GROW), 3.0)
	var half := RULE_WIDE * (1.3 if _grand else 1.0) * 0.5 * grow
	var mid := Vector2(size.x / 2.0, size.y * HEIGHT + 4.0)
	var steps := 24                                                 # the rule fades out toward its ends
	for i in steps:
		var u0 := float(i) / steps
		var u1 := float(i + 1) / steps
		var c := Color(GOLD, 1.0 - u0)
		draw_line(mid + Vector2(half * u0, 0), mid + Vector2(half * u1, 0), c, 2.0)
		draw_line(mid - Vector2(half * u0, 0), mid - Vector2(half * u1, 0), c, 2.0)
	draw_circle(mid, 3.5, GOLD)
