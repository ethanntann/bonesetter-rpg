class_name Tutorial
extends RefCounted
## The day's first patient (CourtDay: Bo, a stable boy, there for practice): an old master teaches you
## the whole of the work on him, one thing at a time and in order, from walking up to the table to a
## patient you put right on your own. Bo lies on the table for every part. When the lessons are over
## the day goes on (Treatment.lessons_done). They can be skipped from the day's first card.
## Seven parts, each with Bo set up for what it teaches, each a run of steps. A step is:
##   what to do now, on the bottom bar (GameUI.show_lesson), its keys in gold;
##   sometimes a pause (GameUI.explain): the game stops and the master explains, with a ring round what
##   it's about on screen. It comes when that thing does (the force disc as you first press, a reflex's
##   bar as it starts, the open sign) or as the step begins;
##   and how it's known to be done, checked every frame. Done, the bar ticks and the next one comes.
## All the words are in data/tutorial_text.json (tools/tutorial_editor.html edits them): each step's
## bar line, and its pause's title and words ("" : no pause).
## It is scripted, not left to chance: the first shift comes with no reflex (press in the gold, it
## opens, flick); each reflex then comes once, where its lesson is (the breath on the shoulder's second
## shift, the pull at the hip, the spasm at the knee), and never again, even on a part done over; one
## got wrong opens the joint anyway; and a joint that's ready stays ready until you flick.
## A part ends when Bo is put right (on to the next part) or dies (that part again).

const TEXT_FILE := "res://data/tutorial_text.json"
const QUIET_FOR := 0.25                  # a pause opens only once a shift's shot and impact frame have been over this long (seconds)
const NEXT_AFTER := 0.7                  # a done step's tick shows this long before the next one (seconds)
const NEAR := 1.05                       # standing this close to the middle of him (metres, across the floor) is at the table
const MOVED_ENOUGH := 0.45                # the arm moved about this much in all (radians, ~25°) is enough to have felt it move
const READY_LONG := 999.0                # a ready joint waits this long for the flick here (seconds: as good as for ever)
## each part's reflex, where it comes: [part, the kind, after how many shifts in that part]
const REFLEXES := [[0, "breath", 1], [1, "pull", 0], [2, "spasm", 0]]

var active := false
var part := 0
var lesson := 0
var _t: Treatment
var _lessons: Array = []
var _explained := false                  # this step's pause has been shown
var merit := 0                           # the merit of every part put right (Bo goes in the ledger once, with all of it)
var _failed := ""                        # the reflex just got wrong (or let pass): the bar says to try again, and it comes again
var _quiet := 99.0                       # seconds since a shift's shot or impact frame was last on screen
var _done_at := -1.0                     # (game time) this step was done; -1: not yet
var _moved := {}                         # joint key -> how far you've moved it by hand this step (radians, all its axes)
var _last := {}                          # joint key -> its angles last frame
var _passed := {}                        # reflex kinds answered (or got wrong: it opened anyway), this whole tutorial
var _shown := {}                         # reflex kind -> [part, shifts made before it], for each that has come (each comes once)
var _player_at: Variant = null           # where you stood when a part ended (the next part starts there)
static var _text := {}
static var words_file := TEXT_FILE        # (the tests read their own fixed copy: the words are yours to change)


func _init(treatment: Treatment) -> void:
	_t = treatment


## the words (data/tutorial_text.json), read once
static func text() -> Dictionary:
	if _text.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(words_file))
		if parsed is Dictionary:
			_text = parsed
		else:
			push_error("Tutorial: %s is missing or isn't valid JSON" % words_file)
	return _text


static func _words(key: String, fallback: Variant = "") -> Variant:
	return text().get(key, fallback)


## a step's words: {bar, title, pause}
static func step_words(id: String) -> Dictionary:
	var steps: Dictionary = _words("steps", {})
	if not steps.has(id):
		push_error("Tutorial: %s has no step \"%s\"" % [TEXT_FILE, id])
		return {"bar": id, "title": "", "pause": ""}
	return steps[id]


static func part_name(i: int) -> String:
	var names: Array = _words("parts", [])
	return str(names[i]) if i < names.size() else "Part %d" % (i + 1)


