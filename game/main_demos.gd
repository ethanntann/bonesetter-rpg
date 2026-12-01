class_name MainDemos
extends RefCounted
## The main version's mechanics, one at a time, for the demo menu (ui/demo_menu.gd). DEMOS is the list:
## {title, try (what to do), code (where it lives), and how to stage it: joint (the one stuck), plus
## any of audition (play a whole melody of this character through, to listen to), dislocated (the joint comes in out of its socket), face_down (they come in lying on their front), kinds (the reflexes they have), need (reflexes owed before a shift), lets_go, harm_limit,
## talk}. stage() brings in a patient made to that order, so the mechanic is the only thing on the
## table. To add one, add an entry. docs/FEATURES.md is the same list with more words.

const DEMOS := [
	{"title": "Feeling for the stuck joint", "joint": "arm1",
		"try": "Hold left-click on the left upper arm and lift it until it stops. The arc shows how far it turns, and the bold red bar is where this one stops: that is the stop to work on. Now lift the right arm the same way, as far as the pale bracket at the end of its range, then take the left again: the arc carries on in cyan out to how far the right arm went.",
		"code": "game/range_readout.gd · game/range_memory.gd · game/range_arc.gd · patient/wall_maker.gd"},
	{"title": "Pinning and the pressure meter", "joint": "arm1",
		"try": "Lift the left arm to its stop, then let go. Aim at the upper back, just inside that shoulder, and right-click to pin, then take the arm again. The meter turns to an orange PIN CLOSER if the pin doesn't hold. Hold Space: keep the fill inside the gold band, out of the red.",
		"code": "player/pin_hand.gd · game/stuck_rules.gd · game/grip_feedback.gd · ui/force_meter.gd"},
	{"title": "Reflex: the breathing beat", "joint": "arm1", "kinds": ["breath"],
		"try": "Pin, hold the arm at its stop and press. When they catch their breath, tap Space on each out-breath.",
		"code": "game/reflex_director.gd · game/reflexes/breath_reflex.gd · game/breathing.gd · ui/reflex_widgets.gd"},
	{"title": "Reflex: the tug of war", "joint": "arm1", "kinds": ["pull"],
		"try": "Pin, hold the arm at its stop and press. When they pull against you, mash Space to drag the bar to the top.",
		"code": "game/reflex_director.gd · game/reflexes/pull_reflex.gd · ui/reflex_widgets.gd"},
	{"title": "Reflex: the spasm", "joint": "arm1", "kinds": ["spasm"],
		"try": "Pin, hold the arm at its stop and press. When it seizes, keep still: no Space, no mouse. When it lets go, flick.",
		"code": "game/reflex_director.gd · game/reflexes/spasm_reflex.gd · ui/reflex_widgets.gd"},
	{"title": "The earned opening: no reflex", "joint": "arm1", "lets_go": true,
		"try": "Pin well, stay calm (the bar at the bottom reads Calm) and hold the fill in the gold band for a second and a half without touching the red. The joint lets go by itself.",
		"code": "Treatment.earning_spare · game/reflex_director.gd · GameData.SPARE_CALM / SPARE_PIN / SPARE_HOLD"},
	{"title": "The shift, and its impact frame", "joint": "arm1", "need": 0,
		"try": "Pin, hold the arm at its stop and press until it's ready (no reflex this time), then flick the mouse.",
		"code": "game/flick_detector.gd · ui/impact_frame.gdshader · ui/impact_masks.gd · game/cinematics.gd · game/bone_anatomy.gd"},
	{"title": "A small joint: the wrist", "joint": "wrist1",
		"try": "Hold left-click on the left hand and bend the wrist until it stops. Let go, right-click the forearm to pin it, take the hand again, then press and shift as with any joint.",
		"code": "patient/patient.gd (_build_joints) · player/grip_hand.gd (GRAB) · patient/wall_maker.gd · GameData.JOINTS / PIN_SPOTS"},
	{"title": "A small joint: the ankle", "joint": "ankle-1",
		"try": "Hold left-click on the right foot and flex it until it stops. Let go, right-click the calf to pin it, take the foot again, then press and shift.",
		"code": "patient/patient.gd (_build_joints) · player/grip_hand.gd (GRAB) · patient/wall_maker.gd · GameData.JOINTS / PIN_SPOTS"},
	{"title": "The body-weight thrust: the mid-back", "joint": "arch", "face_down": true,
		"try": "Right-click the middle of the upper back to set one hand, then hold left-click on that same spot: your other hand goes on top. Hold Space to lean in and keep the fill in the gold. When it's ready, watch the chest and flick the mouse straight up or down as they breathe out.",
		"code": "game/body_weight_thrust.gd · game/breathing.gd (breathing_out) · player/grip_hand.gd (grab_stacked) · GameData.THRUST_JOINTS · patient/wall_maker.gd"},
	{"title": "The pelvis: a thrust at the base of the spine", "joint": "pelvis", "face_down": true,
		"try": "Right-click the base of the spine, just above the buttocks, to set one hand, then hold left-click there: your other hand goes on top. Hold Space to lean in the gold, and flick straight up or down as they breathe out. Higher up the back the same thing works the lower back, and higher still the mid-back.",
		"code": "player/grip_hand.gd (lean_joint) · GameData.THRUST_JOINTS / THRUST_SPOT · game/body_weight_thrust.gd · Patient._trunk_joint"},
	{"title": "A thrust anywhere: stacked hands", "joint": "arm1",
		"try": "Hands apart lever a limb; hands stacked lean on a spot. Right-click anywhere to set one hand, then left-click that same spot: your other hand goes on top. Hold Space to lean (it springs: nothing is levered). The stuck shoulder here is put right by levering, so a thrust on it (flick the mouse straight up or down) only hurts them, as it does anywhere but a stuck mid-back, lower back or pelvis.",
		"code": "game/body_weight_thrust.gd · player/hands.gd (_try_grab, stacked) · player/grip_hand.gd (grab_stacked) · Joint.leaned_on · game/stuck_rules.gd"},
	{"title": "A dislocation: pull, line up, swing home", "joint": "arm1", "dislocated": true,
		"try": "The shoulder is out and hardly moves. Pin the upper back, bring the arm to its stop and hold Space for a steady pull in the gold. Slide the arm sideways until the needle on the meter's rim sits on the gold mark: only then do the muscles tire. When it says SWING IT HOME the mark starts to move: keep pulling and swing the arm slowly back with it, needle on the mark, until the arc under the meter fills and it slides in. Rush ahead and it grabs again. Flicking does nothing.",
		"code": "game/reduction.gd · patient/stuck_wall.gd (out, line, across) · ui/force_meter.gd (_draw_needle) · game/problem_setter.gd · game/bone_anatomy.gd (SHIFT_OUT)"},
	{"title": "Rolling, and the patient leading you to it", "joint": "twist", "talk": "region",
		"try": "Hold the back and press Space for a few seconds. They say it won't work like this, then rock the way they need to go, then offer to turn. Press R to accept.",
		"code": "game/roll_guide.gd · patient/patient_roller.gd (they turn on the table) · game/roll_hands.gd (your hands turning them) · GameData.POSE_NEEDED"},
	{"title": "Referred pain", "joint": "arm1",
		"try": "Don't touch the left arm. Hold the head and turn the neck briskly: the stuck shoulder flinches, its skin flushes, and they say where they felt it.",
		"code": "game/neighbour_tugs.gd · game/inflammation.gd · patient/patient_posture.gd · GameData.NEIGHBOURS"},
	{"title": "Tension, the gauge and the flinch", "joint": "arm1",
		"try": "Take a limb and move it gently, then whip it about. Watch the bar at the bottom and the red at the screen's edge. Fully tense, they flinch out of your hands. To compare calm with tense at will: F4 holds them tenser, F3 calmer, F5 lets go. Hold the stuck arm at its stop and press: tense, the red stop comes sooner on the arc, the needle on the force meter has further to go before the spot gives, and they breathe faster.",
		"code": "game/limb_speed.gd · game/handling.gd · ui/tension_gauge.gd · ui/vignette.gd"},
	{"title": "Three ways to hurt them", "joint": "arm1", "need": 0,
		"try": "1: push an arm past the end of its range and hold it there: the screen edge reddens as the overstretch meter fills, they warn you, then it hurts. Back off and it stops filling, but it never drains: that joint remembers. 2: at the stuck arm's stop, keep shoving the mouse on without pressing: the same meter. 3: pin, then hold Space into the red. Three hurts on one joint kills.",
		"code": "game/overstretch.gd (FILL_TIME is the one dial) · PatientProfile.frail · Treatment.hurt_by · game/stuck_rules.gd (too rough)"},
	{"title": "The case scroll", "joint": "arm1",
		"try": "Press Tab. Click the five marks at the top right of the paper, or press A / D, to turn pages. The last page, The method, is how everything is done: the game writes no hints on the screen. Tab again puts it away.",
		"code": "ui/case_scroll.gd · ui/scroll_pages.gd · ui/scroll_paper.gdshader · ui/card_text.gd (case_joints)"},
	{"title": "Bone vision", "joint": "arm1", "need": 0,
		"try": "Press X. The stuck shoulder sits a little out of its socket; shift it and it snaps home.",
		"code": "game/bone_anatomy.gd · patient/xray_skeleton.gd · patient/xray_bone.gdshader · patient/xray_tendons.gd"},
	{"title": "Death", "joint": "arm1", "need": 0, "harm_limit": 1,
		"try": "This patient can take a single hurt. Pin, hold the arm at its stop and hold Space into the red.",
		"code": "game/death_scene.gd · Treatment.hurt_by · ui/screen_effects.gd"},
	{"title": "Music: a silk melody", "joint": "arm1", "audition": "silk",
		"try": "Turn sound on (Esc), then just listen: a melody in the Chinese zither style is made up and played through as a visit would play it: the find, the joint giving, a reflex passed, a fumble, a shift, and the shift that frees it. Pick this again for a different one.",
		"code": "game/melody.gd (CHARACTERS, _compose, _add_half, _sound) · autoload/sfx.gd (pluck: slide, bend, shake; _zither)"},
	{"title": "Music: a steppe melody", "joint": "arm1", "audition": "steppe",
		"try": "Turn sound on (Esc), then just listen: a melody in the Mongolian style: leaps of a fourth, fifth and octave that hang on a long note, runs at a gallop. Pick this again for a different one.",
		"code": "game/melody.gd (CHARACTERS) · autoload/sfx.gd (pluck, _zither)"},
]

