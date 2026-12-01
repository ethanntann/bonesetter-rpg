class_name ReflexDirector
extends RefCounted
## Feature: the body fights back. Once a stuck joint you're pressing has given a little, the body
## answers with a reflex (breathing beat, pull, spasm: see game/reflexes), drawn from a shuffled bag
## so you meet each kind in turn. The first of each kind is the tutorial (slower, explained). The
## reflex calls the treatment back (reflex_won / reflex_lost) when it's decided.

const BRACE := 1.5                       # after you press into the red, no reflex for this long (seconds): it braces
const FIRST_DELAY := 0.5                 # seconds before the first reflex can come
const AFTER_DONE := 0.4                  # ...after one finishes
const AFTER_STOP := 0.8                  # ...after one is cut short (let go, cracked)

var current: Reflex = null               # the reflex under way (or still showing its result)

var _t: Treatment
var _bag: Array[String] = []
var _seen := {}                          # kinds met before (no tutorial)
var _next := FIRST_DELAY


func _init(treatment: Treatment) -> void:
	_t = treatment


func reset() -> void:
	current = null
	_bag.clear()
	_next = FIRST_DELAY


## cut the current reflex short
func stop() -> void:
	current = null
	_next = AFTER_STOP


## the tutorial round of a reflex is on (time runs slower)
func learning() -> bool:
	return current != null and current.learn and not current.done


## the joint a reflex is fighting over ("" if none is under way)
func active_key() -> String:
	return current.key if current and not current.done else ""


## run the reflex (or start one when it's due). Returns true if this frame's slash was used by it.
func update(dt: float, taps: int, flicked: bool) -> bool:
	if current == null:
		_maybe_start(dt)
	if current == null:
		return false
	if not _t.hands.is_holding() or not (current.key in _t.hands.held) or _t.patient.get_joint(current.key).open_wall() == null:
		stop()
		return false
	var used := flicked and not current.done
	current.update(dt, taps, flicked)
	if current != null and current.finished():  # (a slash during it may have cracked the joint and ended it)
		current = null
		_next = AFTER_DONE
	return used


## due once the joint you're pressing is near its stop, has given a little, and still owes a reflex
func _maybe_start(dt: float) -> void:
	var work := _t.held_work()
	if work.is_empty() or _t.rules.wall_close <= 0.5 or _t.rules.leaking or _t.thrust.working(work[0].key):    # (a thrust is answered by the breath)
		return
	_next -= dt
	var w: StuckWall = work[1]
	if w.reflexes_passed >= _t.profile.need_reflexes or w.give <= 0.3 or _next > 0.0:
		return
	if _t.rules.rough_now or _t.press > StuckRules.rough_press(w, _t.profile) or _t.game_time - _t.rules.last_rough_time < BRACE:
		w.spoiled = true                         # (and it won't let go without a reflex now: Treatment.earning_spare)
		w.steady = 0.0
		return                                   # pressing too hard, or just did: the body only braces, it doesn't answer
	var kind := ""
	if _t.tutorial.active:                       # (the lessons say which reflex comes, and when: each once, the first shift with none)
		kind = _t.tutorial.reflex_kind()
		if kind == "":
			_t.open_without_reflex(work[0], w)
			return
		_t.tutorial.reflex_started(kind)
	else:
		if _t.earning_spare(work[0], w, dt):
			return                               # handled so well the reflex holds off (or it has just let go without one)
		if _bag.is_empty():
			_bag = _t.profile.reflex_kinds.duplicate()
			_bag.shuffle()
		kind = _bag.pop_back()
	current = Reflex.create(kind, work[0].key, _t.profile, _t, not _seen.has(kind) or _t.tutorial.active)
	_seen[kind] = true
	match kind:
		"breath":
			Sfx.play("gasp")
			_t.say(GameData.line("breath"), false)
		"pull":
			Sfx.play("mmh")
			_t.say(GameData.line("pull"), false)
		_:
			Sfx.play("twitch")
			_t.say(GameData.line("spasm"), true)
