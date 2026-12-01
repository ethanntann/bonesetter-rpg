class_name Treatment
extends Node
## The treatment: one patient visit after another. Every patient is new and random
## (PatientGenerator) with 1 to 5 stuck joints (ProblemSetter). Hold a limb against its stop and hold
## Space to press; with a good pin it gives (StuckRules). The body fights back with a reflex
## (ReflexDirector); pass it and the joint opens; slash the mouse (FlickDetector) to crack it. Each
## stuck spot takes a few cracks. Rough handling hurts; hurt one joint too often and the patient
## dies (DeathScene).
## This script is the conductor: it runs the visit (phases, cards), the scoring, hurting and cracking,
## and each frame tells the features in turn to update. The features live in their own scripts:
## Breathing, SoreSpotVoice, NeighbourTugs, Inflammation, GripFeedback, RangeReadout, BoneAnatomy,
## Melody, Shift, Handling, BodyWeightThrust, Overstretch, Reduction, RollHands.

enum Phase { WAITING, PLAY, FINISH, DYING, DONE }

const TELL_PIN_AFTER := 0.5             # at the stop with a pin that can't hold, they say where to hold them after this long (seconds)...
const TELL_PIN_AGAIN := 6.0              # ...and again at most this often while it still can't
const REFUSE_GAP := 0.35                # "not yet" (refuse) at most this often (seconds)
const PRESS_RISE := 0.75                 # holding Space builds pressure this fast (per second)...
const PRESSURE_FADE := 1.6               # ...letting go, it drains (fraction of itself per second)
const DEATH_MERIT := -60                 # merit this low and they die...
const ROLL_GAP := 1.4                    # at most one roll this often (seconds)
const WARN_MERIT := -40                  # ...and this low, they warn you

@export var patient: Patient
@export var player: Player
@export var hands: Hands
@export var crosshair: Control

var profile: PatientProfile
var visits := 0                          # patients seen so far (later ones tend to be harder)
var phase := Phase.WAITING
var score := 0
var pains := 0
var flinches := 0
var cracks := 0
var shifts := 0                          # every shift this visit, part-way ones too (cracks counts only joints freed)
var spared := 0                          # joints that let go without a reflex this visit (earning_spare)
var tension := 0.0                       # 0..1: rushing tenses them; at 1 they flinch away
var press := 0.0                         # 0..1: Space pressure (reflexes read and drain it)
var jerk := 0.0                          # how hard the body was just jolted (fades)
var game_time := 0.0                     # seconds of play, slowed with the cinematics
var records := {}                        # joint key -> JointRecord
var perfect_fx := 0.0                    # the gold kanji flash after a perfect read (fades)
var perfect_char := ""
var perfect_key := ""                    # the joint the flash is over
var bone_vision := false                 # debug: see the skeleton all the time (toggle: bone_vision action)
var reflex: Reflex:                      # the reflex under way (ReflexDirector runs them)
	get:
		return _reflexes.current if _reflexes else null

var rules: StuckRules
var ui: GameUI
var anatomy: BoneAnatomy                 # bones out of place, tight muscle, the break (in x-ray)
var _roll_hands: RollHands               # your hands on their shoulder and hip as they're turned over
var melody: Melody                       # the visit's music: one made-up line of notes that every mechanic plays on from
var shift: Shift                         # the flick that puts a ready joint right, and what follows
var handling: Handling                   # rushing a limb tenses them; wrench it and it hurts; fully tense, they flinch
var modesty: Modesty                     # hands where they shouldn't be: called out, and it costs you
var thrust: BodyWeightThrust             # hands stacked on a spot: lean your weight in, thrust on the breath out
var reduction: Reduction                 # a dislocated joint: a steady pull, lined up, swung slowly home
var stretch: Overstretch                 # forcing a joint past its end, or a stuck one past its stop: a meter that fills, then hurts

