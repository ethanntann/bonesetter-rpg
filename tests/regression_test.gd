extends Node
## Regression test: plays through every feature of the game with scripted hands and prints PASS /
## FAIL per check, then quits (exit code = number of failures). Run tests/regression.tscn (F6 in
## the editor, or `godot --path . res://tests/regression.tscn`). It drives the game through its own
## internals, so if you rename something it reads, update it here too.
## It is in named parts (_parts), and tests/run_tests.ps1 runs them: -Only one,two for just those, or
## all of them shared out between a few copies side by side.
var g: Treatment
var passed := 0
var failed: Array[String] = []
var _seed := SEED
var _next_tap := 0.0
var _beat_done := -1
var _shoving := false                    # the scripted hands' aim past a stop counts as shoving at it (only for the check about that)
var _seen := {}                          # things noticed while working a joint


var _lying_y := 0.0                          # how high their back lay before they were turned face down


## the same random patients every run, so a failure shows every time (BONESETTER_SEED picks others)
const SEED := 1


func _ready() -> void:
	_seed = int(OS.get_environment("BONESETTER_SEED")) if OS.has_environment("BONESETTER_SEED") else SEED
	seed(_seed)
	Tutorial.words_file = "res://tests/tutorial_text_fixture.json"   # (fixed words to test against: the game's own file is edited freely)
	print("SEED ", _seed)
	g = get_parent()
	g.hands.reach = 100.0
	_run.call_deferred()


func _check(what: String, ok: bool, detail := "") -> void:
	if ok:
		passed += 1
		print("PASS  ", what)
	else:
		failed.append(what)
		print("FAIL  ", what, "  ", detail)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while not cond.call() and t < timeout:
		await get_tree().process_frame
		t += get_process_delta_time()
	return cond.call()


func _visit(key: String, kinds: Array, need: int, cracks: Vector2i, body := "") -> void:
	var p := PatientGenerator.make(0)
	if body != "":
		p.body = body
	p.pool.assign([key])
	p.problem_count = 1
	p.talk = "specific"
	p.need_reflexes = need
	p.reflex_kinds.assign(kinds)
	p.cracks = cracks
	p.shift_chance = 0.0
	p.frail = 1.0
	p.dislocation_chance = 0.0
	p.lets_go = false                          # (every joint has its reflex, unless a check is about letting go without one)
	p.two_way_chance = 0.0                     # one stuck way per joint, so one set of cracks frees it
	p.threshold = 0.3
	p.hard = 0.9
	g.begin_visit(p)
	await _until(func(): return not g.records.is_empty() and g.patient.is_settled(), 6.0)


## hold a dislocated joint at its stop, `side` across it, pulling (Space, in the band) or not
func _pull(j: Joint, w: StuckWall, side: float, done: Callable, timeout: float, follow := false) -> bool:
	var t := 0.0
	while not done.call() and t < timeout:
		await get_tree().process_frame
		t += get_process_delta_time()
		if w.done:
			break
		g.patient.set_target(j.key, w.angles_at(w.at_now(g.tension) + 0.3, w.line if follow else side))   # (follow: stay with the line as it swings home)
		g.tension = 0.0
		if g.reflex != null:
			_seen.reflex_any = true
		Input.action_release("press")
		if j.at_wall and g.press < _hold_to(w):
			Input.action_press("press")
	Input.action_release("press")
	return done.call()


## set your pin for the joint you hold, as you would have before taking hold: on its best spot, or
## under your hand if you're leaning on a spot (the game doesn't place it for you)
func _pin() -> void:
	var h := g.hands
	var spot: Vector3 = h.grip_point() if h.leaning() else g.patient.pin_spots(h.main_joint())[0]
	h._pin_here(BodyAim.part_near(g.patient, spot), spot)


## set one hand on a spot (a pin), then the other on top of it
func _stack_hands(spot: Vector3) -> void:
	var h := g.hands
	if h.is_holding():
		h.let_go()
	h._pin_here(BodyAim.part_near(g.patient, spot), spot)
	Input.action_press("grab")
	if h.grab_onto_pin():
		h.player.holding_limb = true
		h.grabbed.emit(h.main_joint())


func _grab(part: String) -> void:
	var h := g.hands
	if h.is_holding():
		h.let_go()
	var c: Dictionary = g.patient.caps[part]
	Input.action_press("grab")
	if h.grab_part(part, (c.pa as Vector3).lerp(c.pb, 0.5) + Vector3.UP * float(c.r)):
		h.player.holding_limb = true
		h.grabbed.emit(h.main_joint())


func _release() -> void:
	g.hands.let_go()
	g.hands.unpin()
	Input.action_release("grab")


## work joint `key` (held, pressed into its stop) until done() is true, answering whatever reflex comes
func _work(key: String, done: Callable, timeout: float) -> bool:
	var t := 0.0
	_next_tap = 0.0
	_beat_done = -1
	while not done.call() and t < timeout:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		var j := g.patient.get_joint(key)
		var w := j.open_wall()
		if w == null:
			break
		var tg := j.tg.duplicate()
		for d in w.dir.size():
			tg[d] = w.dir[d] * (w.at_now(g.tension) + 0.3)
		g.patient.set_target(key, tg)
		if not _shoving:
			w.shove = 0.0                            # (aiming past the stop every frame isn't shoving at it: that's only how these hands hold it there)
		g.tension = 0.0
		_notice(j, w)
		var r := g.reflex
		Input.action_release("press")
		if r and not r.done:
			_seen["reflex_" + r.kind] = true
			_answer(r, t)
		elif w.ready:
			g.slash_now(true)
		elif j.at_wall and g.press < _hold_to(w):  # hold Space to press, easing off before too rough
			Input.action_press("press")
	Input.action_release("press")
	return done.call()


## hands on the mid-back: lean (hold Space in the band, nothing else) until done() is true
func _lean(w: StuckWall, done: Callable, timeout: float) -> bool:
	var t := 0.0
	while not done.call() and t < timeout:
		await get_tree().process_frame
		t += get_process_delta_time()
		g.tension = 0.0
		if g.reflex != null:
			_seen.thrust_reflex = true
		if g.press < _hold_to(w):
			Input.action_press("press")
		else:
			Input.action_release("press")
	return done.call()


## lean until it's ready, then thrust on a breath out. The flick is handled a frame after it's made,
## and the breath can turn in that frame (then it's braced, as it should be): so lean and try again
func _thrust_out(j: Joint, w: StuckWall) -> void:
	for attempt in 4:
		if not j.is_stuck():
			return
		await _lean(w, func(): return w.primed and g.thrust.on_out_breath() and sin(g.breathing._phase) < -0.3, 20.0)
		g._flick_dir = Vector2.DOWN if attempt % 2 == 0 else Vector2.UP
		g.slash_now(true)
		await _until(func(): return not j.is_stuck(), 1.0)


## where to keep the pressure: between where the spot gives (with this pin and tension) and too rough
func _hold_to(w: StuckWall) -> float:
	var give := StuckRules.give_press(w, g.profile, g.tension, 1.0)
	return give + (StuckRules.rough_press(w, g.profile) - give) * 0.6


func _answer(r: Reflex, t: float) -> void:
	if r is BreathReflex:
		var next: int = r.hits.find(0)
		if next >= 0 and next != _beat_done and r.t >= r.beats[next]:
			_beat_done = next
			g.tap_space()
	elif r is PullReflex:
		if r.cued and t >= _next_tap:
			_next_tap = t + 0.07
			g.tap_space()
	elif r is SpasmReflex:
		if r.slack_at >= 0.0:                    # it went slack: slash now
			g.slash_now(true)


func _notice(j: Joint, w: StuckWall) -> void:
	if g.rules.strain_max > 0.3:
		_seen.strain = true
	if g.breathing.held() > 0.5:
		_seen.held_breath = true
	if g.records[j.key].touched:
		_seen.touched = true
	var skin: Array = g.patient.looks.skin_spot(j.key)
	if not skin.is_empty() and float(skin[6]) > 0.3:
		_seen.inflamed = true
	if not skin.is_empty() and float(skin[5]) > 0.2:
		_seen.flush = true
	if g.range_readout.arc_reading() > 0.1:
		_seen.arc = true
	if g.range_readout.other_side(j.key, w.dir) > 0.1:
		_seen.ghost = true
	var marks: Dictionary = g.range_readout.marks()
	if marks.has("stuck") and absf(marks.stuck - w.at_now(g.tension)) < 0.001:
		_seen.mark_stuck = true
	if marks.has("ghost"):
		_seen.mark_ghost = true
		if marks.has("stuck") and marks.ghost > j.natural_end(w.dir) + 0.001:   # (once the stop is found the arc measures along the stuck way: before that, along wherever the limb is)
			_seen.ghost_past_end = true
	if j.natural_end(w.dir) > w.at_now(g.tension):
		_seen.natural_end_beyond_stop = true
	if w.ready:
		_seen.ready = true


## the parts, in order: each starts with a fresh patient, so any can run alone (BONESETTER_ONLY, below)
func _parts() -> Dictionary:
	return {"start": _part_start,
		"day": _part_day,
		"visit1": _part_visit1,
		"kinds": _part_kinds,
		"poorpin": _part_poorpin,
		"drag": _part_drag,
		"sidepin": _part_sidepin,
		"slash": _part_slash,
		"dislocation": _part_dislocation,
		"showing": _part_showing,
		"music": _part_music,
		"reflexes": _part_reflexes,
		"modesty": _part_modesty,
		"small": _part_small,
		"steady": _part_steady,
		"bodies": _part_bodies,
		"hurting": _part_hurting,
		"midback": _part_midback,
		"arms": _part_arms,
		"lowback": _part_lowback,
		"faceup": _part_faceup,
		"pelvis": _part_pelvis,
		"hip": _part_hip,
		"anywhere": _part_anywhere,
		"opening": _part_opening,
		"tutorial": _tutorial_run}


## run the parts asked for: all of them, or only those named in the environment variable BONESETTER_ONLY
## ("modesty,tutorial"; tests/run_tests.ps1 -Only), each with its own fixed seed, so a part goes the same alone as
## with the rest
func _run() -> void:
	await _wait(0.5)
	var parts := _parts()
	var only: Array = Array(OS.get_environment("BONESETTER_ONLY").split(",", false)) if OS.has_environment("BONESETTER_ONLY") else parts.keys()
	for n: String in only:
		if not parts.has(n):
			_check("there is a part called \"%s\" (they are: %s)" % [n, ", ".join(parts.keys())], false)
			continue
		seed(_seed + hash(n))
		_seen.clear()
		var t0 := Time.get_ticks_msec()             # (real time: how long it took to run, not game time)
		await (parts[n] as Callable).call()
		_release()
		Input.action_release("press")
		print("PART  ", n, " ", snappedf((Time.get_ticks_msec() - t0) / 1000.0, 0.1), " s")
	_report()


# ---------------- the parts ----------------

func _part_start() -> void:
	_check("sounds: the cut cracks and grunts and the made pops and crackles are all found, and no moan is left",
		Sfx._streams.crack.size() == 7 and Sfx._streams.pop.size() == 8 and Sfx._streams.crackle.size() == 6 and Sfx._streams.voice_man.size() == 5 and Sfx._streams.voice_woman.size() == 9
		and not str(Sfx.RECORDED).contains("Moan"), "%s" % [Sfx._streams.keys()])
	_check("babble: a blip for every letter", Sfx._letters.size() == 26)


## the day at court
func _part_day() -> void:
	_check("the game opens on its title screen, with nobody on the table yet", g.ui.is_title_shown() and g.phase == Treatment.Phase.WAITING)
	var day := CourtDay.new()
	day.begin()
	var day_first := day.profile()
	var day_last := CourtDay.make(CourtDay.DAY[-1])
	_check("the day: five patients, made by hand; the first is Bo, for practice (the lessons: one shoulder, the breath, always a reflex), the last is the Emperor (a shoulder out, two hurts kill)",
		day.count() == 5 and day.spec().get("tutorial", false) and not day_first.lets_go and Array(day_first.pool) == ["arm-1"] and Array(day_first.reflex_kinds) == ["breath"]
		and day_last.emperor and day_last.dislocation_chance == 1.0 and day_last.harm_limit == 2, "%s / %s" % [day_first.pool, day_last.pool])
	var outcomes := [day.done_visit(true, 120), day.done_visit(false, -40), day.done_visit(true, 90), day.done_visit(true, 100)]
	_check("the day: a death is counted and the day goes on; the Emperor walking out wins it, ranked by the day's merit",
		outcomes == ["next", "next", "next", "next"] and day.deaths == 1 and day.spec().get("emperor", false) and day.done_visit(true, 300) == "won" and day.merit == 570 and CourtDay.rank(day.merit) == "Apprentice", str(outcomes))
	day.begin()
	day.done_visit(false, 0)
	_check("the day: two deaths before the Emperor and you're dismissed", day.done_visit(false, 0) == "dismissed" and not day.active)
	day.begin()
	day.at = day.count() - 1
	_check("the day: the Emperor dying on your table ends it", day.done_visit(false, 0) == "executed")


