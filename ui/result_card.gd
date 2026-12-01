class_name ResultCard
extends ColorRect
## The card at the end of a visit (summary or death): the story of the visit, and buttons for what
## to do next. It darkens the screen behind it and takes the mouse.

var _text: RichTextLabel
var _buttons: HBoxContainer


func _ready() -> void:
	color = Color(0.07, 0.03, 0.02, 0.85)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var sheet := PanelContainer.new()
	var style := UiKit.box(Color("#4a0f0b"), 6, Vector4(30, 16, 30, 16))
	if UiKit.edges:
		style.border_color = Color(0.91, 0.69, 0.29, 0.55)
		style.set_border_width_all(1)
	sheet.add_theme_stylebox_override("panel", style)
	center.add_child(sheet)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	sheet.add_child(col)
	_text = UiKit.rich(col, 14, 600)
	_text.mouse_filter = Control.MOUSE_FILTER_STOP
	_text.add_theme_font_override("normal_font", UiKit.cjk())
	_text.add_theme_font_override("bold_font", UiKit.SERIF)
	_buttons = HBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 12)
	col.add_child(_buttons)


## buttons: [[label, Callable], ...]; the first has the focus
func open(bbcode: String, buttons: Array) -> void:
	_text.text = bbcode
	for c in _buttons.get_children():
		c.queue_free()
	var first: Button = null
	for b in buttons:
		var btn := Button.new()
		btn.text = "  " + str(b[0]) + "  "
		btn.custom_minimum_size = Vector2(0, 46)
		btn.add_theme_font_size_override("font_size", 17)
		btn.pressed.connect(b[1])
		_buttons.add_child(btn)
		if first == null:
			first = btn
	visible = true
	if first:
		first.grab_focus.call_deferred()


## E presses the first button (the way on), as it goes on from the tutorial's pauses
func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_E):
		return
	get_viewport().set_input_as_handled()
	if _buttons.get_child_count() > 0:
		(_buttons.get_child(0) as Button).pressed.emit()
