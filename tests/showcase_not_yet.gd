extends "res://tests/regression_test.gd"
## A run-through to watch, not a test: every "not yet" (a dull double knock and a shake, of the
## force meter or of the crosshair) and the two setbacks, each one captioned at the top of the
## screen and done a few times. Run it windowed:
##   Godot --path . res://tests/showcase_not_yet.tscn
## It quits when it's done.

const BETWEEN := 1.1                     # seconds between repeats of one thing
const READ := 2.2                        # seconds a caption is up before it happens

var _caption: Label
var _step := 0


func _run() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_caption()
	await _wait(0.5)

	# ---- a limb you hold
	await _visit("arm1", ["breath"], 1, Vector2i(3, 3))
	await _wait(1.0)
	var j := g.patient.get_joint("arm1")
	var w := j.open_wall()
	w.reflexes_passed = 9                        # (no reflex interrupting the show)
	_grab("uparm1")
	await _move_to(j, w, 0.5, 1.0)
	await _show("Right-click to pin while you're holding a limb: you have to let go first. The crosshair shakes.",
		func(): g.hands.pin_action())

	# ---- at the stop
	_release()
	await _wait(0.3)
	_grab("uparm1")
	_pin()
	await _move_to(j, w, w.at_now(0.0) + 0.04, 1.2)
	await _wait(0.6)
	await _show("At the stop, a flick before it's ready: it only jerks the limb. The force meter shakes.",
		func():
			g._flick_dir = Vector2.RIGHT
			g.slash_now(false), 3, func(): await _move_to(j, w, w.at_now(0.0) + 0.04, 0.5))

	# ---- the stop found, then the arm brought back from it
	await _move_to(j, w, w.at_now(0.0) * 0.5, 1.0)
	await _show("The stop's been found, but the arm isn't at it now: Space has nothing to press. The crosshair shakes.",
		func(): g.tap_space())

	# ---- setbacks
	await _move_to(j, w, w.at_now(0.0) + 0.04, 1.0)
	await _caption_for("Not a 'not yet': a setback. Ready, but you waited too long, so it tenses back up. A snap: the red stop jumps back, the white give drains, the meter clenches with a white ring.")
	for i in 2:
		w.give = 0.85
		await _hold_at(j, w, 0.8)
		w.give = StuckRules.RETENSE_GIVE
		g._on_tensed_again("arm1")
		await _hold_at(j, w, 1.4)
	await _caption_for("A fumbled reflex: it locks up tighter. The same, in red: the stop flashes and settles nearer.")
	for i in 2:
		w.give = 0.85
		await _hold_at(j, w, 0.8)
		w.tighten(0.4)
		g.setback(true)
		await _hold_at(j, w, 1.6)
	_release()

	# ---- a dislocation
	var pd := PatientGenerator.make(0)
	pd.pool.assign(["arm1"])
	pd.problem_count = 1
	pd.talk = "specific"
	pd.shift_chance = 0.0
	pd.frail = 1.0
	pd.dislocation_chance = 1.0
	g.begin_visit(pd)
	await _until(func(): return not g.records.is_empty() and g.patient.is_settled(), 6.0)
	await _wait(0.8)
	var jo := g.patient.get_joint("arm1")
	var wo := jo.open_wall()
	_grab("uparm1")
	_pin()
	await _pull(jo, wo, wo.line * 0.5, func(): return false, 1.5)
	await _caption_for("A dislocated shoulder doesn't go back with a flick: you pull it home. A flick is a 'not yet'.")
	for i in 3:
		g._flick_dir = Vector2.UP
		g.slash_now(false)
		await _pull(jo, wo, wo.line * 0.5, func(): return false, Reduction.WARN_GAP + 0.2)
	_release()

	# ---- the spine: both hands on it
	await _visit("arch", ["breath"], 1, Vector2i(3, 3))
	g.patient.lie_face_down()
	await get_tree().physics_frame
	await _until(func(): return g.patient.is_settled(), 3.0)
	await _wait(0.8)
	var ja := g.patient.get_joint("arch")
	var wa := ja.open_wall()
	_stack_hands(g.patient.pin_spots("arch")[0])
	await _wait(1.0)
	await _show("Both hands on the mid-back, but it hasn't given yet: a thrust is a 'not yet'. The meter shakes.",
		func():
			g._flick_dir = Vector2.DOWN
			g.slash_now(false), 3, func(): await _lean_some(wa, 0.4))
	await _caption_for("Leaning in until it's ready...")
	await _lean(wa, func(): return wa.primed, 15.0)
	Input.action_release("press")
	await _show("Ready, but a flick to the side isn't a thrust: straight up or down only.",
		func():
			g._flick_dir = Vector2.RIGHT
			g.slash_now(false), 2, func(): await _lean_some(wa, 0.3))
	_release()
	await _caption_for("That's all of them.")
	await _wait(2.0)
	get_tree().quit()


## put a caption up, wait for it to be read, then do `act` `times` times, BETWEEN apart (`meanwhile`
## between them, e.g. holding the limb where it was)
func _show(text: String, act: Callable, times := 3, meanwhile := Callable()) -> void:
	await _caption_for(text)
	for i in times:
		g._cool.refuse = 0.0
		act.call()
		if meanwhile.is_valid():
			await meanwhile.call()
		else:
			await _wait(BETWEEN)


func _caption_for(text: String) -> void:
	_step += 1
	_caption.text = "%d.  %s" % [_step, text]
	print(_caption.text)
	await _wait(READ)


## move the held joint along its stuck way to `angle` over `sec`
func _move_to(j: Joint, w: StuckWall, angle: float, sec: float) -> void:
	var from := w.along(j.a)
	var t := 0.0
	while t < sec:
		await get_tree().process_frame
		t += get_process_delta_time()
		var tg := j.tg.duplicate()
		var a := lerpf(from, angle, minf(1.0, t / sec))
		for d in w.dir.size():
			tg[d] = w.dir[d] * a
		g.patient.set_target(j.key, tg)
		w.shove = 0.0
		g.tension = 0.0


## keep it held just onto its stop for `sec`
func _hold_at(j: Joint, w: StuckWall, sec: float) -> void:
	await _move_to(j, w, w.at_now(0.0) + 0.04, sec)


## lean a little (Space held in the band) for `sec`, short of making it ready
func _lean_some(w: StuckWall, sec: float) -> void:
	var t := 0.0
	while t < sec:
		await get_tree().process_frame
		t += get_process_delta_time()
		g.tension = 0.0
		w.give = minf(w.give, 0.3)
		if g.press < _hold_to(w) * 0.7:
			Input.action_press("press")
		else:
			Input.action_release("press")
	Input.action_release("press")


func _make_caption() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.box(Color(0.05, 0.02, 0.02, 0.85), 6, Vector4(16, 10, 16, 12)))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.offset_top = 70.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(panel)
	_caption = Label.new()
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.custom_minimum_size = Vector2(760, 0)
	_caption.add_theme_font_size_override("font_size", 20)
	_caption.add_theme_color_override("font_color", Color("#f6ead6"))
	panel.add_child(_caption)


func _report() -> void:
	pass