var _cine: Cinematics
var _flicks: FlickDetector
var _bad_pin_for := 0.0                 # how long you've been at a stop with a pin that can't hold it (seconds)
var court := CourtDay.new()             # the day at court being played (court.active), if any
var tutorial: Tutorial                   # "Learn the craft": the master's lessons, one thing at a time
var _demos: MainDemos                    # how each mechanic is staged for the demo menu
var _rolls: RollGuide                    # rolling them over: when the key works, and the patient leading you to it
var _visit_n := 0                         # which visit this is (things set to happen later belong to one)
var _presenter := HudPresenter.new()
var _problems: ProblemSetter
var _reflexes: ReflexDirector
var _death: DeathScene
var _breathing: Breathing
var _voice: SoreSpotVoice
var _tugs: NeighbourTugs
var _inflammation: Inflammation
var _grip: GripFeedback
var _range: RangeReadout
var _cool := {"pain": 0.0, "over_warn": 0.0, "talk": 0.0, "slide": 0.0, "spill": 0.0, "strain": 0.0, "thunk": 0.0, "refuse": 0.0, "tell_pin": 0.0}
var _pose_cooldown := 0.0
var _open_key := ""                      # the joint opened by a passed reflex...
var _open_time := 0.0                    # ...for this much longer...
var _open_max := 1.0                     # ...of this long
var _taps := 0                           # taps since last frame
var _flick := false                      # a slash since last frame...
var _flick_ready := false                # ...made while the joint was ready...
var _flick_dir := Vector2.ZERO           # ...going this way on screen
var _grace_until := 0                    # ignore the mouse until then (msec, after a crack)
var _done_at := 0.0                      # game time the visit ends (all freed), 0 = not yet
var _warned := false                     # they've warned you they're close to death
var _roll_pending := false               # a roll is under way: announce the new position when it lands
var _real_last := 0
var _player_start := Transform3D()


func _ready() -> void:
	ui = GameUI.new()
	add_child(ui)
	ui.setup(player.cam, _head_point, crosshair)
	ui.set_to_title(show_title)                      # (Esc: Main menu)
	ui.set_holds_mouse(func() -> bool: return player.enabled)
	_cine = Cinematics.new()
	add_child(_cine)
	_cine.setup(player.cam, patient)
	var arc := RangeArc.new()
	add_child(arc)
	anatomy = BoneAnatomy.new(patient)
	rules = StuckRules.new(patient, hands)
	_flicks = FlickDetector.new()
	_rolls = RollGuide.new(patient.quarters, patient.is_rolling, patient.roll, patient.rock,
		func(text: String): say(text, false), _before_roll, func(): pass)
	_problems = ProblemSetter.new(self)
	_reflexes = ReflexDirector.new(self)
	_death = DeathScene.new(self)
	_breathing = Breathing.new(self)
	melody = Melody.new(self)
	shift = Shift.new(self)
	handling = Handling.new(self)
	modesty = Modesty.new(self)
	thrust = BodyWeightThrust.new(self)
	stretch = Overstretch.new(self)
	reduction = Reduction.new(self)
	_voice = SoreSpotVoice.new(self)
	_tugs = NeighbourTugs.new(self)
	_inflammation = Inflammation.new(self)
	_grip = GripFeedback.new(self)
	_roll_hands = RollHands.new(self)
	_range = RangeReadout.new(self, arc)
	tutorial = Tutorial.new(self)
	_connect_signals()
	_demos = MainDemos.new(self)                     # F1: show one mechanic at a time (a developer's tool: not in the released game)
	if OS.is_debug_build():
		add_child(DemoMenu.new(MainDemos.DEMOS, _demos.stage, _demos.keys()))
	_player_start = player.global_transform
	_real_last = Clock.usec()
	show_title.call_deferred()
	if WarmUp.needed():
		add_child(WarmUp.new(self))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("bone_vision"):
		toggle_bone_vision()


## see the skeleton all the time, or not (the X key)
func toggle_bone_vision() -> void:
	bone_vision = not bone_vision
	ui.pop("Bone vision " + ("on" if bone_vision else "off"), "jade", null, 60.0)


# ---------------- what another script may read or do (the regression test) ----------------

var cine: Cinematics:
	get:
		return _cine
var death: DeathScene:
	get:
		return _death
var range_readout: RangeReadout:
	get:
		return _range
var breathing: Breathing:
	get:
		return _breathing
var tugs: NeighbourTugs:
	get:
		return _tugs


## a slash of the mouse this frame (made while the joint was ready, or not), as FlickDetector reports one
func slash_now(was_ready := true) -> void:
	_flick = true
	_flick_ready = was_ready


## a tap of Space (as the hands report one)
func tap_space() -> void:
	_on_pressed()


## roll the patient a quarter turn, whatever you hold (the key itself goes through RollGuide)
func roll_patient(dir: int) -> void:
	if not playing() or reflex != null or patient.is_rolling():
		return
	_before_roll(false)
	patient.roll(dir)


func _connect_signals() -> void:
	hands.grabbed.connect(func(_key):
		Sfx.play("pin")                                  # grabbing and pinning sound the same
		modesty.touched(hands.grip_part(), hands.grip_point()))   # (hands where they shouldn't be: Modesty)
	ui.notes_opened.connect(func():                        # (both hands go to the scroll)
		hands.let_go()
		hands.unpin())
	hands.pin_changed.connect(_on_pin_changed)
	hands.pin_while_holding.connect(refuse)          # (let go first: set your pin, then take hold)
	hands.pressed.connect(_on_pressed)
	hands.roll_requested.connect(_on_roll_requested)
	hands.moved_while_holding.connect(_on_hand_moved)
	rules.found.connect(_on_found)
	rules.hit_wall.connect(_on_hit_wall)
	rules.gave_way.connect(_on_gave_way)
	rules.rough_warning.connect(_on_rough_warning)
	rules.rough_hurt.connect(_on_rough_hurt)
	rules.tensed_again.connect(_on_tensed_again)