## Bo, and how he lies for each part: [his spec (CourtDay.make), face down]
func _parts() -> Array:
	var bo := {"name": "Bo, stable boy", "mood": "Willing, if nervous", "talk": "specific", "harm_limit": 6,
		"threshold": 0.26, "frail": 0.5, "gentle": true, "body": "man", "look": ["#d9a97c", "#6b5a45", "#3a3330"]}
	return [
		[_with(bo, {"joints": ["arm-1"], "cracks": Vector2i(2, 2), "reflexes": ["breath"]}), false],
		[_with(bo, {"joints": ["leg-1"], "cracks": Vector2i(1, 1), "reflexes": ["pull"]}), false],
		[_with(bo, {"joints": ["knee-1"], "cracks": Vector2i(1, 1), "reflexes": ["spasm"]}), false],
		[_with(bo, {"joints": ["arch"], "cracks": Vector2i(1, 1), "reflexes": ["breath"]}), false],
		[_with(bo, {"joints": ["arm-1"], "cracks": Vector2i(1, 1), "reflexes": ["breath"], "dislocated": true}), false],
		[_with(bo, {"joints": ["elbow-1", "ankle-1"], "cracks": Vector2i(1, 2), "reflexes": ["breath"], "talk": "region"}), false],
	]


static func _with(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate()
	out.merge(b, true)
	return out


func start() -> void:
	active = true
	_t.hands.lead_to_stuck(true)                     # (his right arm anywhere moves the stuck shoulder)
	_player_at = null
	_passed.clear()
	_shown.clear()
	merit = 0
	_text = {}                                       # (read the words afresh: you may have just edited them)
	_begin_part(0)


func stop() -> void:
	active = false
	_t.hands.lead_to_stuck(false)
	_t.ui.close_explain()
	_t.ui.clear_lesson()


## a part's patient on the table, and its first step
func _begin_part(i: int) -> void:
	_t.ui.close_explain()                            # (a pause left open as the last part ended would hold the game still)
	part = i
	_failed = ""
	var p: Array = _parts()[i]
	_t.begin_visit(CourtDay.make(p[0]))
	if p[1]:
		_t.patient.lie_face_down()
	if _player_at is Transform3D:                    # (you stay where you were: no walking back up to the table each time)
		_t.player.reset_to(_player_at)
	_lessons = _lessons_for(i)
	_t.ui.reveal(part_name(i), "Part %d of %d" % [i + 1, _parts().size()], 1.6)
	_start_lesson(0)


func _start_lesson(n: int) -> void:
	lesson = n
	_explained = false
	_done_at = -1.0
	_moved.clear()
	_last.clear()
	_show_bar()


func _show_bar() -> void:
	var l: Dictionary = _lessons[lesson]
	var what: String = step_words(l.id).bar
	if l.has("hint"):
		var h: String = (l.hint as Callable).call()
		if h != "":
			what = h
	var master := str(_words("master", ""))
	if master != "":                                 # (the bar is the master talking to you: "Master Tan: ...")
		what = "[color=#c9b08f]%s:[/color] %s" % [master, what]
	_t.ui.show_lesson("Part %d of %d · %s · %d of %d" % [part + 1, _parts().size(), part_name(part), lesson + 1, _lessons.size()], what)


## call every frame while playing
func update(_dt: float) -> void:
	if not active or _lessons.is_empty():
		return
	if not _t.patient.is_settled() or _t.records.is_empty():   # (Bo lies settled, his trouble set, before anything's said: a pause stops the game)
		return
	_track_moves()
	_hold_ready()
	_quiet = _quiet + _dt if not _t.cine.is_playing() and not _t.ui.impact_playing() else 0.0
	var l: Dictionary = _lessons[lesson]
	var has_pause: bool = step_words(l.id).get("pause", "") != ""
	if not _explained and has_pause and not l.has("when") and _quiet >= QUIET_FOR:   # (a step's opening words come before anything: once the screen is quiet)
		_open_card(l)
		return
	if _done_at < 0.0:
		if (l.done as Callable).call():          # (done before its moment's words came up, say a flick the instant it was ready: they're not needed)
			_done_at = _t.game_time
			_t.ui.lesson_tick()
		elif not _explained and has_pause and _quiet >= QUIET_FOR and (l.when as Callable).call():
			_open_card(l)
		else:
			_show_bar()
		return
	if lesson + 1 < _lessons.size() and (_t.game_time - _done_at >= NEXT_AFTER or _opens_with_pause(_lessons[lesson + 1]) or _pause_due(_lessons[lesson + 1])):
		_start_lesson(lesson + 1)                    # (one whose words come first opens at once: nothing can happen in between)


## a step whose words wait for a moment that has already come (the joint ready, say): it starts at
## once, so its pause comes before you can act on that moment (flick it)
static func _pause_due(l: Dictionary) -> bool:
	return l.has("when") and str(step_words(l.id).get("pause", "")) != "" and (l.when as Callable).call()


## a step that opens on its words (a pause with no moment to wait for)
static func _opens_with_pause(l: Dictionary) -> bool:
	return not l.has("when") and str(step_words(l.id).get("pause", "")) != ""


func _open_card(l: Dictionary) -> void:
	_explained = true
	var w := step_words(l.id)
	var s: Variant = l.get("spot")
	_t.ui.explain(str(w.get("title", "")), _keys(str(w.pause)), func() -> Variant: return _spot(s))   # (where it points is found as it opens: after this frame's screen is drawn)


## [k]..[/k] picked out in gold, for the pauses and cards
static func _keys(words: String) -> String:
	return words.replace("[k]", "[color=#e8b04a]").replace("[/k]", "[/color]")


## a joint you hold that's ready waits for your flick: here, nothing runs out while you read
func _hold_ready() -> void:
	for key in _t.hands.held:
		var j := _t.patient.get_joint(key)
		var w: StuckWall = j.open_wall() if j else null
		if w != null and w.primed:
			w.ready_time = READY_LONG
			w.ready_left = READY_LONG


## something you'd do is allowed by the step you're on (Treatment.can): pressing only from the step
## that teaches it (so no reflex comes, no disc shows, before it's been explained), rolling him only
## when it's time, and never jumping (Space is for pressing here)
func allows(what: String) -> bool:
	if not active or _lessons.is_empty():
		return true
	var l: Dictionary = _lessons[lesson]
	match what:
		"jump":
			return false
		"press":
			return l.get("press", false)
		"roll":
			return l.get("roll", false)
	return true


## the reflex the joint being pressed answers with now ("" : none, it just opens): each kind once,
## where its lesson is (REFLEXES)
func reflex_kind() -> String:
	for r: Array in REFLEXES:
		if r[0] == part and not _shown.has(r[1]) and _t.shifts >= int(r[2]):
			return r[1]
	return ""


## a reflex has come: its lesson is at once the step, and its words pause the game as soon as its bar
## is on screen (the frame after; it's still winding up), so the ring is round the bar
func reflex_started(kind: String) -> void:
	_failed = ""
	if not _shown.has(kind):
		_shown[kind] = [part, _t.shifts]
	for i in _lessons.size():
		if _lessons[i].id == kind and i >= lesson:
			if i != lesson:
				_start_lesson(i)
			return


## a reflex was answered (Treatment.reflex_won); one got wrong opens the joint anyway, and counts
func on_reflex(kind: String, _won: bool) -> void:
	if active:
		_passed[kind] = true
		_failed = ""


## a reflex got wrong, or let pass: nothing opens, and the same reflex comes again when you press at
## the stop (its lesson doesn't move on until it's answered)
func on_reflex_failed(kind: String) -> void:
	if active:
		_failed = kind
		_shown.erase(kind)


## Bo walked out (put right) or died: the next part, or this one again
func visit_over(walked_out: bool) -> void:
	_t.ui.close_explain()
	_t.ui.clear_lesson()
	_player_at = _t.player.global_transform
	if not walked_out:
		var dead: Dictionary = _words("dead", {})
		_t.ui.show_card(_card(str(dead.get("heading", "")), str(dead.get("text", ""))),
			[["Again", func(): _begin_part(part)]])     # (back to the menu: Esc)
		return
	var between: Array = _words("between", [])
	var said: String = str(between[part]) if part < between.size() else ""
	if part + 1 >= _parts().size():
		_t.ui.show_card(_card(str(_words("ready_heading", "Ready")), said), [[str(_words("last_button", "Enter the palace")), _t.lessons_done]])
		return
	_t.ui.show_card(_card(str(_words("done_heading", "%s")).replace("%s", part_name(part)), said), [["Go on", func(): _begin_part(part + 1)]])


func _card(heading: String, words: String) -> String:
	return "[center][font_size=34][color=#e8b04a]%s[/color][/font_size][/center]\n\n%s" % [heading, _keys(words)]


# ---------------- what's true now ----------------

func _held(key: String) -> bool:
	return _t.hands.main_joint() == key


func _pinned(key: String) -> bool:
	return _t.hands.pin_hold(key) >= StuckRules.FULL_PIN


func _at_stop(key: String) -> bool:
	var j := _t.patient.get_joint(key)
	return j != null and j.at_wall and _held(key)


func _reflex_on(kind: String) -> bool:
	return _t.reflex != null and _t.reflex.kind == kind and not _t.reflex.done


## a reflex of this kind is on, and its bar is on screen (for its pause to point at)
func _reflex_shown(kind: String) -> bool:
	return _reflex_on(kind) and _t.ui.spot_of("reflex") != null


func _ready_to_shift(key: String) -> bool:
	var j := _t.patient.get_joint(key)
	var w: StuckWall = j.open_wall() if j else null
	return w != null and w.ready


func _free(key: String) -> bool:
	return not key in _t.problems_left()


func _near_table() -> bool:
	var hips := _t.patient.bone_world(_t.patient.bone_index("Hips"))
	var d := _t.player.global_position - hips
	d.y = 0.0
	return d.length() < NEAR


func _moved_by_hand(key: String) -> float:
	return float(_moved.get(key, 0.0))


## how far each joint you hold has been moved, added up
func _track_moves() -> void:
	var key := _t.hands.main_joint()
	if key == "":
		_last.clear()
		return
	var j := _t.patient.get_joint(key)
	if j == null:
		return
	if _last.has(key):
		var was: Array = _last[key]
		var add := 0.0
		for i in mini(was.size(), j.a.size()):
			add += absf(j.a[i] - float(was[i]))
		_moved[key] = _moved_by_hand(key) + add
	_last = {key: j.a.duplicate()}


## a lesson's spot on screen: a name the screen knows ("meter", "reflex", "tension", "todo"), or a
## Callable giving a point on the body (Vector3); null if nothing
func _spot(s: Variant) -> Variant:
	if s is String:
		return _t.ui.spot_of(s)
	if s is Callable:
		var p: Variant = (s as Callable).call()
		if p is Vector3:
			return _t.ui.screen_of(p)
	return null


func _pin_spot(key: String) -> Callable:
	return func() -> Variant:
		var spots := _t.patient.pin_spots(key)
		return spots[0] if not spots.is_empty() else null


func _on_part(body_part: String) -> Callable:
	return func() -> Variant:
		if not _t.patient.caps.has(body_part):
			return null
		var c: Dictionary = _t.patient.caps[body_part]
		return (c.pa as Vector3).lerp(c.pb, 0.5) + Vector3.UP * float(c.r)


## the range arc's marks: between the red bar and the pale bracket (or the red bar alone), out by your
## gripping hand where they're drawn, not at the joint (under your pinning arm)
func _on_arc() -> Callable:
	return func() -> Variant:
		var stuck: Variant = _t.range_readout.mark_point("stuck")
		var end: Variant = _t.range_readout.mark_point("end")
		if stuck is Vector3 and end is Vector3:
			return (stuck as Vector3).lerp(end, 0.5)
		return stuck


func _at_joint(key: String) -> Callable:
	return func() -> Variant:
		var j := _t.patient.get_joint(key)
		return j.pivot_w if j else null


# ---------------- the steps ----------------

## the pin isn't holding: the bar says so (or "": as the step says)
func _pin_hint(key: String) -> Callable:
	return func() -> String:
		if _held(key) and _t.patient.get_joint(key).at_wall and not _pinned(key):
			return str((_words("hints", {}) as Dictionary).get("pin", ""))
		return ""


## a reflex is on: the bar says how to answer it
func _tap_hint() -> Callable:
	return func() -> String:
		if _reflex_on("breath"):
			return str((_words("hints", {}) as Dictionary).get("tap", ""))
		return _again_hint("breath").call()


## a reflex just got wrong (or let pass): the bar says to go again
func _again_hint(kind: String) -> Callable:
	return func() -> String:
		return str((_words("hints", {}) as Dictionary).get("again", "")) if _failed == kind and not _reflex_on(kind) else ""


func _lessons_for(i: int) -> Array:
	match i:
		0:
			return [
				{"id": "walk", "done": _near_table},
				{"id": "pin", "spot": _pin_spot("arm-1"), "done": func(): return _pinned("arm-1")},
				{"id": "grab", "spot": _on_part("uparm-1"), "done": func(): return _held("arm-1")},
				{"id": "move", "spot": "tension", "done": func(): return _moved_by_hand("arm-1") > MOVED_ENOUGH},
				{"id": "range", "spot": _on_arc(), "when": func(): return _at_stop("arm-1"),
					"done": func(): return _t.record("arm-1").touched and (_explained or step_words("range").pause == "")},
				{"id": "press", "press": true, "when": func(): return _t.ui.spot_of("meter") != null, "spot": "meter",
					"hint": _pin_hint("arm-1"), "done": func(): return _ready_to_shift("arm-1")},
				{"id": "flick", "press": true, "when": func(): return _ready_to_shift("arm-1"), "spot": _at_joint("arm-1"),
					"done": func(): return _t.shifts >= 1},     # (any shift so far: a quick flick can land before this step begins)
				{"id": "reflex_intro", "press": true, "done": func(): return true},
				{"id": "breath", "press": true, "when": func(): return _reflex_shown("breath"), "spot": "reflex",
					"hint": _tap_hint(), "done": func(): return _passed.has("breath")},
				{"id": "again", "press": true, "done": func(): return _free("arm-1")},
			]
		1:
			return [
				{"id": "hip_take", "spot": _pin_spot("leg-1"), "done": func(): return _pinned("leg-1") and _held("leg-1")},
				{"id": "hip_press", "press": true, "hint": _pin_hint("leg-1"), "done": func(): return _t.reflex != null or _passed.has("pull")},
				{"id": "pull", "press": true, "when": func(): return _reflex_shown("pull"), "spot": "reflex", "hint": _again_hint("pull"), "done": func(): return _passed.has("pull")},
				{"id": "hip_flick", "press": true, "done": func(): return _free("leg-1")},
			]
		2:
			return [
				{"id": "knee_take", "spot": _pin_spot("knee-1"), "done": func(): return _pinned("knee-1") and _held("knee-1")},
				{"id": "knee_press", "press": true, "hint": _pin_hint("knee-1"), "done": func(): return _t.reflex != null or _passed.has("spasm")},
				{"id": "spasm", "press": true, "when": func(): return _reflex_shown("spasm"), "spot": "reflex", "hint": _again_hint("spasm"), "done": func(): return _free("knee-1")},
			]
		3:
			return [
				{"id": "roll", "roll": true, "done": func(): return _t.patient.pose_index() == 0 and not _t.patient.is_rolling()},
				{"id": "stack", "spot": _pin_spot("arch"), "done": func(): return _t.thrust.set_up()},
				{"id": "lean", "press": true, "done": func(): return _t.thrust.active() and _t.press > 0.06},
				{"id": "thrust", "press": true, "done": func(): return _free("arch")},
			]
		4:
			return [
				{"id": "socket_take", "done": func(): return _pinned("arm-1") and _at_stop("arm-1")},
				{"id": "needle", "press": true, "when": func(): return _t.ui.spot_of("meter") != null, "spot": "meter",
					"hint": _pin_hint("arm-1"), "done": func(): return _t.reduction.lined_up()},
				{"id": "swing", "press": true, "done": func(): return _free("arm-1")},
			]
	return [
		{"id": "explore", "done": _explored},
		{"id": "own", "press": true, "done": func(): return _t.problems_left().is_empty()},
	]


## the same joint on the other side ("arm1" <-> "arm-1"; "neck" : itself)
static func _mirror(key: String) -> String:
	if key.ends_with("-1"):
		return key.left(-2) + "1"
	if key.ends_with("1"):
		return key.left(-1) + "-1"
	return key


## a stuck joint found at its stop, and the same joint on the other side moved too, to tell them apart
func _explored() -> bool:
	for key in _t.problems_left():
		if _t.record(key).touched and _moved_by_hand(_mirror(key)) > 0.8:
			return true
	return false
