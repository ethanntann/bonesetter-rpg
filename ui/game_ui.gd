class_name GameUI
extends CanvasLayer
## Everything on screen, assembled from its widgets: the to-do list (top left), merit (top right),
## the help bar (bottom), the speech bubble, floating words, the reflex widgets, the vignette, the
## screen effects (flash, letterbox) and the result card. The game tells it what to
## show (through the functions below); each widget decides how. (The force meter is ForceMeter.)
## Who the patient is, what they said and how often each joint was hurt are not on screen: they are
## on your case notes (CaseScroll), a thing you hold up with the notes key.

## where words float, in pixels above a joint on screen (negative is up). The kanji sits highest
## (ReflexWidgets), then the big words, then the notes; the reflex bar sits below the joint.
const WORDS_Y := -125.0                  # grades, cracks, a failed reflex
const FREE := ": free"                   # how a to-do line says its joint is free (CardText)
const PAIN_IN := "Pain in the "          # how one starts when they only named the region
const CROSSHAIR_RADIUS := 3.5            # the crosshair: a dot this big (pixels)...
const CROSSHAIR_EDGE := 1.5              # ...with a black edge this wide round it
const NOTES_Y := -55.0                   # small notes: bonuses, hurts, beats, "not ready"

signal notes_opened                      ## you've started to take your case notes out (your hands leave the patient)

const POP_AGAIN := 900                   # the same floating words pop at most this often (ms)

var _cam: Camera3D
var _head_point: Callable                # -> Vector3, where the speech bubble points
var _crosshair: Control

var _hud: Control                        # everything that hides with the HUD
var _vignette: Vignette
var _popped := {}                        # floating words -> when they last popped (ms)
var _patient: PatientPanel
var _score: Label
var _tension: TensionGauge
var _help: HelpBar
var _tag: Label
var _bubble: SpeechBubble
var _reflex: ReflexWidgets
var _force: ForceMeter
var _cross_shake := 0.0                  # shake_no() on the crosshair: 1 at once, dying away
var _pops: WorldPops
var _effects: ScreenEffects
var _card: ResultCard
var _end: EndScreen
var _title_screen: TitleScreen
var _reveal: NameReveal
var _lesson: TutorialBar                 # the tutorial's line, on the bottom bar
var _lesson_card: TutorialCard           # the tutorial's pauses
var _menu: PauseMenu
var _scroll: CaseScroll                  # your case notes, held in front of the camera
var _case_hash := 0                      # what set_case last gave them
var _hurt_pips: RegEx                    # a to-do line's hurt pips (they go on the notes, not the list)
var _tags: RegEx                         # BBCode tags


func setup(cam: Camera3D, head_point: Callable, crosshair: Control) -> void:
	_cam = cam
	_head_point = head_point
	_crosshair = crosshair
	if _crosshair is ColorRect:                      # drawn as a dot (with a black edge, if UiKit.edges, so it shows on pale skin and paper too)
		var color: Color = (_crosshair as ColorRect).color
		(_crosshair as ColorRect).color = Color(color, 0.0)          # (the scene's square itself isn't drawn)
		var dot := Control.new()
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.size = _crosshair.size
		dot.draw.connect(func() -> void:
			var middle := dot.size / 2.0
			if UiKit.edges:
				dot.draw_circle(middle, CROSSHAIR_RADIUS + CROSSHAIR_EDGE, Color.BLACK, true, -1.0, true)
			dot.draw_circle(middle, CROSSHAIR_RADIUS, color, true, -1.0, true))
		_crosshair.add_child(dot)
	_scroll = CaseScroll.new()
	_cam.add_child(_scroll)
	_scroll.opened.connect(func(): notes_opened.emit())
	_hurt_pips = RegEx.create_from_string(" ?\\[color=%s\\]([●○]+)\\[/color\\]" % UiKit.HURT_PIPS)
	_tags = RegEx.create_from_string("\\[/?[a-z]+[^\\]]*\\]")


