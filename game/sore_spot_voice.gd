class_name SoreSpotVoice
extends RefCounted
## Feature: they moan when you press on it. Your gripping hand (left click, where the pressure goes)
## on a stuck joint's pressure point (Patient.pressure_point, where its inflamed patch shows once found) draws
## a sound and a word over their head: a short moan and "mm" near it, the full moan and a grunt
## right on it. Pins don't count. Each joint rests a while after, but coming closer still always answers.

const NEAR := 0.08                       # a grip within this of the pressure point (metres, x body size): short moan
const ON := 0.04                         # within this: the full moan
const REST := 4.0                        # seconds a joint stays quiet after it moans...
const GAP := 0.4                         # ...and between any two moans
const WORDS_FOR := 1.4                   # seconds the word stays over their head

var _t: Treatment
var _level_was := {}                     # stuck joint key -> how close the grip was last frame (0, 1, 2)
var _heard := {}                         # stuck joint key -> loudest moan since it last rested (1, 2)
var _rest := {}                          # stuck joint key -> seconds until it rests
var _gap := 0.0


func _init(treatment: Treatment) -> void:
	_t = treatment


func reset() -> void:
	_level_was.clear()
	_heard.clear()
	_rest.clear()


func update(dt: float) -> void:
	_gap -= dt
	for k in _rest:
		_rest[k] -= dt
	var grip: Variant = null                     # where your gripping hand presses (null: not gripping)
	if _t.playing() and _t.hands.is_holding():
		grip = _t.hands.grip_point()
	for key in _t.problems_left():
		_answer(key, _level(_t.patient.get_joint(key), grip))


## 0 nowhere near, 1 near the spot, 2 right on it: how far the grip is from the joint's pressure
## point (the spot where its mark sits once you've found it)
func _level(j: Joint, grip: Variant) -> int:
	if grip == null:
		return 0
	var d := (grip as Vector3).distance_to(_t.patient.pressure_point(j))
	var size := _t.patient.size
	if d <= ON * size:
		return 2
	return 1 if d <= NEAR * size else 0


func _answer(key: String, level: int) -> void:
	if _rest.get(key, 0.0) <= 0.0:
		_heard[key] = 0
	var level_was: int = _level_was.get(key, 0)
	var closer: bool = level > level_was and level > _heard.get(key, 0)
	if closer and _gap > 0.0:
		return                                   # wait for the last moan to clear, then answer
	_level_was[key] = level
	if not closer:
		return
	Sfx.play("moan" if level == 2 else "moan_short")
	_t.exclaim(GameData.line("spot_on" if level == 2 else "spot_near"), level == 2, WORDS_FOR)
	_heard[key] = level
	_rest[key] = REST
	_gap = GAP