## visit 1
func _part_visit1() -> void:
	await _visit("arm1", ["breath"], 1, Vector2i(2, 2))
	_check("visit 1: patient with a stuck left shoulder", g.problems() == ["arm1"])
	var bub := g.ui._bubble
	g.say("Hello, healer. Is it bad?")
	await get_tree().process_frame
	var part_way := bub.writing() and bub._text.visible_characters < bub._text.text.length()
	await _until(func(): return not bub.writing(), 3.0)
	_check("babble: a line is written out a letter at a time, then shown whole; their voice pitched to them", part_way and not bub.writing() and bub._text.visible_characters == -1 and Sfx.babble_pitch > 0.5 and Sfx.babble_pitch < 1.6,
		"part way %s, pitch %.2f" % [part_way, Sfx.babble_pitch])
	g.exclaim("Agh!", true, 1.0)
	await get_tree().process_frame
	_check("babble: a sound they can't help comes all at once, unspoken (it has its grunt)", not bub.writing() and bub._text.visible_characters == -1)
	await _wait(0.8)
	_check("guarding posture: the stuck shoulder is shrugged", g.patient.posture.shrug("Left").x > 0.2)
	_check("to-do list names it", g.ui.todo_text().to_lower().contains("shoulder"))
	var w := g.patient.get_joint("arm1").open_wall()
	w.left = 2                                   # exactly two cracks (a spot without room for both gets fewer)
	w.total = 2

	# a developer's keys hold the patient calmer or tenser, to compare the two
	g._demos.set_tension(MainDemos.TENSION_STEP * 3.0)
	await _wait(0.4)
	_check("demo keys: tension set by the developer is held there, and a tense body's stop comes sooner", absf(g.tension - 0.75) < 0.001 and w.at_now(g.tension) < w.at - 0.05, "tension %.2f, stop %.2f of %.2f" % [g.tension, w.at_now(g.tension), w.at])
	g._demos.free_tension()
	g.tension = 0.0

	# a joint lying at an end of its range when you take hold can't be forced past it by the first movement of your hand
	var straight := g.patient.get_joint("elbow-1")
	straight.a[0] = straight.lim[0].x + 0.01     # (lying straight: a hand resting on the thigh can leave it a little bent)
	_grab("forearm-1")
	for n in 20:
		await get_tree().process_frame
		g.patient.set_target("elbow-1", [straight.lim[0].x - 0.5])
	_check("taking hold of a straight arm: the elbow, lying at the end of its range, isn't forced past it by pulling that way",
		straight.spared[0] == -1 and straight.overreach() <= 0.0 and g.stretch.level_of("elbow-1") <= 0.0, "spared %s, past %.3f, meter %.2f" % [straight.spared, straight.overreach(), g.stretch.level_of("elbow-1")])
	for n in 40:
		await get_tree().process_frame
		g.patient.set_target("elbow-1", [0.8])
	g.patient.set_target("elbow-1", [straight.lim[0].x - 0.5])
	_check("...but once it has been bent away from that end, a push back past it does force it", straight.spared[0] == 0 and straight.overreach() > 0.2, "spared %s, bent to %.2f, past %.3f" % [straight.spared, straight.a[0], straight.overreach()])
	g.patient.set_target("elbow-1", [0.3])
	_release()
	await _wait(0.3)

	# measuring: swing the healthy right arm the same way, so the stuck one can be compared
	_grab("uparm-1")
	var ticks_before: int = g.range_readout.last_tick_ms()
	var t := 0.0
	while t < 1.2:                               # (by time, not frames: the same at any frame rate)
		await get_tree().process_frame
		t += get_process_delta_time()
		var tg: Array[float] = []
		for d in w.dir.size():
			tg.append(w.dir[d] * 1.2 * minf(1.0, t / 0.7))
		g.patient.set_target("arm-1", tg)
	_check("range readout: the arc shows while moving a healthy arm", g.range_readout.arc_reading() > 0.3)
	_check("range arc: a healthy joint has no stuck stop marked, and the arc is never drawn small enough to lose against the limb",
		not g.range_readout.marks().has("stuck") and g.range_readout.arc_radius() >= RangeArc.MIN_RADIUS, "%s, radius %.2f" % [g.range_readout.marks(), g.range_readout.arc_radius()])
	_check("protractor ticks sounded", g.range_readout.last_tick_ms() != ticks_before)
	_check("range memory: the right arm's reach is remembered for the left", g.range_readout.other_side("arm1", w.dir) > 0.3, "wall dir %s, right arm at %s, held %s" % [w.dir, g.patient.get_joint("arm-1").a, g.hands.held])
	_release()

	# tugs: swing the neck; the stuck shoulder should flinch
	_grab("head")
	var tugged := false
	t = 0.0
	while t < 2.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		g.patient.set_target("neck", [0.8 * sin(t * 15.0)])
		tugged = tugged or g.tugs.tugged_lately("arm1")
	_check("tugs: swinging the neck tugs the stuck shoulder", tugged)
	_release()
	await _wait(0.3)

	# no pin: pressing does nothing
	_grab("uparm1")
	var aj1 := g.patient.get_joint("arm1")
	var t_np := 0.0
	while t_np < 1.2:
		await get_tree().process_frame
		t_np += get_process_delta_time()
		var tg_np := aj1.tg.duplicate()
		for d in w.dir.size():
			tg_np[d] = w.dir[d] * (w.at_now(g.tension) + 0.04)   # (just onto the stop: no strain on the joint's overstretch meter, which never drains)
		g.patient.set_target("arm1", tg_np)
		w.shove = 0.0
		g.tension = 0.0
	_check("no pin at the stop: the pin can't hold it, and they say where to hold them", g.pin_too_poor() and g.ui._bubble._text.text.contains("my shoulders"), "said: %s" % g.ui._bubble._text.text)
	g.stretch._levels.erase("arm1")
	_pin()
	await get_tree().process_frame
	_check("...and once pinned, it holds", not g.pin_too_poor())
	var at_before: float = w.at
	g.setback(true)
	await get_tree().process_frame
	_check("a setback knocks the drawn stop back on the arc (it settles where the stop really is), and the force meter clenches", g._range._arc._kick > 0.5 and g.ui._force._flinch > 0.5 or g.ui._force._flinch_waits > 0.0, "kick %.2f, meter %.2f" % [g._range._arc._kick, g.ui._force._flinch])
	_check("...a setback is only shown: the stop itself doesn't move", is_equal_approx(w.at, at_before))
	g._cool.refuse = 0.0
	g.refuse()
	_check("'not yet' is a shake, of the force meter if it's up, else the crosshair", g.ui._force._shake > 0.5 or g.ui._cross_shake > 0.5)

	# the bonesetting: grab, pin, press, reflex, crack, crack
	_release()
	await _wait(0.2)
	_grab("uparm1")
	_pin()
	_check("pinning: a hand set on the joint's best spot holds it", g.hands.has_pin() and g.hands.pin_hold("arm1") > 0.5, "hold %.2f" % g.hands.pin_hold("arm1"))
	_check("hand point follows the grip", g.hands.hand_point() != null)
	var cracked_once := await _work("arm1", func(): return w.left < 2, 20.0)
	_check("breathing reflex came", _seen.has("reflex_breath"))
	_check("pressing strains the joint", _seen.has("strain"))
	_check("found: the stuck spot is felt", _seen.has("touched"))
	_check("breathing: they hold their breath while you press", _seen.has("held_breath"))
	_check("inflammation: an inflamed patch on the pressure point", _seen.has("inflamed"))
	_check("flush: the skin flushes as you press", _seen.has("flush"))
	_check("range arc on the stuck joint", _seen.has("arc"))
	_check("ghost of the other side's reach", _seen.has("ghost"))
	_check("range arc: the other side's reach is never drawn past this joint's own end of range", not _seen.has("ghost_past_end"))
	_check("range arc: the stuck stop is marked as stuck, where it stops, and the other side's reach is drawn as its ghost", _seen.has("mark_stuck") and _seen.has("mark_ghost"), str(_seen.keys()))
	_check("natural end of range lies beyond the stuck stop", _seen.has("natural_end_beyond_stop"))
	_check("joint became ready to slash", _seen.has("ready"))
	_check("partial crack (2 cracks -> 1 left)", cracked_once and w.left == 1, "left %d" % w.left)
	_check("x-ray anatomy: the bone snapped home on the crack", g.anatomy.snapped("arm1"))
	_check("the crack's slow motion played", g.cine.is_playing() or g.cine.time_left() > 0.0)
	await _until(func(): return not g.cine.is_playing(), 5.0)
	_beat_done = -1
	_seen.erase("reflex_breath")
	var freed := await _work("arm1", func(): return w.done, 25.0)
	_check("second round: reflex, then the full crack", freed and g.cracks == 1, "cracks %d" % g.cracks)
	await _wait(1.0)
	_check("freed: the shoulder stops guarding", g.patient.posture.shrug("Left").y == 0.0, "still stuck: %s" % g.patient.get_joint("arm1").is_stuck())
	_release()
	var card := await _until(func(): return g.phase == Treatment.Phase.DONE and g.ui.is_card_shown(), 8.0)
	_check("summary card", card)

	# bone vision toggle
	g.toggle_bone_vision()
	await _wait(0.6)
	_check("bone vision on: the x-ray shows", g.bone_vision and g.patient.looks.xray() > 0.5, "xray %.2f" % g.patient.looks.xray())
	g.toggle_bone_vision()
	await _wait(0.6)
	_check("bone vision off", not g.bone_vision and g.patient.looks.xray() < 0.5)


## visits 2 and 3: the pull, then the spasm (which cracks with its own slash)
func _part_kinds() -> void:
	for kind in ["pull", "spasm"]:
		_seen.clear()
		await _visit("arm1", [kind], 1, Vector2i(1, 1))
		_check("%s visit started from the card" % kind, g.phase == Treatment.Phase.PLAY and not g.ui.is_card_shown())
		var w2 := g.patient.get_joint("arm1").open_wall()
		_grab("uparm1")
		_pin()
		var freed2 := await _work("arm1", func(): return w2.done, 30.0)
		_check("%s reflex came" % kind, _seen.has("reflex_" + kind))
		_check("%s: passed it and cracked the joint" % kind, freed2 and g.cracks == 1 and w2.reflexes_passed >= 1, "cracks %d, passed %d" % [g.cracks, w2.reflexes_passed])
		_release()


## a pin that doesn't hold: nothing gives, no reflex, the body slides
func _part_poorpin() -> void:
	_seen.clear()
	await _visit("arm1", ["breath"], 1, Vector2i(1, 1))
	var wp := g.patient.get_joint("arm1").open_wall()
	_grab("uparm1")
	g.hands.pin_action()
	_check("right-click with a limb in hand doesn't place a pin for you", not g.hands.has_pin())
	var off_spot: Vector3 = g.patient.pin_spots("arm1")[0] - (g.patient.body_axes()[1] as Vector3) * 0.2 * g.patient.size
	g.hands._pin_here("torso", off_spot)
	var lay_at := g.patient.global_position
	var leaked := false
	var tp := 0.0
	while tp < 3.0:
		await get_tree().process_frame
		tp += get_process_delta_time()
		g.patient.set_target("arm1", wp.angles_at(wp.at_now(g.tension) + 0.3, 0.0))
		wp.shove = 0.0
		g.tension = 0.0
		Input.action_press("press")
		leaked = leaked or g.rules.leaking
		if g.reflex != null:
			_seen.poor_pin_reflex = true
		if g.press > 0.5:
			Input.action_release("press")
	Input.action_release("press")
	_check("a pin too far off doesn't hold: the joint gives nothing, no reflex comes, the body slides", g.hands.has_pin() and g.hands.pin_hold("arm1") < StuckRules.FULL_PIN and wp.give < 0.02 and leaked and not _seen.has("poor_pin_reflex") and g.patient.global_position.distance_to(lay_at) > 0.01,
		"hold %.2f, give %.2f, leaked %s, slid %.3f" % [g.hands.pin_hold("arm1"), wp.give, leaked, g.patient.global_position.distance_to(lay_at)])
	_check("...and the meter says so: no pressure would be enough", StuckRules.give_press(wp, g.profile, 0.0, StuckRules.pin_holds(g.hands.pin_hold("arm1"))) > StuckRules.rough_press(wp, g.profile))
	_release()