func _ready() -> void:
	layer = 5
	UiKit.lend_symbols()
	_hud = UiKit.full_rect(Control.new())
	add_child(_hud)
	_vignette = _add(_hud, Vignette.new())
	_patient = _add(_hud, PatientPanel.new())
	_build_merit()
	_help = _add(_hud, HelpBar.new())
	_tension = TensionGauge.new()                    # how tense they are: bottom centre, under the hint
	_tension.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_help.add_child(_tension)
	_lesson = TutorialBar.new()                      # (above the gauge)
	_help.add_child(_lesson)
	_help.move_child(_lesson, 0)
	_build_tag()
	_bubble = _add(_hud, SpeechBubble.new())
	_reflex = _add(_hud, ReflexWidgets.new(_screen))
	_force = _add(_hud, ForceMeter.new())
	_pops = _add(_hud, WorldPops.new(_screen))
	_effects = _add(self, ScreenEffects.new())
	_reveal = _add(self, NameReveal.new())
	_card = _add(self, ResultCard.new())
	_end = _add(self, EndScreen.new())
	_title_screen = _add(self, TitleScreen.new())
	_lesson_card = _add(self, TutorialCard.new())
	if OS.is_debug_build():
		_add(self, FpsCounter.new())                 # F3: frame rate (not in the released game)
	_menu = _add(self, PauseMenu.new())              # Esc: resume, sound, quit


func _build_merit() -> void:
	var col := UiKit.column(VBoxContainer.new(), 120)
	_hud.add_child(col)
	col.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	col.offset_left = -140.0                 # (offsets from the top right corner: `position` counts from the top left)
	col.offset_right = -20.0
	col.offset_top = 14.0
	col.offset_bottom = 14.0
	col.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_score = UiKit.label(col, 28, UiKit.GOLD, UiKit.SERIF)
	_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var caption := UiKit.label(col, 13, UiKit.MUTE)
	caption.text = "Merit"
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


## the name of what you're aiming at, by the crosshair
func _build_tag() -> void:
	_tag = UiKit.label(_hud, 13, UiKit.INK)
	_tag.visible = false
	_tag.add_theme_stylebox_override("normal", UiKit.box(Color(0, 0, 0, 0.6), 10, Vector4(8, 2, 8, 2)))


func _add(parent: Node, widget: Node) -> Node:
	parent.add_child(widget)
	return widget


# ---------------- what the game shows ----------------

func set_hud_visible(on: bool) -> void:
	_hud.visible = on
	if not on:
		_scroll.put_away()                   # (a card or a cutscene is up)
	if _crosshair:
		_crosshair.visible = on


## who is on the table and what they said was wrong: written on your case notes
func set_patient(display_name: String, mood: String, complaint: String) -> void:
	_scroll.set_patient(display_name, mood, complaint)


## the to-do list (BBCode, one line per stuck joint). The list on screen is only the parts of the
## body, crossed off once free; each joint's shifts and hurts are on your case notes (set_case)
func set_todo(bbcode: String) -> void:
	var parts: Array[String] = []                    # the parts of the body, in order...
	var open := {}                                   # ...and whether any joint of each is still stuck
	for line in bbcode.split("\n", false):
		var plain := _tags.sub(_hurt_pips.sub(line, "", true), "", true).trim_prefix("● ")
		var part := part_of(plain)
		if not open.has(part):
			parts.append(part)
			open[part] = false
		open[part] = open[part] or not plain.contains(FREE)
	_patient.set_todo("\n".join(parts.map(func(p: String) -> String:
		return p if open[p] else "[color=#8a7a66][s]%s[/s][/color]" % p)))


## the part of the body a to-do line is about: its joint's name without what's wrong with it
## ("Waist: stuck twisting to the left" -> "Waist"; "Pain in the knee" -> "Knee")
static func part_of(line: String) -> String:
	var part := line.get_slice(":", 0).get_slice(" (", 0).strip_edges()
	if part.begins_with(PAIN_IN):
		return part.trim_prefix(PAIN_IN).capitalize()
	return part


## your case notes' body, reckoning and ledger pages: the joints with something to show and the
## visit's tally so far (ScrollPages.set_case says what each holds). Call it as often as you like:
## the notes are only redrawn when something has changed
func set_case(joints: Array, tally: Dictionary) -> void:
	var now := [joints, tally].hash()
	if now != _case_hash:
		_case_hash = now
		_scroll.set_case(joints, tally)


## a visit ended: write it in your case notes' ledger
func log_visit(display_name: String, walked_out: bool, merit: int) -> void:
	_scroll.log_visit(display_name, walked_out, merit)


## write a clue down on your case notes (something they said that points somewhere)
func note(text: String) -> void:
	_scroll.note(text)


## draw the impact frame, or the case notes, once behind the title page (WarmUp)
func warm_impact(at: Vector2, looks: PatientLooks) -> void:
	_effects.impact(at, true, looks, ["bolt", "shock", "lines"])


func warm_notes(on: bool) -> void:
	_scroll.visible = on


## your case notes are out (or on their way out)
func is_notes_up() -> bool:
	return _scroll.is_up()