# ---------------- the visit ----------------

## the title screen over the empty room: the day at court, or endless patients
func show_title() -> void:
	phase = Phase.WAITING
	court.active = false
	_set_controls(false)
	tutorial.stop()
	ui.hide_card()
	var ways := [["Begin the day", start_day], ["Endless", next_patient]]
	if not OS.has_feature("web"):                    # (a web page has nothing to quit to)
		ways.append(["Quit", func(): get_tree().quit()])
	ui.show_title(ways)


## the day at court: its card first, then the first patient
func start_day() -> void:
	tutorial.stop()
	court.begin()
	ui.hide_title()
	ui.show_card(CardText.day_intro(), [["Begin", next_in_day], ["Skip the lessons", func():
		court.skip_lessons()
		next_in_day()]])


## the day's next patient on the table, announced (the Emperor with ceremony)
func next_in_day() -> void:
	if court.spec().get("tutorial", false):          # (the practice patient: the master's lessons, part by part)
		tutorial.start()
		return
	begin_visit(court.profile())
	if court.spec().get("face_down", false):
		patient.lie_face_down()
	_announce()


## who has come in, announced like a boss: "GAO" / "Imperial Guard" (the Emperor in gold, with ceremony)
func _announce() -> void:
	var said: Array = NameReveal.split(profile.display_name)
	if profile.emperor:
		ui.letterbox(true)
		ui.reveal(said[0], said[1], 2.6, true)
		later(3.4, func(): ui.letterbox(false))
	else:
		ui.reveal(said[0], said[1], 1.8)


## a new, random patient on the table (endless: not the day at court)
func next_patient() -> void:
	court.active = false
	tutorial.stop()
	begin_visit(PatientGenerator.make(visits))
	visits += 1
	_announce()


## start treating this patient: they lie down relaxed, and you stand back where you began
func begin_visit(p: PatientProfile) -> void:
	profile = p
	_visit_n += 1
	_cine.reset()
	ui.hide_card()
	ui.hide_title()
	ui.letterbox(false)
	hands.let_go()
	hands.unpin()
	patient.dress(profile.body, profile.look)
	var model := patient.character()
	Sfx.voice = model.body if model else "man"      # (their grunts: a man's or a woman's)
	Sfx.babble_pitch = babble_pitch(profile, Sfx.voice)
	patient.reset_visit(profile.size)
	player.reset_to(_player_start)
	records.clear()
	for feature in [anatomy, _problems, _reflexes, _death, _breathing, melody, shift, handling, modesty, thrust, stretch, reduction, _roll_hands, _voice, _tugs, _range]:
		feature.reset()
	_rolls.reset()
	ui.set_patient(profile.display_name, profile.mood, "")
	ui.set_todo("")
	score = 0
	pains = 0
	flinches = 0
	cracks = 0
	shifts = 0
	spared = 0
	tension = 0.15
	press = 0.0
	_open_time = 0.0
	_done_at = 0.0
	_warned = false
	perfect_fx = 0.0
	phase = Phase.PLAY
	_set_controls(true)
	say(GameData.line("greet_emperor" if profile.emperor else "greet"), false)


func _set_controls(on: bool) -> void:
	player.enabled = on
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE


func _stats() -> Dictionary:
	return {"cracks": cracks, "pains": pains, "flinches": flinches, "score": score, "fines": modesty.fines()}


func _show_summary() -> void:
	phase = Phase.DONE
	_set_controls(false)
	var same := profile
	if tutorial.active:                              # (Bo goes in the ledger once, when the lessons are over: lessons_done)
		tutorial.merit += score
		tutorial.visit_over(true)
		return
	ui.log_visit(profile.display_name, true, score)
	if court.active:
		_day_card(CardText.summary(profile, _stats()), court.done_visit(true, score))
		return
	ui.show_card(CardText.summary(profile, _stats()), [["Next patient", next_patient], ["Treat again", func(): begin_visit(same)]])


func _show_death_card() -> void:
	phase = Phase.DONE
	_set_controls(false)
	ui.letterbox(false)
	var same := profile
	if tutorial.active:                              # (a part died in is done again: not a death in the ledger)
		tutorial.visit_over(false)
		return
	ui.log_visit(profile.display_name, false, score)
	if court.active:
		var outcome := court.done_visit(false, score)
		if outcome == "next":
			ui.show_band_end(EndText.death(profile, _stats(), court), [["Next patient", next_in_day]])
		else:
			ui.show_band_end(EndText.death(profile, _stats(), null), [["The day's end", func(): show_day_end(outcome)]])
		return
	ui.show_band_end(EndText.death(profile, _stats(), null), [["Next patient", next_patient], ["Try again", func(): begin_visit(same)]])