## dragged a little past the stop, then pressing: it comes back to the stop, unhurt
func _part_drag() -> void:
	await _visit("arm1", ["breath"], 1, Vector2i(2, 2))
	var jd := g.patient.get_joint("arm1")
	var wd := jd.open_wall()
	_grab("uparm1")
	_pin()
	var dragged := 0.0
	while dragged < 6.0 and g.stretch.level_of("arm1") < 0.6 and g.pains == 0:     # shove on at the stop without pressing: the meter fills part-way
		await get_tree().process_frame
		dragged += get_process_delta_time()
		g.patient.set_target("arm1", wd.angles_at(wd.at_now(g.tension) + 0.5, 0.0))
		g.tension = 0.0
	var nearly := g.stretch.level_of("arm1")
	var past_by := wd.soft
	Input.action_press("press")                  # now press, as you should
	var pressed_for := 0.0
	while pressed_for < 1.2:
		await get_tree().process_frame
		pressed_for += get_process_delta_time()
		g.patient.set_target("arm1", wd.angles_at(wd.at_now(g.tension) + 0.5, 0.0))
		g.tension = 0.0
		if g.press > 0.32:                       # (keep it pressed, lightly: never let go)
			Input.action_release("press")
		elif g.press < 0.2:
			Input.action_press("press")
	var settled := wd.soft
	var meter_after := g.stretch.level_of("arm1")
	Input.action_release("press")
	_check("dragged part-way past a stop, then pressing: the joint comes back to its stop and that doesn't hurt them", nearly >= 0.5 and nearly < 1.0 and past_by > 0.0 and g.pains == 0 and meter_after <= nearly + 0.1 and settled < 0.01,
		"meter %.2f -> %.2f, past the stop by %.2f -> %.2f, pains %d" % [nearly, meter_after, past_by, settled, g.pains])
	_release()


## a pin beside the shoulder holds it: anywhere across the upper trunk
func _part_sidepin() -> void:
	await _visit("arm1", ["breath"], 1, Vector2i(1, 1))
	var chest: Dictionary = g.patient.caps.torso
	var across: Vector3 = g.patient.body_axes()[0]
	var by_shoulder: Vector3 = (chest.pa as Vector3).lerp(chest.pb, 0.9) + across * float(chest.r) * 0.85 + Vector3.UP * float(chest.r) * 0.45
	var other_side: Vector3 = (chest.pa as Vector3).lerp(chest.pb, 0.82) - across * float(chest.r) * 0.85 + Vector3.UP * float(chest.r) * 0.45
	var on_belly: Vector3 = (chest.pa as Vector3).lerp(chest.pb, 0.45) + Vector3.UP * float(chest.r) * 0.9
	var on_arm: Vector3 = (g.patient.caps.uparm1.pa as Vector3).lerp(g.patient.caps.uparm1.pb, 0.5)
	_check("pinning: beside the stuck shoulder, or across at the other one, holds as well as the middle of the chest; the belly or the arm itself doesn't",
		g.patient.hold_quality("arm1", by_shoulder) >= StuckRules.FULL_PIN and g.patient.hold_quality("arm1", other_side) >= StuckRules.FULL_PIN
		and g.patient.hold_quality("arm1", on_belly) < StuckRules.FULL_PIN and g.patient.hold_quality("arm1", on_arm) < StuckRules.FULL_PIN,
		"by the shoulder %.2f, the other side %.2f, belly %.2f, the arm %.2f" % [g.patient.hold_quality("arm1", by_shoulder), g.patient.hold_quality("arm1", other_side), g.patient.hold_quality("arm1", on_belly), g.patient.hold_quality("arm1", on_arm)])


## a slash too early: the limb jerks, and that isn't a hurt
func _part_slash() -> void:
	await _visit("arm1", ["breath"], 1, Vector2i(1, 1))
	var we := g.patient.get_joint("arm1").open_wall()
	_grab("uparm1")
	_pin()
	_shoving = true
	await _work("arm1", func(): return we.give > 0.15, 20.0)
	_shoving = false
	var pains_e := g.pains
	var shove_e := we.shove
	var soft_most := 0.0
	var te0 := 0.0
	while te0 < 1.8:                             # ease off Space, hand held still at the stop
		await get_tree().process_frame
		te0 += get_process_delta_time()
		soft_most = maxf(soft_most, we.soft)
	_check("easing off the pressure at the stop doesn't drag the joint past it", g.pains == pains_e and soft_most < 0.03, "pains %d -> %d, shove was %.2f, dragged %.2f past" % [pains_e, g.pains, shove_e, soft_most])
	pains_e = g.pains
	var fastest := 0.0
	for dir in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		g._flick_dir = dir
		g.slash_now(false)
		var te := 0.0
		while te < 0.7:
			g.handling.hand_moved()                  # (your hand is still moving: it was a slash)
			await get_tree().process_frame
			te += get_process_delta_time()
			fastest = maxf(fastest, g.handling.limb_speed())
	_check("a slash too early jerks the limb without hurting them", g.pains == pains_e and g.cracks == 0, "pains %d -> %d, limb speed up to %.1f m/s" % [pains_e, g.pains, fastest])
	_release()


## a dislocated shoulder: pull, line up, swing home
func _part_dislocation() -> void:
	var pd := PatientGenerator.make(0)
	pd.pool.assign(["arm1"])
	pd.problem_count = 1
	pd.talk = "specific"
	pd.shift_chance = 0.0
	pd.threshold = 0.3
	pd.hard = 0.9
	pd.frail = 1.0
	pd.dislocation_chance = 1.0
	g.begin_visit(pd)
	await _until(func(): return not g.records.is_empty() and g.patient.is_settled(), 6.0)
	var jo := g.patient.get_joint("arm1")
	var wo := jo.open_wall()
	_check("dislocation: the shoulder comes in out of its socket, hardly moving, with a line to find", wo != null and wo.out and wo.left == 1 and wo.at <= Reduction.OUT_AT + 0.001 and absf(wo.line) >= Reduction.LINE_NEAREST - 0.001 and not g.reduction.lined_up(), "" if wo == null else "at %.2f, line %.2f" % [wo.at, wo.line])
	_grab("uparm1")
	_pin()
	await _pull(jo, wo, 0.0, func(): return false, 3.0)
	_check("dislocation: pulled off the line, the muscles don't tire", g.reduction.active() and not g.reduction.lined_up() and wo.give < 0.3 and not wo.primed and g.reflex == null, "give %.2f, off line by %.2f" % [wo.give, wo.across(jo.a) - wo.line])
	var let_go := await _pull(jo, wo, wo.line, func(): return wo.primed, 25.0)
	_check("dislocation: pulled on the line, they let go, with no reflex and no flick prompt", let_go and g.reduction.lined_up() and not wo.ready and not _seen.has("reflex_any"), "give %.2f" % wo.give)
	var drifted := true
	var td := 0.0
	while td < 1.0:                              # sliding it across, and a little back off the stop as a hand does
		await get_tree().process_frame
		td += get_process_delta_time()
		g.patient.set_target("arm1", wo.angles_at(wo.at_now(g.tension) - 0.15, wo.line + 0.08 * sin(td * 6.0)))
		if td > 0.1:
			drifted = drifted and jo.at_wall and g.ui._force.visible
	_check("dislocation: held, it stays out at its stop while you slide it across: the disc stays up", drifted, "at the stop %s, disc %s" % [jo.at_wall, g.ui._force.visible])
	var pains_o := g.pains
	g._flick_dir = Vector2.UP
	g.slash_now(true)
	await _pull(jo, wo, wo.line, func(): return false, 0.3)
	_check("dislocation: a flick doesn't put it back, or hurt them", not wo.done and g.cracks == 0 and g.pains == pains_o)
	var pains_line := g.pains
	var tl := 0.0
	while tl < 2.0:                              # sliding it far past the line, hard against the edge of its range
		await get_tree().process_frame
		tl += get_process_delta_time()
		g.patient.set_target("arm1", wo.angles_at(wo.at_now(g.tension) + 0.3, signf(wo.line) * 3.0))
	_check("dislocation: sliding it about to find the line can't take it past its range or hurt them", g.pains == pains_line and g.stretch.level_of("arm1") < 0.01 and wo.soft < 0.01, "pains %d -> %d, overstretched %.2f, past stop %.2f" % [pains_line, g.pains, g.stretch.level_of("arm1"), wo.soft])
	await _pull(jo, wo, wo.line, func(): return wo.primed, 25.0)
	var line0 := wo.line
	await _pull(jo, wo, line0, func(): return false, 1.0)
	_check("dislocation: let go, the line starts to swing home, and waits when you don't follow", not wo.done and wo.line != line0 and wo.swing > 0.01 and wo.swing < 0.5 and g.reduction.swing_done() > 0.01, "line %.2f, was %.2f" % [wo.line, line0])
	for way in [-1.0, 1.0]:                      # (one side or the other is somewhere the limb can get to)
		if wo.primed:
			await _pull(jo, wo, wo.line + way * signf(line0) * (Reduction.GRABS_AT + 0.15), func(): return not wo.primed, 2.0)
	_check("dislocation: swung well off the line, the muscles grab again", not wo.primed and not wo.done and g.cracks == 0, "give %.2f" % wo.give)
	var home := await _pull(jo, wo, 0.0, func(): return wo.done, 30.0, true)
	_check("dislocation: pulled again and swung home with the line, it slides in", home and g.cracks == 1 and not jo.is_stuck(), "cracks %d, line %.2f, primed %s" % [g.cracks, wo.line, wo.primed])
	_release()
	await _until(func(): return not g.cine.is_playing(), 5.0)


## every stuck joint but the pelvis shows it before you touch it
func _part_showing() -> void:
	for shown in ["wrist1", "ankle-1", "arch", "neck", "knee1"]:
		await _visit(shown, ["breath"], 1, Vector2i(1, 1))
		await _wait(0.8)
		var gj := g.patient.get_joint(shown)
		var held_off := 0.0
		for pv in gj.posture:
			held_off = maxf(held_off, absf(pv))
		_check("%s: stuck, it's held visibly off its rest before you touch it" % shown, g.problems() == [shown] and held_off > 0.1, "problems %s, held off by %.2f rad" % [g.problems(), held_off])


## the music: one made-up melody from the find on, whatever the mechanic
func _part_music() -> void:
	_seen.clear()
	await _visit("arm1", ["breath"], 1, Vector2i(2, 2))
	var before_find := g.melody.heard.size()
	var wm := g.patient.get_joint("arm1").open_wall()
	_grab("uparm1")
	_pin()
	await _work("arm1", func(): return g.records["arm1"].touched, 10.0)
	var first_note: int = g.melody.heard[-1] if not g.melody.heard.is_empty() else -1
	_check("music: finding the stuck spot starts a melody, with one note of its own", g.melody.heard.size() == before_find + 1 and g.melody.mode != "" and g.melody.in_scale(first_note), "mode '%s', notes %s" % [g.melody.mode, g.melody.heard])
	await _work("arm1", func(): return wm.done, 40.0)
	await _wait(1.5)                             # (let the last notes sound)
	var in_key := g.melody.heard.filter(func(n: int) -> bool: return g.melody.in_scale(n) or g.melody.in_scale(n + Melody.FALL_OCTAVE))
	var kinds := {}
	for n: int in g.melody.heard:
		kinds[n] = true
	_check("music: the gives, the breaths, the reflex and both shifts all play on in that one melody's scale", g.melody.heard.size() >= 10 and in_key.size() == g.melody.heard.size() and kinds.size() >= 3 and _seen.has("reflex_breath"), "%d notes, %d in the scale, %d different, mode %s" % [g.melody.heard.size(), in_key.size(), kinds.size(), g.melody.mode])
	var closest := 9.0
	for i in range(1, g.melody.heard_at.size()):
		closest = minf(closest, g.melody.heard_at[i] - g.melody.heard_at[i - 1])
	_check("music: it is one line: no two notes ever sound together", g.melody.heard_at.size() == g.melody.heard.size() and closest >= 0.03, "the two closest notes were %.3f s apart, of %d" % [closest, g.melody.heard_at.size()])
	_check("music: the shift that frees the joint brings the melody home to its key note", posmod(g.melody.heard[-1] - g.melody.key, 12) == 0 or posmod(g.melody.heard[-2] - g.melody.key, 12) == 0, "key %d, last notes %s" % [g.melody.key, g.melody.heard.slice(-3)])
	_release()
	await _until(func(): return not g.cine.is_playing(), 5.0)

	for which in ["silk", "steppe"]:
		var leaps := 0
		var dressed := 0
		var rests := 0
		for n in 30:
			g.melody._compose(which)
			for i in range(1, g.melody._line.size()):
				if absi(g.melody._line[i] - g.melody._line[i - 1]) >= 3:
					leaps += 1
			dressed += g.melody._dress.filter(func(d: String) -> bool: return d != "").size()
			for i in range(Melody.PHRASE * 4 - 1, g.melody._line.size(), Melody.PHRASE * 4):
				if g.melody._line[i] in Melody.RESTS:
					rests += 1
		var in_range: bool = g.melody._line.all(func(s: int) -> bool: return s >= Melody.LOWEST and s <= Melody.HIGHEST)
		_check("music: a %s melody stays in range, rests at the end of each half, is ornamented, and %s" % [which, "leaps by a fifth or more often" if which == "steppe" else "moves mostly by step"],
			in_range and rests == 60 and dressed > 60 and ((leaps > 150) if which == "steppe" else (leaps < 90)),
			"in 30 melodies: %d leaps of a fifth or more, %d ornamented notes, %d of 60 halves at rest" % [leaps, dressed, rests])
	g.melody.reset()


