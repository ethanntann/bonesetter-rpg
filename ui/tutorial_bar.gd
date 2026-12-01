class_name TutorialBar
extends PanelContainer
## The tutorial's line on the bottom bar: which part and lesson you're on, and what to do now, with
## the keys picked out in gold. A tick shows for a moment when a lesson is done. (Tutorial fills it.)

const KEY := "#e8b04a"                   # the colour keys and buttons are written in

var _where: Label
var _what: RichTextLabel
var _tick := 0.0                         # the done tick: 1 at once, fading


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.box(Color(0.12, 0.035, 0.025, 0.82), 6, Vector4(22, 10, 22, 12)))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	_where = UiKit.label(col, 13, UiKit.MUTE, UiKit.SERIF)
	_where.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_what = UiKit.rich(col, 19, 720.0)
	_what.add_theme_font_override("normal_font", UiKit.SERIF)
	_what.add_theme_color_override("default_color", UiKit.INK)


## where you are ("Part 1 of 7 · First touch · 3 of 10") and what to do; keys go in [k]...[/k]
func show_lesson(where: String, what: String) -> void:
	_where.text = where
	_what.text = "[center]" + what.replace("[k]", "[color=%s]" % KEY).replace("[/k]", "[/color]") + "[/center]"
	visible = true


func clear() -> void:
	visible = false


## a lesson was done: a tick, for a moment
func tick() -> void:
	_tick = 1.0


func _process(dt: float) -> void:
	if _tick > 0.0:
		_tick = maxf(0.0, _tick - dt * 1.5)
		modulate = Color(1.0, 1.0, 1.0).lerp(Color(1.4, 1.25, 0.8), _tick)
