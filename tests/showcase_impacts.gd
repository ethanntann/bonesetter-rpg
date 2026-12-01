extends "res://tests/regression_test.gd"
## A run-through to watch, not a test: each impact-frame effect on its own (ScreenEffects.preview),
## in slow motion, twice, on a real shift, captioned at the top of the screen; then the game's own
## choice for each kind of shift (Shift.IMPACT), slowed down and then at full speed. Run it windowed:
##   Godot --path . res://tests/showcase_impacts.tscn
## With the environment variable BONESETTER_CAPTURE set to a folder, it also saves a strip of frames of
## each one there; with BONESETTER_ONLY set to one effect's name, it shows only that one. It quits when it's done.

const EACH := [
	["bolt", "arm1", "Lightning: the shift that frees a joint."],
	["shock", "arch", "Shockwave: rings race out over the table from the hands, bending the picture."],
	["ripple", "arch", "Flesh ripple: as the ink ends, a wave runs out through their skin from your hands."],
	["ripple+plain", "arch", "Flesh ripple alone: no ink and no bones showing, the wave runs out through their skin at once."],
	["lines", "arm1", "Speed lines: hairlines rush in toward the joint for an instant."],
]
const SLOW := 0.15                       # the effects alone play this fast (of real time)
const GAP := 1.2                         # seconds between shifts, after the impact has played out
const SHOTS := [0.05, 0.2, 0.38, 0.55, 0.72, 0.9]   # when the frames of a strip are taken (shares of the impact)

var _caption: Label
var _step := 0
var _out := ""


func _run() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_out = OS.get_environment("BONESETTER_CAPTURE")
	_make_caption()
	await _wait(0.5)
	ScreenEffects.preview_speed = SLOW
	var only := OS.get_environment("BONESETTER_ONLY")          # (one effect alone, and nothing else)
	for e: Array in EACH:
		if only != "" and not only in (e[0] as String).split("+"):
			continue
		ScreenEffects.preview = (e[0] as String).split("+")
		await _set_up(e[1])
		await _caption_for(e[2])
		for i in 2:
			await _shift(e[1], false, e[0] if i == 0 else "")
	ScreenEffects.preview = []
	for speed: float in ([] if only != "" else [SLOW * 2.0, 1.0]):
		ScreenEffects.preview_speed = speed
		var how := "slowed down" if speed < 1.0 else "at full speed"
		await _set_up("arm1")
		await _caption_for("As the game plays them, %s. One of several shifts: speed lines or a shockwave, at random." % how)
		await _shift("arm1", false, "game_part" if speed < 1.0 else "")
		await _caption_for("The shift that frees the joint (%s): lightning." % how)
		await _shift("arm1", true, "game_free" if speed < 1.0 else "")
		await _set_up("arch")
		await _caption_for("A thrust through the back (%s): the flesh ripple alone." % how)
		await _shift("arch", false, "game_thrust" if speed < 1.0 else "")
	ScreenEffects.preview_speed = 1.0
	await _caption_for("That's all of them.")
	await _wait(1.5)
	ScreenEffects.preview = []
	get_tree().quit()


## a new patient with `key` stuck, and many shifts to go; for the back, face down with both hands on it
func _set_up(key: String) -> void:
	_release()
	await _visit(key, ["breath"], 1, Vector2i(9, 9))
	var j := g.patient.get_joint(key)
	j.open_wall().reflexes_passed = 9
	if key in GameData.THRUST_JOINTS:
		g.patient.lie_face_down()
		await get_tree().physics_frame
		await _until(func(): return g.patient.is_settled(), 3.0)
		_stack_hands(g.patient.pin_spots(key)[0])
	else:
		_grab("uparm1")
		_pin()
	await _wait(1.0)


## shift joint `key` now (free: the last shift), and wait for it to play out; `strip`: the name to
## save its frames under ("": none)
func _shift(key: String, free: bool, strip: String) -> void:
	var w := g.patient.get_joint(key).open_wall()
	if w == null:
		return
	if free:
		w.left = 1
	g.crack_held_wall(key)
	var frames: Array[Image] = []
	var lasts := maxf(ScreenEffects.length(free), ScreenEffects.hold(free) + Shift.RIPPLE_TIME / ScreenEffects.preview_speed)
	if "plain" in ScreenEffects.preview:
		lasts = Shift.RIPPLE_TIME / ScreenEffects.preview_speed
	if _out != "" and strip != "":
		var t0 := Clock.msec()
		for at: float in SHOTS:
			while (Clock.msec() - t0) / 1000.0 < at * lasts:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.resize(img.get_width() / 2, img.get_height() / 2)
			frames.append(img)
		_save_strip(strip.replace("+", "_"), frames)
	await _wait(lasts + GAP)


func _save_strip(name: String, frames: Array[Image]) -> void:
	var w := frames[0].get_width()
	var h := frames[0].get_height()
	var strip := Image.create(w * 3 + 8, h * 2 + 4, false, Image.FORMAT_RGBA8)
	strip.fill(Color(0.1, 0.05, 0.05))
	for i in frames.size():
		var f := frames[i]
		f.convert(Image.FORMAT_RGBA8)
		strip.blit_rect(f, Rect2i(0, 0, w, h), Vector2i((i % 3) * (w + 4), (i / 3) * (h + 4)))
	strip.save_png(_out.path_join("impact_" + name + ".png"))
	print("STRIP ", name)


func _caption_for(text: String) -> void:
	_step += 1
	_caption.text = "%d.  %s" % [_step, text]
	print(_caption.text)
	await _wait(2.0)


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
