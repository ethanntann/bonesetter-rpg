class_name BreathReflex
extends Reflex
## Breathing beat: after the windup they breathe in a steady rhythm. Tap on each exhale, within a
## tenth of a second of the beat (a twentieth for perfect). Early or missed beats fail it.
## Each beat you hit plucks a note. Outside the tutorial the notes walk up or down one of the five
## shapes of the C major pentatonic (C D E G A, the gong-shang-jue-zhi-yu scale), the run is 3 to 8
## breaths long, and the tempo varies around the patient's own.

const HIT_WINDOW := 0.1
const PERFECT_WINDOW := 0.05
const TUTORIAL_NOTES := [392.0, 493.88, 587.33, 739.99]
## the five shapes of the C major pentatonic on a guitar neck (CAGED), 12 notes each, low to high
const SHAPES := [
	["E2", "G2", "A2", "C3", "D3", "E3", "G3", "A3", "C4", "D4", "E4", "G4"],   # C shape
	["G2", "A2", "C3", "D3", "E3", "G3", "A3", "C4", "D4", "E4", "G4", "A4"],   # A shape
	["A2", "C3", "D3", "E3", "G3", "A3", "C4", "D4", "E4", "G4", "A4", "C5"],   # G shape
	["C3", "D3", "E3", "G3", "A3", "C4", "D4", "E4", "G4", "A4", "C5", "D5"],   # E shape
	["D3", "E3", "G3", "A3", "C4", "D4", "E4", "G4", "A4", "C5", "D5", "E5"],   # D shape
]
const RUN := Vector2i(3, 8)              # how many breaths a round lasts (outside the tutorial)
## tempo: 1 = the patient's own pace (the usual), lower is slower, higher is faster
const TEMPOS := [1.0, 1.0, 1.0, 0.8, 1.25, 1.45]
const TENSE_FASTER := 0.3                # fully tense, they breathe this much faster
const LEARN_SLOWER := 1.4                # learning it (the lessons, or the first time you meet it): the breaths this much further apart

var period := 1.0
var beats: Array[float] = []             # when each exhale lands
var hits: Array[int] = []                # 0 not yet, 1 great, 2 perfect
var hit_t: Array[float] = []             # when each was hit (-1: not yet): its dot swells
var notes: Array[float] = []             # the note each beat plucks (Hz)


func _setup() -> void:
	var count := profile.beats
	var tempo := 1.0
	if learn:
		notes.assign(TUTORIAL_NOTES)
	else:
		count = randi_range(RUN.x, RUN.y)
		tempo = TEMPOS.pick_random()
		notes.assign(_run_of_notes(count))
	period = profile.beat / tempo / (1.0 + TENSE_FASTER * tense) * (LEARN_SLOWER if learn else 1.0) * randf_range(0.95, 1.05)
	for i in range(1, count + 1):
		beats.append(CUE + period * i)
		hits.append(0)
		hit_t.append(-1.0)
	window_end = beats[-1] + HIT_WINDOW


## `count` notes in a row up or down one shape, starting somewhere along it
static func _run_of_notes(count: int) -> Array[float]:
	var shape: Array = SHAPES.pick_random()
	var start := randi_range(0, shape.size() - count)
	var run := shape.slice(start, start + count)
	if randf() < 0.5:
		run.reverse()
	var out: Array[float] = []
	for n in run:
		out.append(Sfx.note_hz(n))
	return out



func _run(_dt: float, taps: int, _flicked: bool) -> void:
	var next := hits.find(0)
	var beat_t: float = beats[next] if next >= 0 else INF
	if taps > 0 and t >= beats[0] - 0.3:
		if absf(t - beat_t) <= HIT_WINDOW:
			_hit(next, absf(t - beat_t) <= PERFECT_WINDOW)
		else:
			_lose("Early")
			return
	elif t > beat_t + HIT_WINDOW:
		_lose("Missed")
		return
	if not hits.has(0):
		_win(0 if hits.all(func(h): return h == 2) else 1)


func _hit(i: int, perfect_hit: bool) -> void:
	hits[i] = 2 if perfect_hit else 1
	hit_t[i] = t
	if host.get("melody") != null:                   # each breath caught is the next note of the visit's melody
		host.melody.step(0.0 if perfect_hit else -4.0)
	else:
		Sfx.pluck(notes[i % notes.size()], 0.0 if perfect_hit else -4.0)
	host.jerk = maxf(host.jerk, 0.45 if perfect_hit else 0.25)
	host.pop_at(key, "PERFECT" if perfect_hit else "GREAT", "gold" if perfect_hit else "jade", GameUI.NOTES_Y, true)   # (every beat's grade, the moment it's hit)


## the chest: drawing breath during the windup, then rising and falling on the beat
func chest() -> float:
	if done:
		return 0.0
	if t < CUE:
		return t / CUE
	return 0.5 - 0.5 * cos(TAU * (t - CUE) / period)



func _zone() -> Array:
	return [0.085, 0.155]


func _line() -> float:
	return 0.12


func _call(hot: bool) -> String:
	return "TAP" if hot else ""


## dots slide toward the line, one per exhale
func _fill_bar(data: Dictionary, _press: float) -> void:
	var now := done_t if done else t
	var dots: Array = []
	for i in beats.size():
		var c := Color("#d9b8ff")
		if hits[i] == 2:
			c = Color("#ffd36a")
		elif hits[i] == 1:
			c = Color("#7fe8a8")
		elif done and not result_ok and now > beats[i]:
			c = Color("#ff5a3a")
		dots.append([0.12 + (beats[i] - now) / 1.6, c, (t - hit_t[i]) if hit_t[i] >= 0.0 else -1.0])   # (and how long since it was hit: it swells and shrinks back)
	data.beats = dots