## the tug of war can be won by ordinary hands, on any patient
func _part_reflexes() -> void:
	var most_taps := 0.0
	var least_taps := 99.0
	for visit_n in [0, 5, 10, 20, 40]:
		for roll_n in 20:
			var tug_patient := PatientGenerator.make(visit_n)
			most_taps = maxf(most_taps, PullReflex.taps_needed(tug_patient))
			least_taps = minf(least_taps, PullReflex.taps_needed(tug_patient))
	_check("tug of war: no patient needs more than seven taps a second to win (nor fewer than four)", most_taps <= 7.0 and least_taps >= 4.0, "from %.1f to %.1f taps a second" % [least_taps, most_taps])
	var tense_taps := 0.0
	for i in 40:
		tense_taps = maxf(tense_taps, PullReflex.taps_needed(PatientGenerator.make(i * 5), 1.0))
	_check("tug of war: fully tense, they pull harder, but even the hardest is still winnable (eight taps a second at most)", tense_taps > most_taps and tense_taps <= 8.0, "%.1f taps a second" % tense_taps)
	await _visit("arm1", ["breath"], 1, Vector2i(2, 2))
	var w2 := g.patient.get_joint("arm1").open_wall()
	_grab("uparm1")
	g.rules.last_ready_time = g.game_time            # (it was ready a moment ago...)
	g.shift.shift_held("arm1", Vector2.UP)           # (...and the first flick shifted it, part-way)
	g._grace_until = 0
	for i in 12:                                     # the mouse goes on moving, hard, straight after
		g._on_hand_moved(Vector2(0, -160))
		await get_tree().process_frame
	_check("one flick, one shift: the mouse moving on just after a shift doesn't shift it again", g.shifts == 1 and not w2.done and g.patient.get_joint("arm1").is_stuck(), "shifts %d, freed %s" % [g.shifts, w2.done])
	_release()
	var was_tense := g.tension
	g.tension = 0.0
	var calm_breath := Reflex.create("breath", "arm1", g.profile, g, true) as BreathReflex   # (learning: the patient's own tempo, so only the tension differs)
	g.tension = 1.0
	var tense_breath := Reflex.create("breath", "arm1", g.profile, g, true) as BreathReflex
	g.tension = was_tense
	var hop_breath := Reflex.create("breath", "arm1", g.profile, g, true) as BreathReflex
	hop_breath.t = hop_breath.beats[0]
	hop_breath._hit(0, true)
	hop_breath.t += 0.16
	var hop_data := {}
	hop_breath._fill_bar(hop_data, 0.0)
	var pops_before: int = g.ui._pops._pops.size()
	hop_breath.t = hop_breath.beats[1]
	hop_breath._hit(1, true)
	_check("breath: every beat's PERFECT shows the moment it's hit, however close together (not dropped as a repeat)", g.ui._pops._pops.size() == pops_before + 1, "%d -> %d" % [pops_before, g.ui._pops._pops.size()])
	_check("breath: a dot you hit swells and shrinks back (in place); the others don't", absf(float(hop_data.beats[0][2]) - 0.16) < 0.001 and float(hop_data.beats[1][2]) < 0.0
		and ReflexBar._pop(0.05) > 0.5 and ReflexBar._pop(0.16) < ReflexBar._pop(0.05) and ReflexBar._pop(0.3) == 0.0 and ReflexBar._pop(-1.0) == 0.0, str(hop_data.beats))
	await _visit("arm1", ["breath"], 1, Vector2i(1, 1))
	_grab("uparm1")
	_pin()
	await _work("arm1", func(): return g.reflex != null, 20.0)
	await get_tree().process_frame
	_check("reflexes: outside the lessons they're at full speed, the first you meet too", g.reflex != null and not g.reflex.learn and not g._reflexes.learning() and Engine.time_scale == 1.0, "learn %s, time %.2f" % [g.reflex.learn if g.reflex else null, Engine.time_scale])
	_release()
	_check("reflexes: a tense body fights harder (it breathes faster)", tense_breath.tense == 1.0 and calm_breath.tense == 0.0 and tense_breath.period < calm_breath.period * 0.9, "calm %.2f s, tense %.2f s" % [calm_breath.period, tense_breath.period])


## the room, and hands where they shouldn't be
func _part_modesty() -> void:
	await _visit("arm1", ["breath"], 1, Vector2i(1, 1), "woman")
	await _wait(1.5)
	var pillow := g.get_parent().get_node("Table/Pillow") as HeadPillow
	var head_now := g.patient.bone_world(g.patient.bone_index("Head"))
	_check("the pillow lies under their head, and nothing of it is solid", Vector2(pillow.global_position.x - head_now.x, pillow.global_position.z - head_now.z).length() < 0.15 and pillow.find_children("*", "CollisionShape3D", true, false).is_empty(), "pillow %s, head %s" % [pillow.global_position, head_now])
	var wall_hit := g.patient.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, 1.0, -1.0), Vector3(0, 1.0, -5.0)))
	_check("the room's far wall is solid: you can't walk out of the window", not wall_hit.is_empty() and absf((wall_hit.position as Vector3).z + 2.8) < 0.1, str(wall_hit.get("position")))
	var m_pc: Dictionary = g.patient.caps.torso
	var m_facing: Vector3 = g.patient.body_axes()[2]
	var m_across: Vector3 = g.patient.body_axes()[0]
	var m_breast: Vector3 = (m_pc.pa as Vector3).lerp(m_pc.pb, 0.66) + (m_facing * 0.85 + m_across * 0.5) * float(m_pc.r)
	var m_sternum: Vector3 = (m_pc.pa as Vector3).lerp(m_pc.pb, 0.66) + m_facing * float(m_pc.r)
	var m_upper: Vector3 = (m_pc.pa as Vector3).lerp(m_pc.pb, 0.79) + (m_facing * 0.85 + m_across * 0.5) * float(m_pc.r)
	var m_tc: Dictionary = g.patient.caps["thigh1"]
	var m_seat: Vector3 = (m_tc.pa as Vector3).lerp(m_tc.pb, 0.12) - m_facing * float(m_tc.r)
	var m_zones := [g.modesty.zone("torso", m_breast), g.modesty.zone("thigh1", m_seat), g.modesty.zone("torso", g.patient.pin_spots("arm1")[0]), g.modesty.zone("torso", g.patient.pin_spots("leg1")[0]),   # (arm1 is stuck: its spot is let off; the hips are out of the areas anyway)
		g.modesty.zone("torso", m_sternum), g.modesty.zone("torso", m_upper)]
	_check("modesty: a woman's breasts and the buttocks are private; the spots the work uses (the upper chest, the hips) aren't, nor the breastbone, nor a hold on the upper chest off its pin spot", m_zones == ["chest", "seat", "", "", "", ""], str(m_zones))
	var m_merit := g.score
	g.tension = 0.0
	g.modesty.touched("torso", m_breast)
	var m_warned: bool = g.modesty.offences == 1 and g.score == m_merit and absf(g.tension - Modesty.WARN_TENSES) < 0.01
	g.game_time += 2.0
	_grab("uparm1")
	g.modesty.touched("torso", m_breast)
	_check("modesty: the first time a warning (they tense); after that it costs merit and they knock your hands away", m_warned and g.modesty.offences == 2 and g.score == m_merit - Modesty.COST and not g.hands.is_holding(),
		"offences %d, merit %d -> %d, holding %s" % [g.modesty.offences, m_merit, g.score, g.hands.is_holding()])
	g.modesty.touched("torso", m_breast)
	_check("modesty: one action (a grab and a pin together) is one offence", g.modesty.offences == 2)
	for i in 8:
		g.game_time += 2.0
		g.modesty.touched("torso", m_breast)
		await get_tree().process_frame
	_check("modesty: however often, it tenses them only so far: no hurt, no flinch, and they don't die of it", g.phase == Treatment.Phase.PLAY and g.pains == 0 and g.flinches == 0 and g.tension > 0.5 and g.tension <= Modesty.TENSEST and g.modesty.offences == 10 and g.score == m_merit - 9 * Modesty.COST and g.modesty.fines() == 9 * Modesty.COST,
		"phase %s, pains %d, flinches %d, tension %.2f, merit %d" % [g.phase, g.pains, g.flinches, g.tension, g.score])
	await _visit("arm1", ["breath"], 1, Vector2i(1, 1), "man")
	var m_his: Vector3 = (g.patient.caps.torso.pa as Vector3).lerp(g.patient.caps.torso.pb, 0.66) + ((g.patient.body_axes()[2] as Vector3) * 0.85 + (g.patient.body_axes()[0] as Vector3) * 0.5) * float(g.patient.caps.torso.r)
	_check("modesty: a man's chest isn't private (his buttocks are); and a new visit starts clean", g.modesty.offences == 0 and g.modesty.zone("torso", m_his) == "")


## the small joints: a wrist, an ankle
func _part_small() -> void:
	for small in [["wrist1", "hand1"], ["ankle-1", "foot-1"]]:
		_seen.clear()
		await _visit(small[0], ["breath"], 1, Vector2i(1, 1))
		var ws := g.patient.get_joint(small[0]).open_wall()
		_check("%s: it comes in stuck" % small[0], ws != null and g.problems() == [small[0]], str(g.problems()))
		_grab(small[1])
		_pin()
		_check("%s: holding the %s takes hold of it" % [small[0], GameData.part_name(small[1]).to_lower()], g.hands.main_joint() == small[0], str(g.hands.held))
		var freed_small := ws != null and await _work(small[0], func(): return ws.done, 30.0)
		_check("%s: pressed, answered and shifted free" % small[0], freed_small and g.cracks == 1, "cracks %d, pin %.2f, phase %d, pains %d, holding %s, give %.2f, at_wall %s, stretch %.2f, press %.2f, size %.2f, pose %d" % [g.cracks, g.hands.pin_hold(small[0]), g.phase, g.pains, g.hands.held, ws.give if ws else -1.0, g.patient.get_joint(small[0]).at_wall, g.stretch.level_of(small[0]), g.press, g.profile.size, g.patient.pose_index()])
		_release()
		await _until(func(): return not g.cine.is_playing(), 5.0)


## an elbow held at its stop by an unsteady hand: the force meter stays up; off the stop, Space presses nothing
func _part_steady() -> void:
	await _visit("elbow-1", ["breath"], 9, Vector2i(1, 1))
	var j := g.patient.get_joint("elbow-1")
	var w := j.open_wall()
	_grab("forearm-1")
	_pin()
	Input.action_press("press")
	await _wait(0.6)
	_check("force: off its stop, holding Space presses nothing (and no meter shows)", g.press < 0.02 and not g.ui._force.visible, "press %.2f, meter %s" % [g.press, g.ui._force.visible])
	Input.action_release("press")
	var grip := g.hands._grip
	var want := Vector2.ZERO
	var t := 0.0
	while not j.at_wall and t < 4.0:
		want = Vector2.ZERO
		for c in grip._screen_columns():
			if c[0] == j:
				want += (c[2] as Vector2) * w.dir[c[1]]
		grip.drag(want.normalized() * 5.0, 1.0, 0.1)
		await get_tree().process_frame
		t += get_process_delta_time()
	var up := 0
	for i in 240:
		g.tension = 0.0
		w.give = minf(w.give, 0.4)
		grip.drag(Vector2(randf_range(-2, 2), randf_range(-2, 2)) + want.normalized() * 0.3, 1.0, 0.1)
		if g.press < 0.15:
			Input.action_press("press")
		else:
			Input.action_release("press")
		await get_tree().process_frame
		up += 1 if g.ui._force.visible or g.reflex != null else 0
	Input.action_release("press")
	_check("force: a hand that wobbles at an elbow's stop doesn't come off it (the meter stays up)", up >= 225, "%d of 240 frames" % up)
	_release()


