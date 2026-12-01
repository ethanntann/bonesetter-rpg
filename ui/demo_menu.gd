class_name DemoMenu
extends CanvasLayer
## A developer's tool for showing one mechanic at a time (a dev log, a bug report, a tuning session).
## F1 opens a list of the game's mechanics over a paused game; picking one stages it (the game's own
## `stage` sets the table for that mechanic alone) and puts a caption up: what it is, what to do to see
## it, and which files it lives in. F2 hides the caption for a clean recording. The game can add
## developer keys of its own (keys: for the main game, F3 / F4 / F5 hold the patient calmer or
## tenser); what such a key answers is shown as a note under the caption.
##
## It's only the screen: the list of mechanics and how each is staged belong to the game that makes it
## (game/main_demos.gd). Each demo is a
## dictionary: {title, try (what to do), code (where it lives)}. docs/FEATURES.md is the same list
## with more words.

const INK := Color("#f6ead6")
const GOLD := Color("#e8b04a")
const FAINT := Color("#c9b08f")
const ROW := 31.0                        # the height a demo's button takes in the list, with its gap (pixels)
const HEADROOM := 150.0                  # screen height kept for the list's heading, its frame and a margin (pixels)
const FONT := 15

var _demos: Array
var _stage: Callable                     # (index: int): set the table for that demo
var _keys: Dictionary                    # the game's own developer keys: physical keycode -> Callable() -> String (a note to show, "" for none)
var _backdrop: ColorRect
var _list: PanelContainer
var _columns: HBoxContainer              # the demos' buttons, in as many columns as it takes to fit the screen's height
var _caption: PanelContainer
var _title: Label
var _try: Label
var _code: Label
var _note: Label                         # what the game's own developer key last answered
var _mouse_was := Input.MOUSE_MODE_CAPTURED


## demos: [{title, try, code}, ...]; stage: called with the index of the one picked; keys: the
## game's own developer keys (see _keys)
func _init(demos: Array, stage: Callable, keys := {}) -> void:
	_demos = demos
	_stage = stage
	_keys = keys
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS          # (the list is used while the game is paused)


func _ready() -> void:
	_build_caption()
	_build_list()


func is_open() -> bool:
	return _list.visible


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.physical_keycode == KEY_F1:
		_show_list(not _list.visible)
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_F2 and not _list.visible:
		_caption.visible = not _caption.visible and _title.text != ""
		get_viewport().set_input_as_handled()
	elif _keys.has(event.physical_keycode) and not _list.visible:
		_note.text = _keys[event.physical_keycode].call()
		_note.visible = _note.text != ""
		_caption.visible = _note.visible or _title.text != ""
		get_viewport().set_input_as_handled()
	elif _list.visible and event.is_action_pressed("ui_cancel"):     # (Esc closes the list, not the game's own menu)
		_show_list(false)
		get_viewport().set_input_as_handled()


func _build_list() -> void:
	_backdrop = ColorRect.new()                      # dims the game and takes any click that misses the list
	_backdrop.color = Color(0.03, 0.01, 0.01, 0.55)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.visible = false
	add_child(_backdrop)
	_list = PanelContainer.new()
	_list.add_theme_stylebox_override("panel", UiKit.box(Color(0.08, 0.03, 0.02, 0.96), 8, Vector4(18, 14, 18, 14)))
	_list.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_list.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_list.grow_vertical = Control.GROW_DIRECTION_BOTH
	_list.visible = false
	add_child(_list)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	_list.add_child(col)
	UiKit.label(col, 20, GOLD, UiKit.SERIF).text = "Show one mechanic"
	UiKit.label(col, 13, FAINT).text = "F1 or Esc closes this  ·  F2 hides the caption while you record"
	_columns = HBoxContainer.new()
	_columns.add_theme_constant_override("separation", 14)
	col.add_child(_columns)


## lay the demos' buttons out in columns, top to bottom then across, as many columns as it takes
## for the list to fit the height of the screen as it is now
func _lay_out() -> void:
	for old in _columns.get_children():
		_columns.remove_child(old)
		old.queue_free()
	var room := get_viewport().get_visible_rect().size.y - HEADROOM
	var rows := maxi(4, int(room / ROW))
	var column: VBoxContainer = null
	for i in _demos.size():
		if i % rows == 0:
			column = VBoxContainer.new()
			column.add_theme_constant_override("separation", 4)
			_columns.add_child(column)
		var b := Button.new()
		b.text = "%d.  %s" % [i + 1, _demos[i].title]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", FONT)
		b.pressed.connect(_pick.bind(i))
		column.add_child(b)
	_list.reset_size()                               # (shrink back to fit, then stay centred)
	_list.set_anchors_and_offsets_preset(Control.PRESET_CENTER)


func _build_caption() -> void:
	_caption = PanelContainer.new()
	_caption.add_theme_stylebox_override("panel", UiKit.box(Color(0.08, 0.03, 0.02, 0.82), 6, Vector4(14, 8, 14, 10)))
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_caption.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_caption.offset_top = 12.0
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.visible = false
	add_child(_caption)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.add_child(col)
	_title = UiKit.label(col, 20, GOLD, UiKit.SERIF)
	_try = UiKit.label(col, 15, INK)
	_code = UiKit.label(col, 12, FAINT)
	_note = UiKit.label(col, 15, GOLD)
	_note.visible = false
	for l: Label in [_try, _code]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(620, 0)


## open: the game stops under the list and the mouse is yours; closed: both go back as they were
func _show_list(on: bool) -> void:
	if on == _list.visible or (on and get_tree().paused):    # (not over the game's own menu)
		return
	if on:
		_lay_out()
		_mouse_was = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = _mouse_was
	get_tree().paused = on
	_backdrop.visible = on
	_list.visible = on


func _pick(i: int) -> void:
	_show_list(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED         # (staged, you're back in the game whatever was up before)
	_stage.call(i)
	var demo: Dictionary = _demos[i]
	_title.text = demo.title
	_try.text = demo.try
	_code.text = demo.code
	_note.visible = false
	_caption.visible = true