const TENSION_STEP := 0.25               # F3 / F4 move the held tension by this much
const TENSION_MOST := 0.95               # ...up to this (at 1 they flinch out of your hands, which ends the comparison)

var held_tension := -1.0                 # the tension the developer has set and is holding there (-1: it moves as the game moves it)

var _game: Treatment


func _init(game: Treatment) -> void:
	_game = game


## bring in a patient made for demo `i`: one joint stuck one way, two shifts to free it, and only what
## the demo's entry asks for besides (everything else plain: they say exactly what's wrong, the
## tightness stays put, there's always a reflex, three hurts on a joint)
func stage(i: int) -> void:
	held_tension = -1.0
	_game.court.active = false                   # (a demo isn't part of the day at court)
	var demo: Dictionary = DEMOS[i]
	var p := PatientGenerator.make(0)
	p.pool.assign([demo.joint])
	p.problem_count = 1
	p.cracks = Vector2i(2, 2)
	p.two_way_chance = 0.0
	p.shift_chance = 0.0
	p.talk = demo.get("talk", "specific")
	p.need_reflexes = demo.get("need", 1)
	p.reflex_kinds.assign(demo.get("kinds", ["breath", "pull", "spasm"]))
	p.lets_go = demo.get("lets_go", false)
	p.harm_limit = demo.get("harm_limit", 3)
	p.frail = 1.0
	p.dislocation_chance = 1.0 if demo.get("dislocated", false) else 0.0
	_game.begin_visit(p)
	if demo.get("face_down", false):
		_game.patient.lie_face_down()
	if demo.has("audition"):
		_game.melody.audition(demo.audition)


## the keys the demo menu gives the developer besides its own: each returns a note to show.
## They set how tense the patient is and hold it there, so calm and tense can be compared at will
func keys() -> Dictionary:
	return {KEY_F3: set_tension.bind(-TENSION_STEP), KEY_F4: set_tension.bind(TENSION_STEP), KEY_F5: free_tension}


## hold the patient's tension `step` calmer (-) or tenser (+) than it is now
func set_tension(step: float) -> String:
	var from := held_tension if held_tension >= 0.0 else snappedf(_game.tension, TENSION_STEP)
	held_tension = clampf(from + step, 0.0, TENSION_MOST)
	_game.tension = held_tension
	return "Tension held at %d%%  ·  F3 calmer  ·  F4 tenser  ·  F5 lets it move again" % roundi(held_tension * 100.0)


## let the tension move as the game moves it again
func free_tension() -> String:
	held_tension = -1.0
	return ""


## the tension to use this frame: the held one if the developer is holding it, else the game's own
func tension_now(own: float) -> float:
	return held_tension if held_tension >= 0.0 else own