## both bodies: a woman and a man, each built, dressed and treated
func _part_bodies() -> void:
	for body in ["woman", "man", "woman"]:
		_seen.clear()
		await _visit("arm1", ["breath"], 1, Vector2i(1, 1), body)
		var model := g.patient.character()
		_check("sounds: a %s's voice is a %s's grunts" % [body, body], Sfx.voice == body and (Sfx._streams.get("voice_" + body, []) as Array).size() >= 5, "voice %s" % Sfx.voice)
		var top_part: MeshInstance3D = model.parts().get("upperarms") if model else null
		var top_mat := top_part.get_active_material(0) as BaseMaterial3D if top_part else null
		_check("the %s: on the table as a %s, all their joints and body parts there" % [body, body],
			model != null and model.body == body and g.patient.joints.size() >= 15 and g.patient.caps.size() >= 14 and g.patient.is_settled(),
			"model %s, joints %d, parts %d" % [model.body if model else "none", g.patient.joints.size(), g.patient.caps.size()])
		_check("the %s: dressed in their own colours" % body,     # (its see-through-ness aside: the last crack's x-ray may still be fading)
			top_mat != null and Color(top_mat.albedo_color, 1.0).is_equal_approx(g.profile.look.top),
			"%s against %s" % [top_mat.albedo_color if top_mat else "no material", g.profile.look.get("top")])
		var hips := g.patient.bone_world(g.patient.bone_index("Hips"))
		var spot: Vector3 = g.patient.lie_on.global_position
		_check("the %s: lying on the table where the hips go" % body, Vector2(hips.x - spot.x, hips.z - spot.z).length() < 0.2 and absf(hips.y - spot.y) < 0.35,
			"hips %s, marker %s" % [hips, spot])
		await _wait(2.5)                             # (a knee folding under gravity crept up over a couple of seconds)
		var knees: Array = [g.patient.get_joint("knee1").a[0], g.patient.get_joint("knee-1").a[0]]
		_check("the %s: lying there, the legs lie straight (the knees don't creep up bent)" % body, absf(knees[0]) < 0.15 and absf(knees[1]) < 0.15, "knees %s rad" % [knees])
		var wb := g.patient.get_joint("arm1").open_wall()
		_grab("uparm1")
		_pin()
		var freed_b := wb != null and await _work("arm1", func(): return wb.done, 30.0)
		_check("the %s: the stuck shoulder pressed, answered and shifted free" % body, freed_b and g.cracks == 1, "cracks %d, pains %d" % [g.cracks, g.pains])
		_release()
		await _until(func(): return not g.cine.is_playing(), 5.0)


## visit 3: hurting, rolling, death
func _part_hurting() -> void:
	await _visit("arm1", ["breath"], 1, Vector2i(1, 1))
	_grab("uparm-1")
	var pains := g.pains
	var far: Array = [g.patient.get_joint("arm-1").natural_end([1.0, 0.0]) + 0.5, 0.0]
	var brief := 0.0
	while brief < 0.06:                          # a brief overshoot: the meter starts to fill...
		await get_tree().process_frame
		brief += get_process_delta_time()
		g.patient.set_target("arm-1", far)
	var filled := g.stretch.level
	g.patient.set_target("arm-1", [0.3, 0.0])
	await _wait(1.5)
	var kept := g.stretch.level_of("arm-1")
	_check("overstretch: a brief overshoot fills the joint's meter a little, nothing hurts, and it doesn't drain", filled > 0.05 and filled < 1.0 and is_equal_approx(kept, filled) and g.stretch.level == 0.0 and g.pains == pains, "filled %.2f, kept %.2f, pains %d" % [filled, kept, g.pains])
	g.profile.frail = 2.0
	var frail_fill := 0.0
	brief = 0.0
	while brief < 0.06:
		await get_tree().process_frame
		brief += get_process_delta_time()
		g.patient.set_target("arm-1", far)
	frail_fill = g.stretch.level - kept
	g.profile.frail = 1.0
	g.patient.set_target("arm-1", [0.3, 0.0])
	await _wait(1.5)
	_check("overstretch: a frail patient's meter fills faster", frail_fill > filled * 1.5 and g.pains == pains, "%.2f against %.2f" % [frail_fill, filled])
	_seen.erase("warned")
	var pushed := 0.0
	while pushed < 2.0:                          # push past it until it hurts once (twice can kill a frail patient)
		await get_tree().process_frame
		pushed += get_process_delta_time()
		if g.pains > pains:
			break
		g.patient.set_target("arm-1", [g.patient.get_joint("arm-1").natural_end([1.0, 0.0]) + 0.5, 0.0])
	_check("forcing past the natural end hurts, and the joint's meter starts again from empty", g.pains > pains and g.stretch.level_of("arm-1") < 0.2, "pains %d, meter %.2f" % [g.pains, g.stretch.level_of("arm-1")])
	_release()
	await _wait(1.6)
	_grab("torso")
	_check("back on their back: one hand on it takes hold to lever, as on any part (it never starts a lean)", g.hands.held == ["twist"] and not g.hands.leaning(), str(g.hands.held))
	_release()
	var pose := g.patient.pose_index()
	var why := "playing %s, reflex %s, rolling %s, phase %d" % [g.playing(), g.reflex != null, g.patient.is_rolling(), g.phase]
	g.roll_patient(1)
	var hands_on := 0.0
	var rose := 0.0
	var roll_t := 0.0
	var lay_y: float = g.patient.global_position.y
	var fp: FpBody = get_tree().get_first_node_in_group(FpBody.GROUP)
	while roll_t < 1.2:
		await get_tree().process_frame
		roll_t += get_process_delta_time()
		rose = maxf(rose, g.patient.global_position.y - lay_y)
		if g.patient.is_rolling() and fp.free_hands.has("Left") and fp.free_hands.has("Right"):
			var torso_mid: Vector3 = (g.patient.caps.torso.pa + g.patient.caps.torso.pb) * 0.5
			if (fp.free_hands.Left as Vector3).distance_to(torso_mid) < 0.5 and (fp.free_hands.Right as Vector3).distance_to(torso_mid) < 0.5:
				hands_on += get_process_delta_time()
	await _wait(2.5)
	_check("they turn over on the table (not lifted off it), with both your hands on them, which come off after", rose < 0.15 and hands_on > 0.6 and fp.free_hands.is_empty() and g.player.lean_over == null, "rose %.2f m, hands on for %.2fs, after: %s" % [rose, hands_on, fp.free_hands])
	_check("rolling turns them over", g.patient.pose_index() != pose, "pose %d -> %d (%s)" % [pose, g.patient.pose_index(), why])
	_grab("torso")
	_check("back on their side: gripping it twists", g.patient.pose_index() != 1 or g.hands.held == ["twist"], "pose %d, %s" % [g.patient.pose_index(), str(g.hands.held)])
	_release()
	var key: String = g.problems()[0]
	for i in g.profile.harm_limit:
		g.hurt_joint(key)
	await _until(func(): return g.death.crunched, 3.0)
	_check("death: the joint breaks", g.death.crunched)
	var dcard := await _until(func(): return g.phase == Treatment.Phase.DONE and g.ui.is_card_shown(), 8.0)
	_check("death: the black band, with their name, what they are, and the way on", dcard and g.ui._end.visible and not g.ui._card.visible and g.ui._end.text().contains(g.profile.first_name().to_upper() + " HAS DIED") and g.ui._end.button_labels() == ["Next patient", "Try again"], "%s %s" % [g.ui._end.text(), g.ui._end.button_labels()])
	g.next_patient()
	await _until(func(): return not g.records.is_empty(), 6.0)
	_check("next patient after a death", g.phase == Treatment.Phase.PLAY)

	# an arm lifted and let go comes down onto the body: it rests there, the elbow doesn't fold the forearm
	# up out of the chest (it stood in the air, twitching)
	await _visit("neck", ["breath"], 1, Vector2i(1, 1))
	var elbow := g.patient.get_joint("elbow-1")
	_grab("uparm-1")
	for i in 50:
		var lift := InputEventMouseMotion.new()
		lift.relative = Vector2(0, -5)
		Input.parse_input_event(lift)
		await get_tree().physics_frame
	_release()
	var most := -INF
	var flips := 0
	var lastd := 0.0
	var last: float = elbow.a[0]
	for i in 180:
		await get_tree().physics_frame
		most = maxf(most, elbow.a[0])
		var d: float = elbow.a[0] - last
		if absf(d) > 0.01 and absf(lastd) > 0.01 and signf(d) != signf(lastd):   # (a twitch, not settling jitter)
			flips += 1
		lastd = d
		last = elbow.a[0]
	_check("an arm let go over the body lands on it (the elbow stays down, no twitching)", most < 0.3 and flips <= 2, "elbow up to %.2f rad, %d flips" % [most, flips])


## the mid-back: the body-weight thrust
func _part_midback() -> void:
	await _visit("arch", ["breath"], 1, Vector2i(1, 1))
	_check("the mid-back comes in stuck", g.problems() == ["arch"], str(g.problems()))
	_lying_y = (g.patient.caps.torso.pa as Vector3).y
	g.patient.lie_face_down()
	await get_tree().physics_frame
	await _until(func(): return g.patient.is_settled(), 3.0)
	await _wait(0.3)
	var table_y: float = (g.patient.caps.torso.pa as Vector3).y
	g.patient.lie_face_down()                    # (again: nothing more to do)
	_check("a patient can be laid face down, still on the table", g.patient.pose_index() == 0 and absf(table_y - _lying_y) < 0.08, "pose %d, torso at %.2f, was %.2f" % [g.patient.pose_index(), table_y, _lying_y])
	var back: Dictionary = g.patient.caps.torso
	var spine_spot: Vector3 = g.patient.pin_spots("arch")[0]
	var cam := g.player.cam
	var cam_was := cam.global_transform
	cam.global_transform = Transform3D(Basis.IDENTITY, spine_spot + (g.patient.body_axes()[0] as Vector3) * 0.55 + Vector3.UP * 0.6).looking_at(spine_spot)   # (standing beside the table, looking at the middle of the back)
	var aimed: Dictionary = g.hands._aim()
	cam.global_transform = cam_was
	_check("looking at the middle of the back, your hand lands there, not on the side nearest you", aimed.get("part", "") == "torso" and (aimed.point as Vector3).distance_to(spine_spot) < 0.06, "" if aimed.is_empty() else "%s, %.3f m off" % [aimed.part, (aimed.point as Vector3).distance_to(spine_spot)])
	Input.action_press("grab")
	var side_of_back: Vector3 = (back.pa as Vector3).lerp(back.pb, 0.6) + (g.patient.body_axes()[0] as Vector3) * float(back.r)   # (reaching for the side of the upper back, as you do from beside the table)
	if g.hands.grab_part("torso", side_of_back):
		g.hands.player.holding_limb = true
		_check("face down, one hand on the back holds it where you reached, to lever: not on the spine to lean", g.hands.grip_point().distance_to(side_of_back) < 0.02 and not g.hands.leaning() and g.hands.held == ["twist"], "held %s, leaning %s" % [g.hands.held, g.hands.leaning()])
	await _wait(0.4)
	var pains_one := g.pains
	g._flick_dir = Vector2.DOWN
	g.slash_now(true)
	await _wait(0.3)
	_check("one hand on the back isn't the thrust position: you stay standing, and a flick does nothing", not g.thrust.set_up() and g.player.lean_over == null and g.pains == pains_one)
	_check("...and no force meter comes up for it", not g.ui._force.visible)
	g.hands.let_go()
	Input.action_release("grab")
	cam.global_transform = Transform3D(Basis.IDENTITY, spine_spot + (g.patient.body_axes()[0] as Vector3) * 0.55 + Vector3.UP * 0.6).looking_at(spine_spot)
	Input.action_press("grab")
	g.hands._try_grab()
	cam.global_transform = cam_was
	_check("a left-click alone on the back always takes hold to lever, with no hand set there: it never leans", g.hands.is_holding() and not g.hands.leaning() and not g.hands.stacked() and g.hands.held == ["twist"] and not g.thrust.active(), "holding %s, held %s" % [g.hands.is_holding(), g.hands.held])
	g.hands.let_go()
	Input.action_release("grab")
	var up_back: Vector3 = (back.pa as Vector3).lerp(back.pb, 0.5) + ((g.patient.body_axes()[0] as Vector3) * 0.8 + Vector3.UP * 0.6) * float(back.r)   # (low on the mid-back and off to one side: well away from where you'll click)
	g.hands._pin_here("torso", up_back)
	cam.global_transform = Transform3D(Basis.IDENTITY, spine_spot + (g.patient.body_axes()[0] as Vector3) * 0.55 + Vector3.UP * 0.6).looking_at(spine_spot)
	Input.action_press("grab")
	g.hands._try_grab()
	cam.global_transform = cam_was
	_check("a hand set anywhere on the upper back, then a left-click elsewhere on it: the second goes on top of the first", g.hands.stacked() and g.hands.held == ["arch"] and g.hands.grip_point().distance_to(up_back) < 0.02 and up_back.distance_to(spine_spot) > 0.1, "stacked %s, held %s" % [g.hands.stacked(), g.hands.held])
	g.hands.let_go()
	Input.action_release("grab")
	_stack_hands(g.patient.pin_spots("arch")[0])
	await _wait(0.2)
	_check("both hands on a spot to lean: no range arc (a thrust turns nothing)", g.range_readout.arc_reading() < 0.0)
	_check("both hands on the spot hold it, and now you lean over them", g.hands.pin_hold("arch") > 0.8 and g.thrust.set_up() and g.player.lean_over != null, "%.2f" % g.hands.pin_hold("arch"))
	var aj := g.patient.get_joint("arch")
	var aw := aj.open_wall()
	await _lean(aw, func(): return aw.primed, 12.0)
	_check("leaning alone presses the mid-back on its stop and makes it give, with no reflex", aj.at_wall and aw.primed and not _seen.has("thrust_reflex"), "at wall %s, give %.2f, press %.2f, a %.3f, stop %.3f" % [aj.at_wall, aw.give, g.press, aw.along(aj.a), aw.at])
	await _lean(aw, func(): return aw.primed and not g.thrust.on_out_breath() and sin(g.breathing._phase) > 0.5, 14.0)   # (well into a breath in: the first frame that isn't a breath out can flip back)
	var shifts_before := g.cracks
	g._flick_dir = Vector2.DOWN
	g.slash_now(true)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("a thrust on a breath in is braced: no shift, and it gives back", aj.is_stuck() and not aw.primed and g.cracks == shifts_before, "primed %s, give %.2f, set up %s, stacked %s (hands %.3f m apart), out-breath %s, flick pending %s, reflex %s, playing %s, tension %.2f, pains %d, flick dir %s" % [aw.primed, aw.give, g.thrust.set_up(), g.hands.stacked(), g.hands.pin_point().distance_to(g.hands.grip_point()), g.thrust.on_out_breath(), g._flick, g.reflex != null, g.playing(), g.tension, g.pains, g._flick_dir])
	await _thrust_out(aj, aw)
	_check("a thrust on the breath out shifts it free", not aj.is_stuck(), "primed %s, give %.2f" % [aw.primed, aw.give])
	Input.action_release("press")
	_release()
	await _until(func(): return not g.cine.is_playing(), 5.0)