## a visit's card during the day: on to the next patient, or the day is over
func _day_card(text: String, outcome: String) -> void:
	if outcome == "next":
		ui.show_card(text + CardText.day_line(court, outcome), [["Next patient", next_in_day]])
	else:
		ui.show_card(text + CardText.day_line(court, outcome), [["The day's end", func(): show_day_end(outcome)]])


## the lessons are over: Bo counts as the day's first patient, put right, and the next comes in
func lessons_done() -> void:
	tutorial.stop()
	ui.log_visit(profile.display_name, true, tutorial.merit)   # (Bo, once: the merit of all his parts)
	if court.active and court.done_visit(true, tutorial.merit) == "next":
		next_in_day()
	else:
		show_title()


## the end of the day: how it went, and the day again or endless patients
func show_day_end(outcome: String) -> void:
	var ways := [["Play the day again", start_day], ["Endless", next_patient], ["Main menu", show_title]]
	if outcome == "won":
		ui.show_scroll_end(EndText.day_won(court), ways)
	else:
		ui.show_band_end(EndText.day_lost(outcome, court), ways)


## once every stuck joint is free (and no tightness is about to move), the visit ends soon after
func finish_if_free() -> void:
	if phase == Phase.PLAY and problems_left().is_empty() and not _problems.shift_pending() and _done_at == 0.0:
		_done_at = game_time + 0.6


func _check_finished() -> void:
	if _done_at > 0.0 and game_time > _done_at and not _cine.is_playing() and phase == Phase.PLAY:
		_done_at = 0.0
		phase = Phase.FINISH
		say(GameData.line("done"), false)
		later(1.7, _show_summary)


## do something a moment later in this visit (not if another visit has begun by then: a finished
## visit's summary mustn't land on the next patient)
func later(sec: float, f: Callable) -> void:
	var visit := _visit_n
	get_tree().create_timer(sec, true, false, true).timeout.connect(func():
		if visit == _visit_n:
			f.call())


# ---------------- what's wrong with them ----------------

## what the treatment knows about a joint (made on first use)
func record(key: String) -> JointRecord:
	if not records.has(key):
		records[key] = JointRecord.new()
	return records[key]


## the joints that were stuck this visit
func problems() -> Array:
	return records.keys().filter(func(k): return records[k].problem)


## the joints still stuck
func problems_left() -> Array:
	return problems().filter(func(k): return patient.get_joint(k).is_stuck())


func refresh_todo() -> void:
	ui.set_todo(CardText.todo(profile, problems(), records, patient))


## the stuck spot you're working: [joint, wall] for the first held joint with a wall left, or []
func held_work() -> Array:
	for key in hands.held:
		var j := patient.get_joint(key)
		if j and j.open_wall():
			return [j, j.open_wall()]
	return []


# ---------------- what the hands report ----------------

## something you do is allowed now: "press" (Space into a stop, and the reflexes it brings), "roll",
## "jump". Always, except in the lessons, which allow each only once they've taught it (Tutorial.allows)
func can(what: String) -> bool:
	return not tutorial.active or tutorial.allows(what)


## you can act: playing, and no cinematic is on
func playing() -> bool:
	return phase == Phase.PLAY and not _cine.is_playing()


func _on_pin_changed(at: Vector3, pinned: bool) -> void:
	if pinned:
		Sfx.play("pin")
		ui.pop("Pinned!", "gold", at, -40.0)
		modesty.touched(BodyAim.part_near(patient, at), at)


func _on_pressed() -> void:
	if phase != Phase.PLAY:
		return
	if not can("press"):
		refuse()                                     # (the lessons haven't got to pressing yet)
		return
	_taps += 1                                       # taps are for the reflexes; holding Space presses
	var work := held_work()
	if not work.is_empty() and not work[0].at_wall and reflex == null and record(work[0].key).touched:
		refuse()                                     # (nothing to press: after a crack the stop moves out, so move it further)


func _on_hand_moved(rel: Vector2) -> void:
	var now := Clock.msec()
	handling.hand_moved()
	if now < _grace_until:
		return
	if reflex:
		reflex.mouse_moved(rel)
	var work := held_work()
	var at_wall: bool = not work.is_empty() and work[0].at_wall
	var was_ready: bool = (not work.is_empty() and work[1].ready) or game_time - rules.last_ready_time < 0.25
	if _flicks.feed(rel, now, at_wall and was_ready):     # a ready joint takes a smaller slash
		_flick = true
		_flick_ready = was_ready
		_flick_dir = _flicks.direction()