## how far your view closes in on your case notes right now (1 as it is .. less: closer)
func notes_zoom() -> float:
	return _scroll.zoom()


func set_score(score: int) -> void:
	_score.text = str(score)


## speak: written out and spoken a letter at a time (SpeechBubble); false: there at once, unspoken
func say(text: String, bad := false, sec := 3.6, speak := true) -> void:
	_bubble.say(text, bad, sec, speak)


## floating words that rise and fade: over a point in the world, or mid-screen when `at` is null
## (the same words again within POP_AGAIN are dropped: clicking fast doesn't pile them up; on_beat: each
## one counts, a grade per beat of a reflex, and must show the moment it's earned)
func pop(text: String, style := "gold", at: Variant = null, dy := -60.0, big := false, on_beat := false) -> void:
	var now := Clock.msec()
	if not on_beat and now - int(_popped.get(text, -POP_AGAIN)) < POP_AGAIN:
		return
	_popped[text] = now
	_pops.pop(text, style, at, dy, big, on_beat)


func flash(strength := 1.0) -> void:
	_effects.flash(strength)


## an anime impact frame on a point in the world (heavy: a full shift or a death), showing this
## patient's skeleton (looks: null for none)
func impact(at: Vector3, heavy: bool, looks: PatientLooks = null, effects: Array = ["bolt"]) -> void:
	_effects.impact(_screen(at), heavy, looks, effects)


func letterbox(on: bool) -> void:
	_effects.letterbox(on)


## buttons: [[label, Callable], ...]
func show_card(bbcode: String, buttons: Array) -> void:
	_end.visible = false
	_card.open(bbcode, buttons)


## the day won: an imperial scroll (EndScreen.open_scroll)
func show_scroll_end(data: Dictionary, buttons: Array) -> void:
	_card.visible = false
	_end.open_scroll(data, buttons)


## a patient dead, or the day lost: the black band (EndScreen.open_band)
func show_band_end(data: Dictionary, buttons: Array) -> void:
	_card.visible = false
	_end.open_band(data, buttons)


func hide_card() -> void:
	_card.visible = false
	_end.visible = false


## the title screen, with these buttons: [[label, Callable], ...]
func show_title(buttons: Array) -> void:
	_title_screen.open(buttons)


func hide_title() -> void:
	_title_screen.visible = false


func is_title_shown() -> bool:
	return _title_screen.visible


## big words across the middle of the screen for a moment: up at once, held `sec`, then fading
## who has come in, announced like a boss: their name, and what they are beneath (NameReveal)
func reveal(who: String, what: String, sec := 2.0, grand := false) -> void:
	_reveal.reveal(who, what, sec, grand)


## an impact frame is on screen (a shift's): nothing should open over it
func impact_playing() -> bool:
	return _effects._impact.visible


func reveal_text() -> String:
	return _reveal.text()


func flash_title(text: String, sec: float) -> void:
	_effects.set_title(text, 1.0)
	var tw := create_tween()
	tw.tween_interval(sec)
	tw.tween_method(func(a: float): _effects.set_title(text, a), 1.0, 0.0, 0.6)


func is_card_shown() -> bool:
	return _card.visible or _end.visible


## the Esc menu is open (the game is paused)
## where the Esc menu's "Main menu" goes
func set_to_title(go: Callable) -> void:
	_menu.to_title = go


## whether you're playing right now, so the mouse should be the game's (for the browser: PauseMenu)
func set_holds_mouse(holds: Callable) -> void:
	_menu.holds_mouse = func() -> bool: return holds.call() and not _scroll.is_up()


func is_menu_open() -> bool:
	return _menu.is_open()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("notes") and _hud.visible:
		_scroll.toggle()
	elif _scroll.is_up() and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _scroll.click(event.position):                # (a page's mark: it turns there)
			get_viewport().set_input_as_handled()
	elif _scroll.is_up() and (event.is_action_pressed("move_right") or event.is_action_pressed("move_left")):
		_scroll.turn(1 if event.is_action_pressed("move_right") else -1)     # (you can't walk while you read: the keys turn pages)


## the tutorial's line on the bottom bar: where you are, and what to do ([k]keys[/k] in gold)
func show_lesson(where: String, what: String) -> void:
	_lesson.show_lesson(where, what)


func clear_lesson() -> void:
	_lesson.clear()


func lesson_tick() -> void:
	_lesson.tick()


func lesson_text() -> String:
	return _lesson._what.get_parsed_text() if _lesson.visible else ""


