class_name Reflex
extends RefCounted
## A reflex: while you work a stuck joint the body fights back. Each has a coloured windup, then a
## window (shown in white) to act in, then its result lingers on screen. Pass it and the joint opens
## for the crack; fail and it hurts and locks up tighter. Subclasses: BreathReflex, PullReflex,
## SpasmReflex. They tell the treatment the outcome through `host` (reflex_won / reflex_lost).

enum Phase { NONE, WIND, WINDOW, AFTER }

const CUE := 0.25                        # seconds of windup before the window
const LINGER := 2.2                      # seconds the result stays on screen

var kind := ""
var key := ""                            # the joint
var t := 0.0
var window_end := 0.0
var cued := false
var done := false
var done_t := 0.0
var learn := false                       # first time you see this kind: slower (how it's done is on the case notes' last page)
var tense := 0.0                         # how tense they were as it began (0..1): a tense body fights harder (each kind its own way). 0 in the lessons
var result := ""
var result_ok := false
var perfect := false

var host                                 # the Treatment
var profile: PatientProfile


## learning: the first time you meet this kind (the tutorial: slower)
static func create(reflex_kind: String, joint_key: String, p: PatientProfile, treatment, learning := false) -> Reflex:
	var r: Reflex
	match reflex_kind:
		"breath":
			r = BreathReflex.new()
		"pull":
			r = PullReflex.new()
		_:
			r = SpasmReflex.new()
	r.kind = reflex_kind
	r.key = joint_key
	r.profile = p
	r.host = treatment
	r.learn = learning
	r.tense = 0.0 if treatment.tutorial.active else clampf(treatment.tension, 0.0, 1.0)
	r._setup()
	return r


func phase() -> Phase:
	if done:
		return Phase.NONE
	if t < CUE:
		return Phase.WIND
	return Phase.WINDOW if t < window_end else Phase.AFTER


## its result has been shown long enough
func finished() -> bool:
	return done and t >= done_t + LINGER


## advance: the windup, then the cue, then the reflex's own rules
func update(dt: float, taps: int, flicked: bool) -> void:
	t += dt
	if done:
		return
	if not cued:
		if t >= CUE:
			cued = true
			_on_cue()
		else:
			_wind(dt)
	_run(dt, taps, flicked)


## the mouse moved while you hold the limb
func mouse_moved(_rel: Vector2) -> void:
	pass


# ---------------- for subclasses ----------------

func _setup() -> void:
	pass


func _wind(_dt: float) -> void:
	pass


func _on_cue() -> void:
	pass


func _run(_dt: float, _taps: int, _flicked: bool) -> void:
	pass


## passed: grade 0 = perfect, 1 = great
func _win(grade: int) -> void:
	result = str(GameData.GRADES[grade][0]).to_upper() + "!"
	result_ok = true
	perfect = true
	_finish()
	host.reflex_won(self, grade)


func _lose(message: String) -> void:
	result = message
	result_ok = false
	_finish()
	host.reflex_lost(self, message)


func _finish() -> void:
	done = true
	done_t = t


# ---------------- how it looks ----------------

func color() -> Color:
	return GameData.REFLEX_COLOR[kind]


## what the reflex bar shows (see ReflexBar)
func bar(press: float) -> Dictionary:
	var hot := t >= CUE
	var z := _zone()
	var data := {"zone": z, "zone_color": Color.WHITE if hot else color(), "zone_hot": hot, "line": _line(), "dim": done}
	_fill_bar(data, press)
	if done:
		data.call = result
		data.call_color = Color("#ffd36a") if result_ok else Color("#ff5a3a")
		data.call_size = 32
	else:
		data.call = _call(hot)
		data.call_color = Color.WHITE
		data.call_size = 30 if hot else 22
	return data


## its kanji above the joint: [character, colour, opacity, scale] (empty character when hidden)
func kanji(now: float) -> Array:
	var ch: String = GameData.REFLEX_KANJI[kind]
	match phase():
		Phase.WIND:
			return [ch, color(), 1.0, 1.0 + 0.7 * maxf(0.0, 1.0 - t / 0.1) + 0.04 * sin(now * 30.0)]
		Phase.WINDOW:
			return [ch, Color.WHITE, 1.0, 1.12 + 0.45 * maxf(0.0, 1.0 - (t - CUE) / 0.08)]
		Phase.AFTER:
			return [ch, color(), 0.75, 1.0]
	return ["", Color.WHITE, 0.0, 1.0]


## how strongly the screen edge glows in its colour (0..1)
func vignette(now: float) -> float:
	match phase():
		Phase.WIND:
			return 0.35 + 0.45 * (t / CUE) * (0.6 + 0.4 * sin(now * 26.0))
		Phase.WINDOW:
			return 0.5
		Phase.AFTER:
			return 0.4
	return 0.0



## the slash prompt shows at your hand
func wants_slash() -> bool:
	return false


## how much the chest rises with it (breathing beat)
func chest() -> float:
	return 0.0


## [from, to, label] of the target zone on the bar (0..1)
## the target zone on the bar: [from, to] (shares of it)
func _zone() -> Array:
	return [0.0, 1.0]


func _line() -> float:
	return profile.hard


func _call(_hot: bool) -> String:
	return ""


func _fill_bar(data: Dictionary, press: float) -> void:
	data.fill = press
	data.fill_ok = press >= data.zone[0] and press <= data.zone[1]