## the roll key: only while you hold a part, toward how that part is worked (or to take them up on
## their offer to turn over): RollGuide
func _on_roll_requested(dir: int) -> void:
	if not playing() or reflex != null or _pose_cooldown > 0.0 or patient.is_rolling():
		return
	if not can("roll"):
		refuse()                                     # (in the lessons, only when it's time to turn him)
		return
	if _rolls.key(dir, hands.held.duplicate()):
		_pose_cooldown = ROLL_GAP


## a roll is about to start (their_idea: they offered, so it doesn't unsettle them)
func _before_roll(their_idea: bool) -> void:
	hands.let_go()
	hands.unpin()
	if not their_idea:
		tension = minf(1.0, tension + 0.12)
	_roll_pending = true


## the stuck joint you're working that you've found but can't work the way they lie ("" if none):
## what the patient leads you to roll them for
func _wrong_way_key() -> String:
	var work := held_work()
	var pose := patient.pose_index()
	if work.is_empty():
		if hands.main_joint() in GameData.SAME_PART:     # holding the back: another way it's stuck may need them turned
			for k: String in GameData.SAME_PART:
				if k in problems_left() and record(k).found and not GameData.pose_ok(k, pose):
					return k
		return ""
	var key: String = work[0].key
	return key if record(key).touched and not GameData.pose_ok(key, pose) else ""


func _announce_roll() -> void:
	if not _roll_pending or patient.is_rolling():
		return
	_roll_pending = false
	var pose := patient.pose_index()
	say(GameData.lines("pose")[pose], false)
	refresh_todo()


# ---------------- what the rules report ----------------

func _on_found(key: String) -> void:
	record(key)
	Sfx.play("bump")
	melody.begin()                                   # a new melody, from a note of its own: everything musical after this follows it
	say(GameData.line("found"), true)
	refresh_todo()


## the held limb ran into its stop: a dull knock, the skin there goes pale for a moment, your hand
## jolts back and the grip dot pops (the limb itself stays on the stop, so you can press into it)
func _on_hit_wall(key: String) -> void:
	var j := patient.get_joint(key)
	if j.open_wall() == null or not cooled("thunk", 0.5):
		return
	Sfx.play("thunk")
	patient.looks.blanch(j.pivot_w, patient.joint_radius(j) + 0.07)
	hands.bump()


## the joint has given another fifth of the way (StuckWall.give passing 20%, 40%...): a louder creak,
## and the melody's next note
func _on_gave_way() -> void:
	jerk = maxf(jerk, 0.35)
	Sfx.play("creak", 4.0)
	melody.step(-2.0)


## ready to slash, but you waited: it tenses back up and must be pressed again
func _on_tensed_again(key: String) -> void:
	jerk = maxf(jerk, 0.5)
	Sfx.play("strain")
	setback(false)


## that did nothing, or can't be done yet: no words, a dull double knock and a shake (of the force
## meter if it's up, else the crosshair)
func refuse() -> void:
	if not cooled("refuse", REFUSE_GAP):
		return
	Sfx.play("refuse")
	ui.shake_no()


## the joint you're working tensed back up (red: it locked up tighter, after a fumble): no words. It
## snaps, its stop on the range arc jumps back and the give drains off it (flashing red), and the
## force meter clenches
func setback(red: bool) -> void:
	Sfx.play("snap")
	_range.setback(red)
	ui.setback(red)


func _on_rough_warning() -> void:
	tension = minf(1.0, tension + 0.1)
	Sfx.play("strain")
	say(GameData.line("rough_warn"), true)


func _on_rough_hurt() -> void:
	if cooled("pain", 1.0):
		hurt_by(GameData.line("rough_hurt"))


# ---------------- reflexes (a Reflex calls these back) ----------------

func joint(key: String) -> Joint:
	return patient.get_joint(key)


func pop_at(key: String, text: String, style: String, dy: float, on_beat := false) -> void:
	ui.pop(text, style, pivot(key), dy, false, on_beat)


## passed: the joint gives more and opens for a clean crack
func reflex_won(r: Reflex, grade: int) -> void:
	tutorial.on_reflex(r.kind, true)
	var g: Array = GameData.GRADES[grade]
	var w := joint(r.key).open_wall()
	if w:
		w.give = minf(0.95, w.give + g[2])
		w.reflexes_passed += 1
		if w.reflexes_passed >= profile.need_reflexes:   # that was the last one owed: it's ready to crack now
			w.give = maxf(w.give, StuckRules.PRIMED_GIVE)
			w.primed = true
			w.ready_left = w.ready_time
	score += g[3]
	if grade == 0:
		_cine.hitstop(0.16)
		perfect_fx = 1.0
		tension = maxf(0.0, tension - 0.15)
		melody.run(3)
	else:
		perfect_fx = 0.6
		melody.run(2)
	perfect_char = GameData.REFLEX_KANJI[r.kind]
	perfect_key = r.key
	ui.pop(g[0], g[1], pivot(r.key), GameUI.WORDS_Y, true)
	_open_key = r.key
	_open_time = GameData.OPEN_TIME[grade]
	_open_max = _open_time