## a pause in the tutorial: the game stops while the master explains, with a ring round `spot` (a
## screen point, or null). It goes on with E
func explain(title: String, body: String, spot: Variant) -> void:
	_lesson_card.open(title, body, spot)


func is_explaining() -> bool:
	return _lesson_card.is_open()


## go on from a tutorial pause (as Space would)
func close_explain() -> void:
	_lesson_card.close()


## where something on screen is, for a pause to point at: "meter" (the force disc), "reflex" (the
## reflex bar), "tension" (the gauge), "todo" (the list); null if it isn't showing
func spot_of(what: String) -> Variant:
	match what:
		"meter":
			return _force.position if _force.visible else null
		"reflex":
			return _reflex._bar.get_global_transform() * ReflexBar.AREA if _reflex._bar.visible and not _reflex._bar._d.is_empty() else null   # (the whole of it, track and call, as drawn)
		"tension":
			return _tension.get_global_rect().get_center() if _tension.is_visible_in_tree() else null
		"todo":
			return _patient.get_global_rect().position + Vector2(90, 40)
	return null


## a point in the world on screen
func screen_of(p: Vector3) -> Vector2:
	return _screen(p)


## the reflex bar under a joint ({} hides it)
func show_reflex_bar(data: Dictionary, at: Vector3) -> void:
	_reflex.show_bar(data, at)


## how hard you're pressing, as a ring around your grip: {press, need, rough} ({} hides it)
func show_force(data: Dictionary, at: Vector3) -> void:
	_force.show_data(data, _screen(at) if not data.is_empty() else Vector2.ZERO)


## a big kanji above a joint: view = [character, colour, opacity, scale]
func show_kanji(view: Array, at: Vector3) -> void:
	_reflex.show_kanji(view, at)


## the "开" open sign over a joint; strength 0..1 (0 hides it)
func show_open(strength: float, at: Vector3, now: float) -> void:
	_reflex.show_open(strength, at, now)


## the slash prompt at your hand (null hides it)
func show_slash(at: Variant, now: float, straight := false) -> void:
	_reflex.show_slash(at, now, straight)


## how tense the patient is (0 calm .. 1 flinching): the gauge at the bottom centre
func set_tension(value: float) -> void:
	_tension.set_tension(value)


## the screen edge glow (alpha = strength)
func set_vignette(c: Color) -> void:
	_vignette.modulate = c


## the name of what you're aiming at, by the crosshair ("" hides it)
func show_tag(text: String) -> void:
	_tag.visible = text != ""
	if _tag.visible:
		_tag.text = text
		_tag.position = get_viewport().get_visible_rect().size / 2.0 + Vector2(14, 14)


## the crosshair sits on your grip while you hold something, mid-screen otherwise (null)
func place_crosshair(at: Variant) -> void:
	if _crosshair == null:
		return
	var p := get_viewport().get_visible_rect().size / 2.0
	if at != null and not _cam.is_position_behind(at):
		p = _cam.unproject_position(at)
	p.x += sin(Clock.msec() * 0.07) * ForceMeter.SHAKE_PX * _cross_shake * _cross_shake
	_crosshair.position = p - _crosshair.size / 2.0


## that did nothing (not yet): the force meter jolts side to side, or the crosshair if there's no meter
func shake_no() -> void:
	if _force.visible:
		_force.shake()
	else:
		_cross_shake = 1.0


## the joint tensed back up (red: it locked up tighter): the force meter clenches
func setback(red: bool) -> void:
	_force.flinch(red)


## a world point on screen (far off-screen if it's behind you)
func _screen(p: Vector3) -> Vector2:
	if _cam == null or _cam.is_position_behind(p):
		return Vector2(-9999, -9999)
	return _cam.unproject_position(p)


func _process(dt: float) -> void:
	_cross_shake = maxf(0.0, _cross_shake - dt / ForceMeter.SHAKE_TIME)
	if _scroll:                                      # while your case notes are out, what's said about the table makes way:
		_patient.visible = not _scroll.visible       # the to-do list (it's on the notes),
		_help.visible = not _scroll.visible          # the tension gauge,
		_tag.visible = _tag.visible and not _scroll.visible   # the name of what you aim at,
		if _crosshair:                               # and the crosshair
			_crosshair.visible = _hud.visible and not _scroll.visible
	if not _head_point.is_valid():
		return
	var vs := get_viewport().get_visible_rect().size
	var s := _screen(_head_point.call())
	if s.x < -9000:
		s = Vector2(vs.x / 2, 110)
	_bubble.update(dt, s, vs)


## the patient panel's to-do list as it reads (BBCode)
func todo_text() -> String:
	return _patient.todo_text()
