class_name PauseMenu
extends ColorRect
## Esc: a small menu over a paused game: Resume, Sound on / off, Controls, Quit. Esc again (or Resume)
## closes it and gives the mouse back as it was. The game starts with sound on (Sfx.START_MUTED): it's
## turned off and on here. Controls swaps the buttons for the list of keys (CONTROLS), and Back returns.

## the controls: [what you press, what it does]
const CONTROLS := [
	["W A S D", "Walk"], ["Shift", "Sprint"], ["C", "Crouch"], ["Space", "Jump (empty-handed)"],
	["Mouse", "Look; move the limb you hold"], ["Hold left-click", "Take hold of a part"],
	["Right-click", "Pin a part with your other hand"], ["Hold Space", "Press into a stuck joint"],
	["Space", "Respond to a reflex (tap, mash or let go)"], ["Flick the mouse", "Shift a joint that is ready"],
	["R / Q", "Turn them for the part you hold"], ["Tab", "Case notes (click a page mark, or A / D, to turn pages)"], ["X", "Bone vision"],
	["E", "Continue"], ["Esc", "This menu"],
]

var _sound: Button
var _resume: Button
var _to_title: Button
var to_title := Callable()               # back to the title screen (the Treatment's): "Main menu"
var _mouse_was := Input.MOUSE_MODE_CAPTURED
var holds_mouse := Callable()            # whether the game should have the mouse now (the browser can take it back)
var _had_mouse := false
var _buttons: VBoxContainer              # the menu itself...
var _controls: VBoxContainer             # ...and the controls, shown in its place


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS          # (it runs while the game is paused)
	color = Color(0.07, 0.03, 0.02, 0.7)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var sheet := PanelContainer.new()
	var style := UiKit.box(Color("#4a0f0b"), 6, Vector4(36, 20, 36, 24))
	if UiKit.edges:
		style.border_color = Color(0.91, 0.69, 0.29, 0.55)
		style.set_border_width_all(1)
	sheet.add_theme_stylebox_override("panel", style)
	center.add_child(sheet)
	var both := VBoxContainer.new()
	sheet.add_child(both)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	both.add_child(col)
	_buttons = col
	var title := UiKit.label(col, 30, UiKit.GOLD, UiKit.BRUSH)
	title.text = "正骨  Paused"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_resume = _button(col, "Resume", close)
	_sound = _button(col, "", _toggle_sound)
	_button(col, "Controls", func(): _show_controls(true))
	_to_title = _button(col, "Main menu", func():
		close()
		if to_title.is_valid():
			to_title.call())
	if not OS.has_feature("web"):
		_button(col, "Quit", func(): get_tree().quit())
	_show_sound()
	_controls = VBoxContainer.new()
	_controls.add_theme_constant_override("separation", 10)
	both.add_child(_controls)
	var heading := UiKit.label(_controls, 24, UiKit.GOLD, UiKit.SERIF)
	heading.text = "Controls"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 6)
	_controls.add_child(grid)
	for row: Array in CONTROLS:
		UiKit.label(grid, 16, UiKit.GOLD).text = row[0]
		UiKit.label(grid, 16, UiKit.INK).text = row[1]
	_button(_controls, "Back", func(): _show_controls(false))
	_show_controls(false)


func _button(parent: Control, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(220, 46)
	b.add_theme_font_size_override("font_size", 17)
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


## In a browser, Esc gives the mouse back to the page before the game sees the key: losing the mouse is
## the pause. And the browser can refuse to hand it over again straight away: a click then takes it.
func _process(_dt: float) -> void:
	if not OS.has_feature("web") or not holds_mouse.is_valid():
		return
	var has := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if _had_mouse and not has and not visible and not get_tree().paused and holds_mouse.call():
		open()
		_mouse_was = Input.MOUSE_MODE_CAPTURED
	_had_mouse = has


func _input(event: InputEvent) -> void:
	if OS.has_feature("web") and event is InputEventMouseButton and event.pressed and not visible 			and holds_mouse.is_valid() and holds_mouse.call() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if visible:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return visible


func open() -> void:
	_mouse_was = Input.mouse_mode
	_show_controls(false)
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_sound()
	_to_title.visible = to_title.is_valid()
	_resume.grab_focus.call_deferred()


func close() -> void:
	visible = false
	get_tree().paused = false
	Input.mouse_mode = _mouse_was


## the list of keys in place of the menu's buttons (or back)
func _show_controls(on: bool) -> void:
	_controls.visible = on
	_buttons.visible = not on
	if not on and visible:
		_resume.grab_focus.call_deferred()


func _toggle_sound() -> void:
	Sfx.set_muted(not Sfx.is_muted())
	_show_sound()


func _show_sound() -> void:
	if _sound:
		_sound.text = "Sound: off" if Sfx.is_muted() else "Sound: on"
