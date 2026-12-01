class_name TitleScreen
extends Control
## The first thing you see: a page of its own, the same paper as your case notes (title_paper.gdshader),
## with the game's name and seal, and what to do: the day at court (CourtDay), endless patients, the
## credits, or quit. The credits are a page of their own (Back returns).

const NAME := "Bonesetter RPG"
const INK := Color("#2a1a12")
const FAINT := Color("#6a4a32")
const RED := Color("#a8261c")
const RULE := Color("#8a6e48")
const PAPER_SHADER := preload("res://ui/title_paper.gdshader")
## who made what the game is built from (docs/CREDITS.md): [what, by whom, the terms]
const CREDITS := [
	["Character models", "\"Rigged Characters\" by MotionStreamStudios (sketchfab.com)", "CC BY 4.0"],
	["Fonts", "Noto Serif, Cinzel, Ma Shan Zheng", "SIL Open Font License"],
]

var _buttons: VBoxContainer
var _menu: Control
var _credits: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var paper := ColorRect.new()
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = PAPER_SHADER
	paper.material = m
	add_child(paper)
	_menu = _page()
	var col: VBoxContainer = _menu.get_child(0)
	var seal := UiKit.label(col, 96, RED, UiKit.BRUSH)
	seal.text = "正骨"
	seal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var name_line := UiKit.label(col, 56, INK, UiKit.DISPLAY)
	name_line.text = NAME
	name_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_rule())
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 14)
	col.add_child(gap)
	_buttons = VBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 10)
	_buttons.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(_buttons)
	_credits = _page()
	_credits.visible = false
	var ccol: VBoxContainer = _credits.get_child(0)
	var heading := UiKit.label(ccol, 44, INK, UiKit.DISPLAY)
	heading.text = "Credits"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ccol.add_child(_rule())
	for c: Array in CREDITS:
		var what := UiKit.label(ccol, 15, RED, UiKit.DISPLAY)
		what.text = str(c[0]).to_upper()
		what.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var who := UiKit.label(ccol, 20, INK, UiKit.SERIF)
		who.text = c[1]
		who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var terms := UiKit.label(ccol, 15, FAINT, UiKit.SERIF)
		terms.text = c[2]
		terms.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var space := Control.new()
		space.custom_minimum_size = Vector2(0, 8)
		ccol.add_child(space)
	var back := _button("Back", show_menu)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ccol.add_child(back)


## a centred column on the paper
func _page() -> Control:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 8)
	center.add_child(col)
	return center


## a thin ink rule under a heading
func _rule() -> Control:
	var r := ColorRect.new()
	r.color = Color(RULE, 0.8)
	r.custom_minimum_size = Vector2(420, 2)
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return r


## a button inked on the paper: dark red, cream lettering
func _button(text: String, pressed: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(280, 48)
	btn.add_theme_font_size_override("font_size", 19)
	btn.add_theme_font_override("font", UiKit.SERIF)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var s := UiKit.box(Color("#4a0f0b") if state == "normal" else Color("#6a1a12"), 4, Vector4(16, 8, 16, 8))
		if state == "focus":
			s.draw_center = false
			s.border_color = Color("#e8b04a")
			s.set_border_width_all(2)
		btn.add_theme_stylebox_override(state, s)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(c, Color("#f6ead6"))
	btn.pressed.connect(pressed)
	return btn


## buttons: [[label, Callable], ...]; the first has the focus. Credits is added after the ways to play
func open(buttons: Array) -> void:
	for c in _buttons.get_children():
		c.queue_free()
	var all := buttons.duplicate()
	all.insert(mini(2, all.size()), ["Credits", show_credits])
	var first: Button = null
	for b in all:
		var btn := _button(str(b[0]), b[1])
		_buttons.add_child(btn)
		if first == null:
			first = btn
	visible = true
	show_menu()
	if first:
		first.grab_focus.call_deferred()


func show_menu() -> void:
	_credits.visible = false
	_menu.visible = true
	if _buttons.get_child_count() > 0:
		(_buttons.get_child(0) as Button).grab_focus.call_deferred()


func show_credits() -> void:
	_menu.visible = false
	_credits.visible = true
	var back: Button = _credits.get_child(0).get_child(_credits.get_child(0).get_child_count() - 1)
	back.grab_focus.call_deferred()


func credits_shown() -> bool:
	return visible and _credits.visible