## a reflex is due on this stuck joint: have you handled it so well it holds off? (GameData.SPARE_...:
## calm, a good pin, never hurt, never in the red, your pressure in the band.) Held that way long
## enough, it lets go without one: open, as after a reflex passed well, and worth a clean shift. False:
## the reflex comes
func earning_spare(j: Joint, w: StuckWall, dt: float) -> bool:
	var pin := StuckRules.pin_holds(hands.pin_hold(j.key))
	var in_band := press >= StuckRules.give_press(w, profile, tension, pin) and press <= StuckRules.rough_press(w, profile)
	if not profile.lets_go or w.spoiled or tension > GameData.SPARE_CALM or pin < GameData.SPARE_PIN or record(j.key).hurt > 0 or not in_band:
		w.steady = 0.0
		return false
	w.steady += dt
	if w.steady < GameData.SPARE_HOLD:
		return true
	w.steady = 0.0
	if randf() >= GameData.SPARE_CHANCE:            # (earned, but it doesn't always let go: this time the reflex comes)
		w.spoiled = true
		return false
	open_without_reflex(j, w)
	spared += 1                                      # (nothing said: the joint freed says the usual)
	return true


## the stuck spot opens with no reflex owed (handled well enough, or the lessons say so): ready to flick
func open_without_reflex(j: Joint, w: StuckWall) -> void:
	w.reflexes_passed = profile.need_reflexes
	w.give = maxf(w.give, StuckRules.PRIMED_GIVE)
	w.primed = true
	w.ready_left = w.ready_time
	_open_key = j.key
	_open_time = GameData.OPEN_TIME[1]
	_open_max = _open_time
	melody.run(2)


## failed: it hurts, and the joint locks up tighter
func reflex_lost(r: Reflex, message: String) -> void:
	if tutorial.active:                              # (in the lessons a reflex got wrong, or let pass, hurts no one: it comes again, until it's answered)
		var tw := joint(r.key).open_wall()
		if tw:
			tw.tighten(0.4)
		_open_time = 0.0
		melody.fall(2)
		ui.pop(message, "bad", pivot(r.key), GameUI.WORDS_Y, true)
		tutorial.on_reflex_failed(r.kind)
		return
	var w := joint(r.key).open_wall()
	if w:
		w.tighten(0.4)
	_open_time = 0.0
	melody.fall(2)
	hurt_by(GameData.line("reflex_fail"))
	ui.pop(message, "bad", pivot(r.key), GameUI.WORDS_Y, true)
	setback(true)


## the spasm went slack and you slashed: crack it now
func crack_held_wall(key: String) -> void:
	shift.shift_held(key, _flick_dir)


## was joint `key` opened by a reflex just passed (so a shift now is a clean one)? Either way the
## opening is used up
func take_opening(key: String) -> bool:
	var open := _open_time > 0.0 and _open_key == key
	_open_time = 0.0
	return open


## end the reflex under way, if any
func stop_reflex() -> void:
	_reflexes.stop()


## the mouse is ignored for this long (seconds): a shift's slow motion is playing
func ignore_mouse_for(sec: float) -> void:
	_grace_until = Clock.msec() + int(sec * 1000.0)


## a joint is fully free: the tightness may move on to a neighbour (ProblemSetter)
func joint_freed(key: String) -> void:
	_problems.after_freed(key)


# ---------------- hurting ----------------

func hurt_joint(key: String) -> void:
	if phase != Phase.PLAY:
		return
	var rec := record(key)
	rec.hurt += 1
	refresh_todo()
	var left := profile.harm_limit - rec.hurt
	ui.pop("Ouch! %s%s" % ["●".repeat(rec.hurt), "○".repeat(maxi(0, left))], "bad", pivot(key), GameUI.NOTES_Y)   # (which joint: the dots float from it, and the case notes say)
	if left == 1:
		later(0.7, func(): say(GameData.line("one_more"), true))


## hurt them: a joint (the one you're working if not given), merit, tension, a jolt, words
func hurt_by(message: String, key := "") -> void:
	if key == "":
		var work := held_work()
		key = work[0].key if not work.is_empty() else hands.main_joint()
	if key != "":
		hurt_joint(key)
	pains += 1
	score -= GameData.HURT_COST
	tension = minf(1.0, tension + 0.3)
	Sfx.play("grunt")
	jerk = 1.0
	say(message, true)