## rolled face down, their arms don't lie across the back
func _part_arms() -> void:
	for way in [1, -1]:
		await _visit("arm1", ["breath"], 1, Vector2i(1, 1))
		for turn in 2:
			g.patient.roll(way)
			await _until(func(): return not g.patient.is_rolling(), 4.0)
			await _until(func(): return g.patient.is_settled(), 3.0)
			await _wait(1.0)
		var clear := 0
		var seen_cam := g.player.cam
		var seen_was := seen_cam.global_transform
		var rolled: Dictionary = g.patient.caps.torso
		for up in [0.1, 0.3, 0.7]:
			for flip in [1.0, -1.0]:                 # from either side of the table
				var spot: Vector3 = (rolled.pa as Vector3).lerp(rolled.pb, up) + Vector3.UP * float(rolled.r) * 0.9
				var from: Vector3 = spot + (g.patient.body_axes()[0] as Vector3) * 0.55 * flip + Vector3.UP * 0.6
				seen_cam.global_transform = Transform3D(Basis.IDENTITY, from).looking_at(spot)
				if g.hands._aim().get("part", "") == "torso":
					clear += 1
		seen_cam.global_transform = seen_was
		_check("rolled face down (%s), the pelvis, lower back and mid-back are all clear to put a hand on, from either side" % ("one way" if way > 0 else "the other way"), g.patient.pose_index() == 0 and clear == 6, "pose %d, %d of 6 clear" % [g.patient.pose_index(), clear])


## the lower back: also put right by a thrust, face down
func _part_lowback() -> void:
	_seen.clear()
	for attempt in 6:                            # (a short-ranged back doesn't always have room for a stuck spot: ask again)
		await _visit("bend", ["breath"], 1, Vector2i(1, 1))
		if g.problems() == ["bend"]:
			break
	g.patient.lie_face_down()
	await get_tree().physics_frame
	await _until(func(): return g.patient.is_settled(), 3.0)
	await _wait(0.3)
	var low: Dictionary = g.patient.caps.torso
	_stack_hands(g.hands.lean_spot("bend"))
	var lj := g.patient.get_joint("bend")
	var lw := lj.open_wall()
	_check("lower back: face down, a hand on the lower half of the back rests on it, the other on top", g.problems() == ["bend"] and g.hands.held == ["bend"] and g.hands.leaning() and g.hands.stacked() and g.hands.grip_point().distance_to(g.hands.lean_spot("bend")) < 0.02, "held %s, stacked %s" % [g.hands.held, g.hands.stacked()])
	await _thrust_out(lj, lw)
	_check("lower back: leaned on with no reflex, then a thrust on the breath out shifts it free", not lj.is_stuck() and g.cracks == 1 and not _seen.has("thrust_reflex"), "primed %s, give %.2f" % [lw.primed, lw.give])
	Input.action_release("press")
	_release()
	await _until(func(): return not g.cine.is_playing(), 5.0)


## face up, the spine's problems don't answer to hands on the front
func _part_faceup() -> void:
	for attempt in 6:
		await _visit("bend", ["breath"], 1, Vector2i(1, 1))
		if g.problems() == ["bend"]:
			break
	var front: Dictionary = g.patient.caps.torso
	_stack_hands((front.pa as Vector3).lerp(front.pb, 0.7) + Vector3.UP * float(front.r))
	Input.action_press("press")
	await _wait(1.0)
	Input.action_release("press")
	var fw := g.patient.get_joint("bend").open_wall()
	_check("face up, stacked hands on the chest don't work the lower back: no meter, nothing gives", g.patient.pose_index() == 2 and g.thrust.work().is_empty() and not g.ui._force.visible and fw != null and fw.give < 0.02, "pose %d, work %s, meter %s" % [g.patient.pose_index(), not g.thrust.work().is_empty(), g.ui._force.visible])
	_release()


## the pelvis: the third thrust, at the base of the spine
func _part_pelvis() -> void:
	_seen.clear()
	await _visit("pelvis", ["breath"], 1, Vector2i(1, 1))
	g.patient.lie_face_down()
	await get_tree().physics_frame
	await _until(func(): return g.patient.is_settled(), 3.0)
	await _wait(0.3)
	var base: Dictionary = g.patient.caps.torso
	var hips_were: Vector3 = g.patient.bone_world(g.patient.bone_index("Hips"))
	_stack_hands((base.pa as Vector3).lerp(base.pb, 0.08) + Vector3.UP * float(base.r))
	var pj := g.patient.get_joint("pelvis")
	var pw := pj.open_wall()
	_check("pelvis: it comes in stuck, and hands stacked at the base of the spine are on it", g.problems() == ["pelvis"] and pw != null and g.hands.held == ["pelvis"] and g.thrust.set_up(), "problems %s, held %s" % [g.problems(), g.hands.held])
	if pw != null:
		await _thrust_out(pj, pw)
	_check("pelvis: leaned on, then a thrust on the breath out shifts it free, and the body never moved with it", not pj.is_stuck() and g.cracks == 1 and g.patient.bone_world(g.patient.bone_index("Hips")).distance_to(hips_were) < 0.03, "cracks %d, hips moved %.3f" % [g.cracks, g.patient.bone_world(g.patient.bone_index("Hips")).distance_to(hips_were)])
	Input.action_release("press")
	_release()
	await _until(func(): return not g.cine.is_playing(), 5.0)


## a dislocated hip: the same reduction as a shoulder
func _part_hip() -> void:
	var ph := PatientGenerator.make(0)
	ph.pool.assign(["leg1"])
	ph.problem_count = 1
	ph.talk = "specific"
	ph.shift_chance = 0.0
	ph.threshold = 0.3
	ph.hard = 0.9
	ph.frail = 1.0
	ph.dislocation_chance = 1.0
	g.begin_visit(ph)
	await _until(func(): return not g.records.is_empty() and g.patient.is_settled(), 6.0)
	var hj := g.patient.get_joint("leg1")
	var hw := hj.open_wall()
	_check("dislocated hip: it comes in out of its socket, with a line the leg can reach", hw != null and hw.out and absf(hw.line) > 0.05, "" if hw == null else "at %.2f, line %.2f" % [hw.at, hw.line])
	if hw != null:
		_grab("thigh1")
		_pin()
		var let_go_h := await _pull(hj, hw, hw.line, func(): return hw.primed, 25.0)
		_check("dislocated hip: pulled on the line, the muscles let go", let_go_h and g.reduction.lined_up(), "give %.2f, off line %.2f" % [hw.give, hw.across(hj.a) - hw.line])
		var home_h := await _pull(hj, hw, 0.0, func(): return hw.done, 30.0, true)
		_check("dislocated hip: swung home with the line, it slides in", home_h and g.cracks == 1, "cracks %d, line %.2f" % [g.cracks, hw.line])
	_release()
	await _until(func(): return not g.cine.is_playing(), 5.0)


## a thrust anywhere: hands stacked on a spot
func _part_anywhere() -> void:
	_seen.clear()
	await _visit("arm1", ["breath"], 1, Vector2i(1, 1))
	var sj := g.patient.get_joint("arm1")
	var sw := sj.open_wall()
	var thigh: Dictionary = g.patient.caps["thigh-1"]
	_stack_hands((thigh.pa as Vector3).lerp(thigh.pb, 0.6) + Vector3.UP * float(thigh.r))
	_check("stacked hands: pinning a spot, then taking hold there, puts both hands on it to lean", g.hands.leaning() and g.hands.stacked() and g.thrust.active() and g.thrust.work().is_empty(), "held %s, leaning %s, stacked %s" % [g.hands.held, g.hands.leaning(), g.hands.stacked()])
	var pains_s := g.pains
	Input.action_press("press")
	await _wait(1.0)
	Input.action_release("press")
	_check("stacked hands: leaning on a healthy spot does no harm", g.pains == pains_s)
	g._flick_dir = Vector2.RIGHT
	g.slash_now(true)
	await _wait(0.3)
	_check("stacked hands: a flick to the side isn't a thrust", g.pains == pains_s)
	g.hands.let_go()
	Input.action_release("grab")
	_check("stacked hands: letting go lifts both hands, so a left-click alone can't stack them again", not g.hands.has_pin())
	_grab("thigh-1")
	g.hands.pin_action()
	_check("...and right-click with a hand already down doesn't add the other", not g.hands.stacked() and not g.hands.has_pin() and not g.hands.leaning())
	_release()
	_stack_hands((thigh.pa as Vector3).lerp(thigh.pb, 0.6) + Vector3.UP * float(thigh.r))
	g._flick_dir = Vector2.UP
	g.slash_now(true)
	await _wait(0.3)
	_check("stacked hands: a thrust where nothing needs one hurts them", g.pains == pains_s + 1 and g.record(g.hands.main_joint()).hurt == 1, "pains %d -> %d, under your hands: %s" % [pains_s, g.pains, g.hands.held])
	_release()
	_stack_hands(g.patient.pressure_point(sj))
	var lay: Array = sj.a.duplicate()
	await _lean(sw, func(): return false, 3.0)
	var swung := 0.0
	for i in lay.size():
		swung = maxf(swung, absf(sj.a[i] - float(lay[i])))
	_check("stacked hands: leaning on a stuck shoulder does nothing for it (it's levered, not thrust)", g.hands.held == ["arm1"] and sw.give < 0.05 and not sw.primed and swung < 0.12, "held %s, give %.2f, the arm moved %.2f" % [g.hands.held, sw.give, swung])
	await _wait(1.3)
	g._flick_dir = Vector2.DOWN
	g.slash_now(true)
	await _wait(0.3)
	_check("stacked hands: a thrust on it hurts the shoulder, and doesn't shift it", sj.is_stuck() and g.cracks == 0 and g.record("arm1").hurt == 1, "hurt %d, cracks %d" % [g.record("arm1").hurt, g.cracks])
	Input.action_release("press")
	_release()


## the day begins with its card
func _part_opening() -> void:
	_release()
	g.start_day()
	_check("beginning the day: its card first", g.ui.is_card_shown() and not g.ui.is_title_shown() and g.court.active)
	g.court.skip_lessons()
	g.next_in_day()
	await _until(func(): return not g.records.is_empty() and g.patient.is_settled(), 6.0)
	_check("skipping the lessons: the day's second patient comes straight in, Bo counted as seen", not g.tutorial.active and g.profile.display_name.begins_with("Gao") and g.court.results.size() == 1,
		"%s, results %s" % [g.profile.display_name, g.court.results])
	g.court.active = false


# ---------------- the tutorial, played through ----------------

## go on from a pause in the tutorial, if one is up (as Space would); true if one was
func _go_on() -> bool:
	if g.ui.is_explaining():
		g.ui.close_explain()
		return true
	return false