## what you hear and they say while you press: creaks (faster the harder you strain), sliding
func _complaints(dt: float) -> void:
	if phase != Phase.PLAY:
		return
	if rules.leaking and cooled("slide", 0.8):
		Sfx.play("slide")
	if rules.leaking and cooled("spill", 2.5):
		say(GameData.line("slipping" if rules.slipping else "sliding"), true)
	_bad_pin_for = _bad_pin_for + dt if pin_too_poor() else 0.0
	if _bad_pin_for > TELL_PIN_AFTER and cooled("tell_pin", TELL_PIN_AGAIN):   # (pressed at its stop and your pin can't hold it: they say where to hold them)
		say(GameData.line("pin_here") % GameData.pin_words(hands.main_joint()))
	var strain := rules.strain_max
	if strain > 0.12 and cooled("strain", 0.16 + 0.25 * (1.0 - minf(strain, 1.0))):
		Sfx.play("creak", linear_to_db(clampf(strain, 0.2, 1.0)) + 6.0)
		if strain > 0.55 and randf() < 0.25:
			Sfx.play("strain")


func _check_death() -> void:
	if not playing():
		return
	for key in records:
		if records[key].hurt >= profile.harm_limit:
			_die(key)
			return
	var earned := score + modesty.fines()            # (only how you treat their body can kill them: fines for where your hands went don't count)
	if earned <= DEATH_MERIT:
		_die(hands.main_joint() if hands.is_holding() else DeathScene.FALLBACK_JOINT)
	elif not _warned and earned <= WARN_MERIT:
		_warned = true
		say(GameData.line("near_death"), true)


func _die(key: String) -> void:
	_reflexes.stop()
	phase = Phase.DYING
	hands.let_go()
	hands.unpin()
	tension = 0.0
	player.enabled = false
	jerk = 1.4
	_death.start(key)


# ---------------- what they say ----------------

## a line over their head (bad: something went wrong, shown in red)
## how high a patient's babble is (Sfx.babble): a woman's higher than a man's, a big build lower; and
## each person a little their own, from their name
const BABBLE_BY_BODY := {"man": 0.82, "woman": 1.22}
const BABBLE_OWN := 0.07

static func babble_pitch(p: PatientProfile, body: String) -> float:
	var own := float(hash(p.display_name) % 1000) / 999.0 * 2.0 - 1.0
	return float(BABBLE_BY_BODY.get(body, 1.0)) / sqrt(maxf(p.size, 0.5)) * (1.0 + BABBLE_OWN * own)


func say(text: String, bad := false) -> void:
	ui.say(text, bad, 3.0 if bad else 3.6)


## a sound they can't help making (even stoic people grunt): shown for `sec` seconds
func exclaim(text: String, bad: bool, sec: float) -> void:
	ui.say(text, bad, sec, false)                    # (all at once, unspoken: it comes with its grunt)


# ---------------- every frame ----------------

func _physics_process(_dt: float) -> void:
	if profile != null:
		_problems.physics_update()


func _process(_delta: float) -> void:
	var rdt := _real_dt()
	if profile == null:                              # (the title screen: nobody on the table yet, only the room to look at)
		ui.set_hud_visible(false)
		_update_view(rdt)
		return
	var dt := rdt * _cine.update_time(rdt, _reflexes.learning(), _death.t if phase == Phase.DYING else -1.0)
	_tick(rdt, dt)
	_check_death()
	if phase == Phase.DYING and _death.update(rdt):
		_show_death_card()
	_check_finished()
	_announce_roll()
	if phase == Phase.PLAY:
		rules.update(records, profile, press, tension, _reflexes.active_key(), _open_key if _open_time > 0.0 else "", game_time, dt)
		thrust.update(dt)
		reduction.update(dt)
		stretch.update(dt)
		_tugs.update(dt)
		_range.record()
		tutorial.update(dt)
	_roll_hands.update()                             # (after the thrust's update, which also places you)
	_handle_input(dt)
	_update_press(dt)
	player.can_jump = can("jump")
	rules.relax(_flicks.average_speed(), profile, dt)
	handling.update(dt)
	tension = _demos.tension_now(tension)            # (a developer comparing calm with tense holds it where they set it)
	_complaints(dt)
	_update_body(dt)
	_update_hands()
	_update_view(rdt)
	_presenter.present(self, ui)
	if profile:
		ui.set_case(CardText.case_joints(profile, problems(), records, patient), _stats())