## wait for cond, going on from any pause on the way
func _tut_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while not cond.call() and t < timeout:
		await get_tree().process_frame
		t += get_process_delta_time()
		_go_on()
	return cond.call()


## work a joint (press, answer, flick) until cond, going on from any pause on the way
func _tut_work(key: String, cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while not cond.call() and t < timeout:
		if _go_on():
			await get_tree().process_frame
		var t0 := Clock.msec()
		await _work(key, func(): return cond.call() or g.ui.is_explaining(), timeout - t)
		t += (Clock.msec() - t0) / 1000.0 + 0.02
		if g.patient.get_joint(key).open_wall() == null and not cond.call():
			await get_tree().process_frame
	return cond.call()


func _tut_pin(key: String) -> void:
	var spot: Vector3 = g.patient.pin_spots(key)[0]
	g.hands._pin_here(BodyAim.part_near(g.patient, spot), spot)


## how far along the tutorial is: [part, lesson]
func _tut_at() -> Array:
	return [g.tutorial.part, g.tutorial.lesson]


func _tutorial_run() -> void:
	_seen.clear()
	g.show_title()
	await _wait(0.2)
	var title_buttons: Array = g.ui._title_screen._buttons.get_children().map(func(b): return (b as Button).text)
	_check("the title: its own page, the day, endless patients, credits and quit (the lessons are the day's first patient, not a button of their own)",
		title_buttons == ["Begin the day", "Endless", "Credits", "Quit"] and g.ui._title_screen.visible, str(title_buttons))
	g.ui._title_screen.show_credits()
	var credits_up: bool = g.ui._title_screen.credits_shown()
	g.ui._title_screen.show_menu()
	_check("the title: Credits shows its page, and Back returns", credits_up and not g.ui._title_screen.credits_shown())
	g.start_day()
	var intro: String = g.ui._card._text.get_parsed_text()
	var master_name := str(Tutorial.text().master)
	_check("the day's card: the master sends you to court in his place, signed with his name from the tutorial's words", intro.contains("the %s family" % master_name.split(" ")[-1]) and intro.strip_edges().ends_with(master_name) and intro.contains("Bo, the stable boy"), intro)
	g.next_in_day()
	await _until(func(): return g.patient.is_settled(), 6.0)
	await _until(func(): return g.ui.is_explaining(), 2.0)
	_check("the tutorial: it opens with the master pausing the game to explain, and the first lesson on the bottom bar",
		g.tutorial.active and g.ui.is_explaining() and get_tree().paused and g.ui.lesson_text().contains("W A S D") and g.profile.display_name.begins_with("Bo"),
		"explaining %s, paused %s, bar '%s'" % [g.ui.is_explaining(), get_tree().paused, g.ui.lesson_text()])
	_check("the tutorial: the bottom bar is the master talking (\"Master Tan: ...\")", g.ui.lesson_text().begins_with(str(Tutorial.text().master) + ": "), g.ui.lesson_text())
	var t_before := g.game_time
	await _wait(0.6)
	_check("the tutorial: while the master explains, the game stands still", g.game_time == t_before and get_tree().paused)
	var space := InputEventKey.new()                 # (going on with E, as a player does, and holding it a while)
	space.keycode = KEY_E
	space.physical_keycode = KEY_E
	space.pressed = true
	Input.parse_input_event(space)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("the tutorial: E goes on, and the game runs again", not get_tree().paused and not g.ui.is_explaining())
	var stood_y := g.player.global_position.y
	await _wait(0.6)
	_check("the tutorial: the E that went on from the pause does nothing in the game, held down; nor does E pin any more", g.press == 0.0 and absf(g.player.global_position.y - stood_y) < 0.02 and TutorialCard.swallowing() and not g.hands.has_pin() and not InputMap.action_get_events("pin").any(func(e): return e is InputEventKey),
		"press %.2f, rose %.2f" % [g.press, g.player.global_position.y - stood_y])
	var let_up := space.duplicate() as InputEventKey
	let_up.pressed = false
	Input.parse_input_event(let_up)
	await get_tree().process_frame
	_check("...let go, it's an ordinary key again at once (pressing it later presses)", TutorialCard._swallow == 0 and not TutorialCard.swallowing())
	# walk up
	var arm: Vector3 = ((g.patient.caps["uparm-1"].pa as Vector3) + g.patient.caps["uparm-1"].pb) * 0.5
	var stand := Vector3(arm.x + 0.15, g.player.global_position.y, arm.z + (0.6 if arm.z > 0 else -0.6))
	g.player.reset_to(Transform3D(Basis.looking_at(Vector3(arm.x - stand.x, 0, arm.z - stand.z).normalized()), stand))
	await _tut_until(func(): return _tut_at() == [0, 1], 3.0)
	_check("lesson: walking up to the table moves on to pinning, which points at the spot", _tut_at() == [0, 1], str(_tut_at()))
	await _until(func(): return g.ui.is_explaining(), 1.0)
	var pin_card := g.ui.is_explaining() and g.ui._lesson_card._spot is Vector2
	_go_on()
	_tut_pin("arm-1")
	await _tut_until(func(): return _tut_at() == [0, 2], 3.0)
	_check("lesson: a pause points at where the pin goes; pinning there moves on to taking hold", pin_card and _tut_at() == [0, 2], str(_tut_at()))
	_grab("hand-1")                                  # (anywhere on his right arm: here his hand)
	await _tut_until(func(): return _tut_at() == [0, 3], 3.0)
	_check("lesson: taking hold of the arm anywhere (his hand) works the stuck shoulder, and moves on to moving it", _tut_at() == [0, 3] and g.hands.main_joint() == "arm-1", "%s, holding %s" % [_tut_at(), g.hands.main_joint()])
	_grab("uparm-1")
	var wl := g.patient.get_joint("arm-1").open_wall()   # (before the lesson on pressing: shoved into the stop, Space held)
	Input.action_press("press")
	var tl := 0.0
	while tl < 1.0:
		await get_tree().process_frame
		if _tut_at() == [0, 3]:                      # (not the range's pause: shoving it about can finish the moving lesson; that pause is looked at below)
			_go_on()
		tl += get_process_delta_time()
		g.patient.set_target("arm-1", wl.angles_at(wl.at_now(g.tension) + 0.3, 0.0))
	var pose_was := g.patient.pose_index()
	g._on_roll_requested(1)
	await _wait(0.3)
	_check("the lessons: before pressing is taught, Space at the stop does nothing (no disc, no reflex); nor does rolling him, or jumping",
		g.press == 0.0 and g.reflex == null and not g.ui._force.visible and g.patient.pose_index() == pose_was and not g.patient.is_rolling() and not g.player.can_jump,
		"press %.2f, reflex %s, disc %s, pose %d -> %d" % [g.press, g.reflex, g.ui._force.visible, pose_was, g.patient.pose_index()])
	Input.action_release("press")
	var sweep := 0.0
	while _tut_at() == [0, 3] and sweep < 6.0:      # (moving it about, slowly)
		await get_tree().process_frame
		if _tut_at() == [0, 3]:                      # (not the range's pause, if it has just opened: that's looked at next)
			_go_on()
		sweep += get_process_delta_time()
		g.patient.set_target("arm-1", [0.5 + 0.4 * sin(sweep * 1.5), 0.2 * cos(sweep * 1.5)])
	_check("lesson: moving it about moves on to finding where it stops", _tut_at() == [0, 4], str(_tut_at()))
	var ws := g.patient.get_joint("arm-1").open_wall()
	await _until(func():
		g.patient.set_target("arm-1", ws.angles_at(ws.at_now(g.tension) + 0.3, 0.0))
		return g.ui.is_explaining(), 6.0)
	await get_tree().process_frame                  # (where it points is found as it opens)
	var range_spot: Variant = g.ui._lesson_card._spot
	var bar_now: Variant = g.range_readout.mark_point("stuck")
	var bar_on_screen: Variant = g.ui.screen_of(bar_now) if bar_now is Vector3 else null
	_check("lesson: the range's pause rings the arc's red bar (drawn over everything, out by your hand), not the joint under your pinning arm",
		g.ui._lesson_card._title.text == "The range" and range_spot is Vector2 and bar_on_screen is Vector2 and (range_spot as Vector2).distance_to(bar_on_screen) < TutorialCard.HOLE * 0.5,     # (the ring is set as it opens; the bar may still be easing into place)
		"title %s, spot %s, red bar %s" % [g.ui._lesson_card._title.text, range_spot, bar_on_screen])
	await _tut_until(func():
		g.patient.set_target("arm-1", ws.angles_at(ws.at_now(g.tension) + 0.3, 0.0))
		return _tut_at() == [0, 5], 6.0)
	_check("lesson: feeling the stop moves on to pressing (comparing sides waits for the last part)", _tut_at() == [0, 5], str(_tut_at()))
	_tut_pin("arm-1")
	var meter_card := false
	var reflex_card := false
	var flick_card := false
	var cards_seen := []
	var ignored_once := false
	var lesson_slow := false
	var ignored_held := false
	var ignored_said := ""
	var t_work := 0.0
	while _tut_at()[0] == 0 and g.phase == Treatment.Phase.PLAY and t_work < 60.0:
		var shown_at: Array = _tut_at()
		var t0 := Clock.msec()
		await _work("arm-1", func(): return g.ui.is_explaining() or g.phase != Treatment.Phase.PLAY, 60.0 - t_work)
		t_work += (Clock.msec() - t0) / 1000.0
		if g.ui.is_explaining():
			var spot: Variant = g.ui._lesson_card._spot
			await get_tree().process_frame          # (where it points is found as it opens)
			spot = g.ui._lesson_card._spot
			cards_seen.append([shown_at, _tut_at(), spot, g.ui._force.visible, g.ui._lesson_card._title.text, g.ui.impact_playing() or g.cine.is_playing()])
			var title: String = g.ui._lesson_card._title.text
			if title == "Press":
				meter_card = spot is Vector2 and g.ui._force.visible
			elif title.begins_with("A reflex"):
				var track: Vector2 = g.ui._reflex._bar.get_global_transform() * Vector2(ReflexBar.WIDTH * 0.5, ReflexBar.TRACK_H * 0.5)
				var box := Rect2(g.ui._lesson_card._panel.global_position, g.ui._lesson_card._panel.size)
				reflex_card = spot is Rect2 and g.reflex != null and g.ui._reflex._bar.visible and (spot as Rect2).has_point(track) and (spot as Rect2).size.x >= ReflexBar.WIDTH and not box.intersects((spot as Rect2).grow(TutorialCard.RECT_PAD))
				if not ignored_once:                 # the first time, let it pass: don't answer it at all
					ignored_once = true
					_go_on()
					await get_tree().process_frame
					await get_tree().process_frame
					lesson_slow = g.reflex != null and g.reflex.learn and Engine.time_scale < 0.5
					Input.action_release("press")
					var lesson_was: Array = _tut_at()
					await _until(func(): return g.reflex == null or g.reflex.done, 12.0)
					await _wait(0.5)
					ignored_held = _tut_at() == lesson_was and not g.tutorial._passed.has("breath") and g.patient.get_joint("arm-1").is_stuck() and g.pains == 0 and g.ui.lesson_text().contains("try again")
					ignored_said = "%s -> %s, passed %s, bar '%s', pains %d" % [lesson_was, _tut_at(), g.tutorial._passed, g.ui.lesson_text(), g.pains]
					continue
			elif title == "Shift it":
				flick_card = true
			_go_on()
		if g.ui.is_card_shown():                 # (the part over; not just between one stop and the next: the reflexes pause comes right after the first shift)
			break
	_check("lesson: pressing at the stop pauses on the force disc, pointing at it", meter_card, str(cards_seen))
	_check("lessons: the reflexes are slow", lesson_slow)
	_check("lessons: a reflex let pass doesn't move the lesson on or open the joint, hurts no one, the bar says try again, and it comes again", ignored_once and ignored_held and g.tutorial._passed.has("breath"), ignored_said)
	_check("lessons: no pause opens over a shift's impact frame or camera shot", not cards_seen.any(func(c): return c[5]), str(cards_seen))
	var titles: Array = cards_seen.map(func(c): return c[4])
	_check("lesson: before the first reflex, a pause says reflexes must be handled to shift the joint", titles.has("Reflexes") and (not titles.has("A reflex: the breath") or titles.find("Reflexes") < titles.find("A reflex: the breath")), str(titles))
	_check("lesson: the reflex pauses as it starts, a box round its whole bar, the words clear of it", reflex_card, str(titles))
	_check("lessons: the first shift (part-way) comes with no reflex; the breath comes on the second, which frees it",
		g.shifts == 2 and g.cracks == 1 and g.tutorial._shown.get("breath") == [0, 1], "shifts %d, cracks %d, reflexes %s" % [g.shifts, g.cracks, g.tutorial._shown])
	_check("lesson: \"more than one try\" comes after the first shift, before the breath", titles.find("Shift it") < titles.find("Reflexes") and titles.find("Reflexes") < titles.find("A reflex: the breath"), str(titles))
	await _until(func(): return g.ui.is_card_shown(), 8.0)
	_check("lesson: the joint ready, a pause says to flick (or the flick came first, and the lesson moved on without it)", flick_card or g.ui.is_card_shown())
	var part_buttons: Array = g.ui._card._buttons.get_children().filter(func(b): return not b.is_queued_for_deletion()).map(func(b): return (b as Button).text.strip_edges())
	_check("part 1's card: only Go on (back to the menu is Esc's)", part_buttons == ["Go on"], str(part_buttons))
	_check("part 1's card: its heading, and no master's name under it", g.ui.is_card_shown() and not g.ui._card._text.get_parsed_text().contains(str(Tutorial.text().master)))
	_check("part 1: the shoulder freed, the part's card comes up (no patient's summary)",
		g.ui.is_card_shown() and g.cracks >= 1 and g.tutorial.active and g.ui._card._text.get_parsed_text().contains("First touch"),
		"card %s, cracks %d" % [g.ui.is_card_shown(), g.cracks])
	var spot_before := g.player.global_position
	g.tutorial._begin_part(1)
	await _until(func(): return not g.records.is_empty() and g.patient.is_settled(), 6.0)
	_check("part 2: the hip, and you're still standing where you were", g.problems() == ["leg-1"] and g.player.global_position.distance_to(spot_before) < 0.05, "%s, moved %.2f, paused %s, explaining %s, phase %d, settled %s, needed %s, rolling %s" % [g.problems(), g.player.global_position.distance_to(spot_before), get_tree().paused, g.ui.is_explaining(), g.phase, g.patient.is_settled(), g._problems._needed, g.patient.is_rolling()])
	await _until(func(): return g.ui.is_explaining(), 1.0)
	_go_on()
	_tut_pin("leg-1")
	_grab("thigh-1")
	var leg_free := await _tut_work("leg-1", func(): return not g.patient.get_joint("leg-1").is_stuck(), 40.0)
	_check("part 2: pinned at the hips, the pull answered, the hip freed", leg_free and _seen.has("reflex_pull"), str(_tut_at()))
	_release()
	await _until(func(): return g.ui.is_card_shown(), 8.0)
	g.tutorial._begin_part(2)
	await _until(func(): return not g.records.is_empty() and g.patient.is_settled(), 6.0)
	await _until(func(): return g.ui.is_explaining(), 1.0)
	_go_on()
	_tut_pin("knee-1")
	_grab("shin-1")
	var knee_free := await _tut_work("knee-1", func(): return not g.patient.get_joint("knee-1").is_stuck(), 40.0)
	_check("part 3: pinned at the thigh, the spasm waited out, the knee freed", knee_free and _seen.has("reflex_spasm"), str(_tut_at()))
	_release()
	await _until(func(): return g.ui.is_card_shown(), 8.0)
	_seen.clear()                                    # (from here on, no reflex should come at all)
	g.tutorial._begin_part(3)
	await _until(func(): return not g.records.is_empty() and g.patient.is_settled(), 6.0)
	await _until(func(): return g.ui.is_explaining(), 1.0)
	_go_on()
	_check("part 4: he lies on his back with his mid-back stuck, and the lesson is to roll him", g.problems() == ["arch"] and g.patient.pose_index() == 2 and _tut_at() == [3, 0], "%s pose %d" % [g.problems(), g.patient.pose_index()])
	for dir in [1, -1, 1, 1]:
		if g.patient.pose_index() == 0:
			break
		g.roll_patient(dir)
		await _tut_until(func(): return not g.patient.is_rolling() and g.patient.is_settled(), 5.0)
	await _tut_until(func(): return _tut_at() == [3, 1], 3.0)
	_check("lesson: rolled face down, on to the thrust", g.patient.pose_index() == 0 and _tut_at() == [3, 1], "pose %d %s" % [g.patient.pose_index(), _tut_at()])
	await _until(func(): return g.ui.is_explaining(), 1.0)
	_go_on()
	var aj := g.patient.get_joint("arch")
	var aw := aj.open_wall()
	_stack_hands(g.patient.pin_spots("arch")[0])
	await _lean(aw, func(): return _tut_at() == [3, 3], 6.0)
	_check("lesson: hands stacked (one step), then leaning in (the next), moves on to the thrust on the breath out", _tut_at() == [3, 3], str(_tut_at()))
	await _until(func(): return g.ui.is_explaining(), 1.0)
	_go_on()
	await _thrust_out(aj, aw)
	Input.action_release("press")
	_check("part 4: thrust on the breath out, the mid-back freed", not aj.is_stuck(), str(_tut_at()))
	_release()
	await _until(func(): return g.ui.is_card_shown(), 8.0)
	g.tutorial._begin_part(4)
	await _until(func(): return not g.records.is_empty() and g.patient.is_settled(), 6.0)
	await _until(func(): return g.ui.is_explaining(), 1.0)
	_go_on()
	var jo := g.patient.get_joint("arm-1")
	var wo := jo.open_wall()
	_check("part 5: his shoulder comes in out of its socket", wo != null and wo.out, str(g.problems()))
	_grab("uparm-1")
	_tut_pin("arm-1")
	await _pull(jo, wo, 0.0, func(): return _tut_at() == [4, 1] and g.ui.is_explaining(), 4.0)
	await get_tree().process_frame                  # (where it points is found as it opens)
	var needle_card := g.ui.is_explaining() and g.ui._lesson_card._spot is Vector2
	_go_on()
	await _pull(jo, wo, wo.line, func(): return wo.primed, 25.0)
	await _pull(jo, wo, wo.line, func(): return not jo.is_stuck() or g.ui.is_explaining(), 30.0, true)
	_go_on()
	await _pull(jo, wo, wo.line, func(): return not jo.is_stuck(), 30.0, true)
	_check("part 5: the needle's pause points at the disc; pulled steady on the line, it swings home", needle_card and not jo.is_stuck(), "%s, stuck %s" % [_tut_at(), jo.is_stuck()])
	_release()
	await _until(func(): return g.ui.is_card_shown(), 8.0)
	g.tutorial._begin_part(5)
	await _until(func(): return not g.records.is_empty() and g.patient.is_settled(), 6.0)
	await _until(func(): return g.ui.is_explaining(), 1.0)
	_go_on()
	_check("part 6: on your own, he only says where it hurts", g.profile.talk == "region" and g.problems().size() == 2, "%s %s" % [g.profile.talk, g.problems()])
	_check("part 6: it starts with finding it yourself, and pressing waits till you have", _tut_at() == [5, 0] and not g.can("press"), str(_tut_at()))
	_grab("forearm-1")                               # (the stuck elbow to its stop...)
	var we7 := g.patient.get_joint("elbow-1").open_wall()
	await _tut_until(func():
		g.patient.set_target("elbow-1", we7.angles_at(we7.at_now(g.tension) + 0.3, 0.0))
		return g.record("elbow-1").touched, 6.0)
	_check("...finding one stuck joint isn't enough on its own", _tut_at() == [5, 0], str(_tut_at()))
	_release()
	_grab("forearm1")                                # (...and the other elbow, to tell them apart)
	var sweep7 := 0.0
	while _tut_at() == [5, 0] and sweep7 < 6.0:
		await get_tree().process_frame
		_go_on()
		sweep7 += get_process_delta_time()
		g.patient.set_target("elbow1", [0.6 + 0.5 * sin(sweep7 * 1.5), 0.0])
	_check("part 6: a stuck joint found and the other side felt, you're on your own (and can press)", _tut_at() == [5, 1] and g.can("press"), str(_tut_at()))
	_release()
	for pair in [["elbow-1", "forearm-1"], ["ankle-1", "foot-1"]]:
		_tut_pin(pair[0])
		_grab(pair[1])
		await _tut_work(pair[0], func(): return not g.patient.get_joint(pair[0]).is_stuck(), 50.0)
		_release()
		await _wait(0.5)
	await _until(func(): return g.ui.is_card_shown(), 10.0)
	_check("the lessons: each reflex came once, where its lesson is, and none after the spasm", g.tutorial._shown.keys().size() <= 3 and not _seen.keys().any(func(k): return str(k).begins_with("reflex_")),
		"shown %s, seen since part 4 %s" % [g.tutorial._shown.keys(), _seen.keys()])
	var last_buttons: Array = g.ui._card._buttons.get_children().filter(func(b): return not b.is_queued_for_deletion()).map(func(b): return (b as Button).text.strip_edges())
	_check("the tutorial's last card: its one button, as the words say (\"Enter the palace\")", last_buttons == [str(Tutorial.text().last_button)], str(last_buttons))
	_check("the tutorial: all six parts done, the master sends you on", g.ui.is_card_shown() and g.ui._card._text.get_parsed_text().contains("Ready"),
		"card %s, problems left %s" % [g.ui.is_card_shown(), g.problems_left()])
	g.lessons_done()
	await get_tree().process_frame
	var bo_rows: Array = g.ui._scroll._pages._ledger.filter(func(v): return str(v[0]).begins_with("Bo"))
	_check("the ledger: Bo is in it once, for all his lessons (walked out)", bo_rows.size() == 1 and bo_rows[0][1] == true, str(g.ui._scroll._pages._ledger))
	_check("a patient comes in announced like a boss: their name, and what they are", g.ui.reveal_text() == "GAO / Imperial Guard", g.ui.reveal_text())
	await _until(func(): return not g.records.is_empty() and g.patient.is_settled(), 6.0)
	_check("the lessons over, the day goes on: Bo counts as its first patient, and the second comes in", not g.tutorial.active and g.court.active and g.court.at == 1 and g.profile.display_name.begins_with("Gao") and g.ui.lesson_text() == "",
		"at %d, %s, bar '%s'" % [g.court.at, g.profile.display_name, g.ui.lesson_text()])
	var missing := []
	Tutorial.words_file = Tutorial.TEXT_FILE        # (the game's own words this time)
	Tutorial._text = {}
	for part_i in g.tutorial._parts().size():
		for l in g.tutorial._lessons_for(part_i):
			if not (Tutorial.text().get("steps", {}) as Dictionary).has(l.id):
				missing.append(l.id)
	_check("the tutorial's words: every step has its words in data/tutorial_text.json, and every part a name", missing.is_empty() and (Tutorial.text().parts as Array).size() == g.tutorial._parts().size(), str(missing))
	_check("the case notes: the method and the harder cases, as the master taught them", ScrollPages.PAGES.size() == 6 and ScrollPages.METHOD.size() + ScrollPages.HARDER.size() == 12)
	var was_day: Array = [g.court.results, g.court.merit]
	g.court.results = [["Bo, stable boy", true, 410], ["Qiu, the Emperor", true, 365]]
	g.court.merit = 775
	g.show_day_end("won")
	await get_tree().process_frame
	var won_said := g.ui._end.text()
	_check("the day won: an imperial scroll with your rank, who you treated, and the merit", g.ui.is_card_shown() and g.ui._end._paper != null and won_said.contains("THE EMPEROR WALKS OUT LOOSE") and won_said.contains(CourtDay.rank(775)) and won_said.contains("Stable Boy") and won_said.contains("775")
		and g.ui._end.button_labels() == ["Play the day again", "Endless", "Main menu"], won_said)
	for lost: Array in [["executed", "EXECUTED AT DAWN"], ["dismissed", "DISMISSED FROM COURT"]]:
		g.show_day_end(lost[0])
		await get_tree().process_frame
		_check("the day lost (%s): the black band, with the day's patients" % lost[0], g.ui._end._paper == null and g.ui._end._band.visible and g.ui._end.text().contains(lost[1]) and g.ui._end.text().contains("Bo"), g.ui._end.text())
	var e_key := InputEventKey.new()
	e_key.physical_keycode = KEY_E
	e_key.keycode = KEY_E
	e_key.pressed = true
	Input.parse_input_event(e_key)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("the end screens: E presses the first button (the day again: its card)", not g.ui._end.visible and g.ui._card.visible and g.court.active)
	var e_up := e_key.duplicate() as InputEventKey
	e_up.pressed = false
	Input.parse_input_event(e_up)
	g.court.results = was_day[0]
	g.court.merit = was_day[1]
	g.ui._menu.open()
	var menu_has_it: bool = g.ui._menu._to_title.visible
	g.ui._menu._to_title.pressed.emit()
	await get_tree().process_frame
	_check("the Esc menu: Main menu goes back to the title screen", menu_has_it and g.ui.is_title_shown() and not g.ui.is_menu_open() and not get_tree().paused)
	g.court.active = false
	g.show_title()


func _report() -> void:
	print("REGRESSION: %d passed, %d failed %s" % [passed, failed.size(), str(failed)])
	get_tree().quit(failed.size())