## there's something to press: the joint you hold is on its stop and not yet ready to flick, or both your
## hands are on a spot to lean on it (one hand resting on the back presses nothing). The force meter shows
## just when this is so (bar a spot with nothing to give: leaning there only creaks)
func can_press() -> bool:
	if phase != Phase.PLAY or not can("press"):
		return false
	if thrust.active():
		return thrust.set_up()
	var work := held_work()
	return not work.is_empty() and work[0].at_wall and not work[1].ready


## holding Space builds pressure; letting go drains it. While a reflex is under way Space is its own
## (taps), so holding doesn't press.
func _update_press(dt: float) -> void:
	if Input.is_action_pressed("press") and _reflexes.active_key() == "" and can_press() and not TutorialCard.swallowing():
		press = minf(1.0, press + PRESS_RISE * dt)
	else:
		press = maxf(0.0, press - press * PRESSURE_FADE * dt)


## this frame's taps and slash go to the reflex if one is under way, else the slash cracks
func _handle_input(dt: float) -> void:
	var taps := _taps
	var flicked := _flick
	_taps = 0
	_flick = false
	if playing():
		var used: bool = _reflexes.update(dt, taps, flicked)
		if flicked and not used:
			shift.flick(_flick_dir, _flick_ready)


func _update_body(dt: float) -> void:
	patient.tension = tension
	_breathing.update(dt, _death.alive())
	_voice.update(dt)
	_inflammation.update()
	var rough_key := hands.main_joint() if rules.rough_now and hands.is_holding() else ""
	anatomy.update(dt, records, profile, tension, rough_key, game_time)


func _update_hands() -> void:
	hands.can_act = playing() and not patient.is_rolling() and not ui.is_notes_up()
	hands.can_drag = hands.can_act and Clock.msec() >= _grace_until
	_grip.update()
	_range.update()


func _update_view(rdt: float) -> void:
	_cine.view_scale = ui.notes_zoom()
	_cine.update_camera(rdt, _death.focus(), _death.t, _death.crunched)
	_cine.update_looks(rdt, _death.t, _death.grey(), bone_vision)
	_highlight_for_bone_vision()
	var body := player.get_node_or_null("Body")
	if body:
		body.visible = _cine.arms_visible()


## with bone vision on (and no crack being shown), the first stuck joint you haven't felt yet glows
## gold (ones you have felt show their own anatomy: the bone out of place and the tight muscle)
func _highlight_for_bone_vision() -> void:
	if _cine.is_playing():
		return
	var bone := -1
	if bone_vision and phase == Phase.PLAY:
		for key in problems_left():
			if not records[key].touched:
				bone = patient.get_joint(key).bone
				break
	patient.looks.hot_bone = bone


func _real_dt() -> float:
	var now := Clock.usec()
	var rdt := clampf((now - _real_last) / 1000000.0, 0.0, 0.05)
	_real_last = now
	return rdt


func _tick(rdt: float, dt: float) -> void:
	game_time += dt
	_open_time = maxf(0.0, _open_time - rdt)
	_pose_cooldown -= rdt
	_rolls.update(rdt, _wrong_way_key() if playing() else "", Input.is_action_pressed("press"), profile.talk)
	perfect_fx = maxf(0.0, perfect_fx - rdt * 1.6)
	jerk = maxf(0.0, jerk - dt * 3.0)
	for k in _cool:
		_cool[k] -= dt
	_flicks.tick(rdt, Clock.msec())


## true (and restarts the cooldown) if `cooldown` has cooled down
func cooled(cooldown: String, again_in: float) -> bool:
	if _cool[cooldown] > 0.0:
		return false
	_cool[cooldown] = again_in
	return true


# ---------------- what the screen reads ----------------

## how open the joint is after a passed reflex (1 just opened .. 0 closed)
func open_strength() -> float:
	if _open_time <= 0.0 or phase != Phase.PLAY or not problems_left().has(_open_key):
		return 0.0
	return _open_time / _open_max


func open_joint() -> String:
	return _open_key


## you're pressing a joint at its stop and your pin can't hold it: no pressure counts (the force
## meter is crossed out, and they say where to hold them)
func pin_too_poor() -> bool:
	var work := held_work()
	if work.is_empty() or reflex != null or thrust.active() or not (work[0] as Joint).at_wall:
		return false
	var w: StuckWall = work[1]
	var pin := StuckRules.pin_holds(hands.pin_hold(hands.main_joint()))
	return StuckRules.give_press(w, profile, tension, pin) >= minf(StuckRules.rough_press(w, profile), 1.0)


## how fresh the last hurt is (above 0.6 the screen flashes red)
func pain_flash() -> float:
	return _cool.pain


## where a joint is in the world
func pivot(key: String) -> Vector3:
	var j := patient.get_joint(key)
	return j.pivot_w if j else patient.global_position


func _head_point() -> Vector3:
	return patient.bone_world(patient.bone_index("Head")) + Vector3.UP * 0.15
