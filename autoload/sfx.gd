extends Node
## Autoload "Sfx". The game's sounds: synthesised when the game starts (like the web version), except
## where a recording is provided in assets/sfx (RECORDED), which is used instead.
## play("crack"), play("creak", -6.0), pluck(), phrase("perfect").
## The music's voice is here too: a plucked zither string (pluck: it can slide into a note, bend
## out of it and back, or shake, each only slightly). What it plays is Melody's business.

const RATE := 22050
const LOUD := {                       # how loud each sound plays (dB), after normalising
	"crack": 0.0, "creak": -11.0, "tick": -22.0, "tick_major": -16.0, "bump": -10.0, "slide": -12.0, "pin": -8.0,
	"gasp": -9.0, "mmh": -18.0, "twitch": -8.0,
	"grunt": -13.0, "strain": -19.0, "shiftd": -11.0, "crunch": 0.0, "die": -2.0, "sigh": -7.0,
	"pluck": -8.0, "roll": -6.0, "thunk": -4.0, "refuse": -11.0, "snap": -9.0, "moan": -12.0, "moan_short": -15.0,
	"pop": -11.0, "crackle": -9.0, "blip": -13.0,             # (pop and crackle sit under a freed joint's crack: their files hit harder)
}
## recordings: every file whose name starts so (crack_1.ogg, crack_2.ogg...), one picked at random each
## time. A recording replaces the synthesised sound of the same name (none found: the synthesised one
## is kept). assets/sfx/cut is cut from the source recordings, assets/sfx/made synthesised, both by
## tools/make_sounds.py
const RECORDED := {
	"crack": "res://assets/sfx/cut/crack_",            # a joint freed: a real bone crack
	"pop": "res://assets/sfx/made/pop_",               # a joint shifting part-way: a knuckle-like pop
	"crackle": "res://assets/sfx/made/crackle_",       # the spine going under your weight: a run of small pops
}
## the patient's voice, by body (PatientProfile.body): every sound they make with it is one of these
## (VOICE_PITCH tells them apart)
const VOICES := {"man": "res://assets/sfx/cut/grunt_man_", "woman": "res://assets/sfx/cut/grunt_woman_"}
## how each of the voice's sounds is pitched (1 = as recorded): a hurt is sharper, an effort lower
const VOICE_PITCH := {"grunt": 1.06, "strain": 0.95, "mmh": 0.9, "moan_short": 1.03}
## random pitch spread per play, so repeats don't sound identical
const PITCH_JITTER := {"crack": 0.07, "pop": 0.1, "crackle": 0.06, "thunk": 0.08, "moan": 0.04, "moan_short": 0.04, "grunt": 0.05, "strain": 0.05, "mmh": 0.04}
## short phrases on the C major pentatonic (C D E G A, the breathing reflex's scale), plucked as a
## quick strum, for moments in the game
const PHRASES := {
	"perfect": ["C5", "E5", "G5"],                       # bright and rising
	"great": ["G4", "C5"],
	"found": ["E4"],
	"lost": ["A3", "E3"],                                # falling away
	"crack": ["C3", "G3", "C4"],
	"crack_full": ["C3", "G3", "C4", "E4", "G4", "C5"],
}
## the note for each fifth of give: the joint climbs the scale as it loosens
const GIVE_STEPS := ["C4", "D4", "E4", "G4", "A4"]
## sounds from the patient's own voice: one voice at a time, so a new one cuts the last one off
const VOICE := ["moan", "moan_short", "grunt", "strain", "mmh"]
const NOTES := [293.66, 392.0, 440.0, 493.88, 587.33, 739.99]

var _streams := {}                    # name -> [AudioStreamWAV variants]
var _plucks := {}                     # frequency -> AudioStreamWAV (the zither)
var _bends := {}                      # player -> the Tween shaping its pitch (a slide, a bend, a shake)
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _voice: AudioStreamPlayer       # the patient's voice (VOICE sounds)
var voice := "man"                   # whose voice it is (a VOICES key): set as each patient comes in
var babble_pitch := 1.0              # how high their babble is (1: BABBLE_HZ): set as each patient comes in
var _letters := {}                   # a letter -> its blip (AudioStreamWAV)
var _babblers: Array[AudioStreamPlayer] = []
var _next_babbler := 0


const START_MUTED := false              # the game starts with sound on; the Esc menu turns it off


func _ready() -> void:
	set_muted(START_MUTED)
	for i in 14:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_build()
	_voice = AudioStreamPlayer.new()
	add_child(_voice)
	for i in 3:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_babblers.append(p)


## all sound off (true) or on: the master bus
func set_muted(on: bool) -> void:
	AudioServer.set_bus_mute(0, on)


func is_muted() -> bool:
	return AudioServer.is_bus_mute(0)


func play(sound: String, extra_db := 0.0, pitch := 1.0) -> void:
	var list: Array = _streams.get(sound, [])
	if sound in VOICE:
		list = _streams.get("voice_" + voice, list)
	if list.is_empty():
		return
	var jitter: float = PITCH_JITTER.get(sound, 0.0)
	var stream: AudioStream = list[randi() % list.size()]
	var db: float = LOUD.get(sound, -6.0) + extra_db
	pitch *= randf_range(1.0 - jitter, 1.0 + jitter) * float(VOICE_PITCH.get(sound, 1.0))
	if sound in VOICE:
		_speak(stream, db, pitch)
	else:
		_start(stream, db, pitch)


# ---------------- babble: speech as a blip per letter ----------------
# What they say is spoken as it's written out, a blip for each letter: not words, but a voice. Every
# letter has its own blip, so the same word always sounds the same: a vowel sung through the shape of
# the mouth (two formants on a buzz), and a consonant before it (a tap, a hiss, a hum) where it has
# one. Each patient's voice is its own pitch (babble_pitch), and a question rises at the end.

const BABBLE_HZ := 190.0                 # the buzz the blips are made at (babble_pitch 1)
const BLIP := 0.075                      # each blip's length (seconds)
## the vowels' mouth shapes: [first formant, second formant] (Hz)
const VOWELS := {"a": [800.0, 1250.0], "e": [520.0, 1850.0], "i": [320.0, 2300.0], "o": [520.0, 900.0],
	"u": [340.0, 780.0], "ae": [680.0, 1700.0], "er": [480.0, 1350.0]}
## each letter: its vowel, and the consonant before it ("": none; "tap" a burst, "hiss" bright noise,
## "huff" dull noise, "hum" a voiced murmur)
const LETTERS := {
	"a": ["a", ""], "b": ["i", "tap"], "c": ["i", "hiss"], "d": ["i", "tap"], "e": ["e", ""],
	"f": ["e", "huff"], "g": ["i", "tap"], "h": ["ae", "huff"], "i": ["i", ""], "j": ["ae", "hiss"],
	"k": ["ae", "tap"], "l": ["e", "hum"], "m": ["e", "hum"], "n": ["e", "hum"], "o": ["o", ""],
	"p": ["i", "tap"], "q": ["u", "tap"], "r": ["er", "hum"], "s": ["e", "hiss"], "t": ["i", "tap"],
	"u": ["u", ""], "v": ["i", "huff"], "w": ["u", "hum"], "x": ["e", "hiss"], "y": ["ae", "hum"],
	"z": ["i", "hiss"],
}
const QUESTION_RISE := 0.25              # a question ends this much higher
const PITCH_WOBBLE := 0.035              # each blip's pitch strays this much at random


## the blip for one letter of `line` (at `index`), as it's written out: a letter has its blip, a
## space or a mark nothing. Pitched to the speaker, a little astray each time, rising through the end
## of a question; louder when it hurts (bad)
func babble(line: String, index: int, bad := false) -> void:
	var c := line[index].to_lower()
	if not _letters.has(c):
		return
	var through := float(index) / maxf(line.length() - 1, 1.0)
	var pitch := babble_pitch * randf_range(1.0 - PITCH_WOBBLE, 1.0 + PITCH_WOBBLE)
	if line.strip_edges().ends_with("?"):
		pitch *= 1.0 + QUESTION_RISE * smoothstep(0.6, 1.0, through)
	elif bad:
		pitch *= 1.08
	var p := _babblers[_next_babbler % _babblers.size()]
	_next_babbler += 1
	p.stream = _letters[c]
	p.volume_db = LOUD.blip + (3.0 if bad else 0.0)
	p.pitch_scale = pitch
	p.play()


func _make_letters() -> void:
	for c: String in LETTERS:
		var b := _buf(BLIP + 0.03)
		var start := 0.0
		match LETTERS[c][1]:
			"tap":
				_noise(b, 2600.0, 1.0, 0.006, 0.5)
				start = 0.008
			"hiss":
				_noise(b, 5200.0, 1.2, 0.03, 0.22, 0.0, "highpass", 0.005)
				start = 0.022
			"huff":
				_noise(b, 1400.0, 0.8, 0.025, 0.18, 0.0, "bandpass", 0.004)
				start = 0.018
			"hum":
				_osc_filtered(b, "triangle", BABBLE_HZ, BABBLE_HZ * 0.97, 0.03, 0.25, 0.004, 400.0)
				start = 0.012
		_vowel(b, VOWELS[LETTERS[c][0]], start)
		_letters[c] = _wav(b)


## a sung vowel from `t0`: a buzz falling a little in pitch, shaped by the mouth (two formants)
func _vowel(b: PackedFloat32Array, formants: Array, t0: float) -> void:
	var buzz := _buf(BLIP)
	_osc(buzz, "saw", BABBLE_HZ, BABBLE_HZ * 0.9, BLIP, 1.0, 0.0, 0.006)
	var f1 := buzz.duplicate()
	var f2 := buzz.duplicate()
	_filter(f1, "bandpass", formants[0], 4.0)
	_filter(f2, "bandpass", formants[1], 6.0)
	var i0 := int(t0 * RATE)
	for k in buzz.size():
		if i0 + k >= b.size():
			break
		b[i0 + k] += f1[k] + 0.6 * f2[k] + 0.05 * buzz[k]


## the patient's voice: whatever it was saying stops, and this starts
func _speak(stream: AudioStream, db: float, pitch: float) -> void:
	_voice.stop()
	_voice.stream = stream
	_voice.volume_db = db
	_voice.pitch_scale = pitch
	_voice.play()


## play one of PHRASES, a note every `gap` seconds (real time, so slow motion doesn't drag it)
func phrase(phrase_name: String, gap := 0.07, extra_db := 0.0) -> void:
	var notes: Array = PHRASES.get(phrase_name, [])
	for i in notes.size():
		var f := note_hz(notes[i])
		if i == 0:
			pluck(f, extra_db)
		else:
			get_tree().create_timer(gap * i, true, false, true).timeout.connect(pluck.bind(f, extra_db))


## a note name like "C4" or "A2" as a frequency (A4 = 440 Hz)
func note_hz(note: String) -> float:
	const STEPS := {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
	var midi: int = 12 * (int(note.substr(1)) + 1) + STEPS[note[0]]
	return 440.0 * pow(2.0, (midi - 69) / 12.0)


const SLIDE_TIME := 0.06                # a slide into a note takes this long (seconds): a flick of the finger, not a swoop
const BEND_AFTER := 0.12                # a bend starts this long after the pluck...
const BEND_UP := 0.1                    # ...takes this long to press the string up...
const BEND_BACK := 0.16                 # ...and this long to let it back
const SHAKE_AFTER := 0.2                # a shake (vibrato) starts this long after the pluck...
const SHAKE_TIME := 0.5                 # ...lasts this long...
const SHAKE_RATE := 5.0                 # ...at this many shakes a second...
const SHAKE_DEPTH := 0.005              # ...this wide (share of the pitch: under a tenth of a semitone)

## a plucked zither note (a random one from the scale unless given).
## ornament: "" plain; "slide": it slides in from other_hz; "bend": the string is pressed up to
## other_hz and let back; "shake": it wavers (vibrato)
func pluck(f := 0.0, extra_db := 0.0, ornament := "", other_hz := 0.0) -> void:
	if f <= 0.0:
		f = NOTES[randi() % NOTES.size()]
	var best := _nearest(_plucks, f)
	var p := _start(_plucks[best], LOUD.pluck + extra_db, f / best)
	var at := f / best
	var other := other_hz / best if other_hz > 0.0 else at
	match ornament:
		"slide":
			p.pitch_scale = other
			_shape(p).tween_property(p, "pitch_scale", at, SLIDE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		"bend":
			var bend := _shape(p)
			bend.tween_interval(BEND_AFTER)
			bend.tween_property(p, "pitch_scale", other, BEND_UP).set_trans(Tween.TRANS_SINE)
			bend.tween_property(p, "pitch_scale", at, BEND_BACK).set_trans(Tween.TRANS_SINE)
		"shake":
			var shake := _shape(p)
			shake.tween_interval(SHAKE_AFTER)
			shake.tween_method(func(turn: float) -> void: p.pitch_scale = at * (1.0 + SHAKE_DEPTH * sin(turn)), 0.0, TAU * SHAKE_RATE * SHAKE_TIME, SHAKE_TIME)


## the frequency in a set of recorded notes nearest f
static func _nearest(notes: Dictionary, f: float) -> float:
	var best := 0.0
	for k: float in notes:
		if best == 0.0 or absf(log(k / f)) < absf(log(best / f)):
			best = k
	return best


## a fresh tween on a player's pitch (the last one on it stops)
func _shape(p: AudioStreamPlayer) -> Tween:
	if _bends.has(p) and (_bends[p] as Tween).is_valid():
		(_bends[p] as Tween).kill()
	var t := create_tween()
	_bends[p] = t
	return t


func _start(stream: AudioStream, db: float, pitch: float) -> AudioStreamPlayer:
	var p: AudioStreamPlayer = null
	for q in _players:
		if not q.playing:
			p = q
			break
	if p == null:
		p = _players[_next % _players.size()]
		_next += 1
	if _bends.has(p) and (_bends[p] as Tween).is_valid():
		(_bends[p] as Tween).kill()                  # (whatever was shaping the last note on this player)
	p.stream = stream
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()
	return p


# ---------------- the sounds ----------------

func _build() -> void:
	var v: Array = []
	for i in 3:                                   # a crack: a deep thump and a sharp cavitation pop
		var b := _buf(0.5)
		_osc(b, "sine", 130.0, 35.0, 0.4, 0.9)
		_noise(b, 160.0, 0.7, 0.25, 0.5, 0.0, "lowpass")
		_noise(b, randf_range(1800.0, 4200.0), 1.4, 0.04, 1.0)
		_osc(b, "square", randf_range(2200.0, 3200.0), 900.0, 0.012, 0.22)
		v.append(_wav(b))
	_streams.crack = v
	for sound in RECORDED:
		var found := _recordings(RECORDED[sound])
		if not found.is_empty():
			_streams[sound] = found
	for body in VOICES:
		var found := _recordings(VOICES[body])
		if not found.is_empty():
			_streams["voice_" + body] = found
	v = []
	for i in 3:                                   # a creak: a low drum hit, its pitch falling to C2 (in the
		var b := _buf(0.3)                        # key of the plucked notes), with a little stick click on top
		_osc(b, "sine", note_hz("C3") * randf_range(0.97, 1.03), note_hz("C2"), 0.26, 1.0, 0.0, 0.002)
		_noise(b, 180.0, 0.8, 0.05, 0.45, 0.0, "lowpass")
		_noise(b, randf_range(900.0, 1300.0), 2.0, 0.012, 0.18)
		v.append(_wav(b))
	_streams.creak = v
	# the protractor's lines as you move a joint past them: a small woody tick, fuller on the long lines
	_one("tick", 0.03, func(b): _noise(b, 2600.0, 3.0, 0.015, 0.5); _osc(b, "sine", 1900.0, 1700.0, 0.02, 0.3))
	_one("tick_major", 0.05, func(b): _noise(b, 1500.0, 2.5, 0.025, 0.5); _osc(b, "sine", 1100.0, 950.0, 0.04, 0.4))
	_one("bump", 0.15, func(b): _osc(b, "sine", 150.0, 110.0, 0.1, 0.18); _noise(b, 500.0, 2.0, 0.05, 0.12))
	_one("slide", 0.35, func(b): _noise(b, 300.0, 1.0, 0.3, 0.12, 0.0, "lowpass"))
	_one("pin", 0.15, func(b): _osc(b, "sine", 180.0, 120.0, 0.1, 0.2); _noise(b, 600.0, 2.0, 0.05, 0.12))
	_one("gasp", 0.3, func(b): _noise(b, 2600.0, 1.5, 0.28, 0.14, 0.0, "highpass"); _osc(b, "sine", 520.0, 880.0, 0.22, 0.03, 0.0, 0.05))
	_one("mmh", 0.75, func(b): _osc_filtered(b, "triangle", 150.0, 138.0, 0.7, 0.12, 0.08, 420.0))
	_one("twitch", 0.1, func(b): _noise(b, 900.0, 3.0, 0.05, 0.22); _osc(b, "sine", 320.0, 190.0, 0.06, 0.12))
	_one("grunt", 0.35, func(b): _osc_filtered(b, "saw", 160.0, 92.0, 0.32, 0.2, 0.02, 650.0); _noise(b, 400.0, 1.0, 0.25, 0.12, 0.0, "lowpass"))
	_one("strain", 0.45, func(b): _osc_filtered(b, "triangle", 200.0, 170.0, 0.4, 0.1, 0.08, 500.0))
	_one("shiftd", 0.65, func(b): _osc(b, "sine", 300.0, 200.0, 0.5, 0.06, 0.0, 0.05); _osc(b, "sine", 450.0, 300.0, 0.5, 0.04, 0.1, 0.05))
	_one("crunch", 0.8, func(b):
		_osc(b, "sine", 95.0, 28.0, 0.7, 1.0)
		_noise(b, 280.0, 0.7, 0.5, 1.0, 0.0, "lowpass")
		var t := 0.0
		for i in 6:
			_noise(b, randf_range(600.0, 1500.0), 2.2, 0.06, 0.9, t)
			t += randf_range(0.02, 0.05)
		_osc(b, "saw", 240.0, 55.0, 0.35, 0.18))
	_one("die", 4.0, func(b):
		_osc(b, "sine", 82.0, 78.0, 4.0, 0.45, 0.0, 0.01)
		_osc(b, "sine", 164.0, 160.0, 3.0, 0.12, 0.0, 0.01)
		_osc(b, "sine", 247.0, 240.0, 2.5, 0.05, 0.0, 0.01)
		_noise(b, 120.0, 0.6, 1.2, 0.3, 0.0, "lowpass"))
	_one("sigh", 1.6, func(b): _sigh(b))
	_one("roll", 0.5, func(b): _noise(b, 250.0, 0.8, 0.45, 0.2, 0.0, "lowpass"); _osc(b, "sine", 120.0, 80.0, 0.3, 0.12))
	_one("thunk", 0.2, func(b): _osc(b, "sine", 95.0, 55.0, 0.16, 0.9); _noise(b, 260.0, 0.9, 0.08, 0.5, 0.0, "lowpass"))
	# "not yet": two soft, dull knocks, the second lower (uh-uh)
	_one("refuse", 0.22, func(b):
		_osc(b, "sine", 175.0, 135.0, 0.06, 0.4); _noise(b, 340.0, 1.2, 0.04, 0.22, 0.0, "lowpass")
		_osc(b, "sine", 140.0, 100.0, 0.08, 0.36, 0.1); _noise(b, 280.0, 1.2, 0.05, 0.2, 0.1, "lowpass"))
	# a joint tensing back up: an elastic snap, a crack of high noise falling into a low thump
	_one("snap", 0.2, func(b):
		_noise(b, 3200.0, 1.5, 0.02, 0.5, 0.0, "highpass")
		_osc(b, "sine", 900.0, 160.0, 0.07, 0.35)
		_noise(b, 420.0, 1.0, 0.12, 0.3, 0.012, "lowpass"))
	_make_letters()
	# zither strings spread over G2..G5; a note plays from the nearest, pitched to fit
	for f in [98.0, 130.81, 174.61, 220.0, 293.66, 392.0, 523.25, 659.25, 783.99]:
		_plucks[f] = _zither(f, 3.0)


## every sound file whose path starts with `prefix` (in an exported game the folder lists the
## imported files under other names: .import / .remap, which are read back to the file's own)
static func _recordings(prefix: String) -> Array:
	var out := []
	var dir := prefix.get_base_dir()
	var start := prefix.get_file()
	var seen := {}
	for f in DirAccess.get_files_at(dir):
		var name := f.trim_suffix(".import").trim_suffix(".remap")
		if name.begins_with(start) and name.get_extension() in ["ogg", "wav", "mp3"] and not seen.has(name):
			seen[name] = true
	var names := seen.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	for name: String in names:
		var path := dir.path_join(name)
		if ResourceLoader.exists(path):
			out.append(load(path))
	return out


func _one(sound: String, sec: float, make: Callable) -> void:
	var b := _buf(sec)
	make.call(b)
	_streams[sound] = [_wav(b)]


func _buf(sec: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(sec * RATE))
	return b


## an oscillator sweeping f0 -> f1 (exponentially), quick attack then an exponential fade
func _osc(b: PackedFloat32Array, type: String, f0: float, f1: float, dur: float, gain: float, t0 := 0.0, att := 0.002) -> void:
	var i0 := int(t0 * RATE)
	var n := int(dur * RATE)
	var ph := 0.0
	for k in n:
		var i := i0 + k
		if i >= b.size():
			break
		var u := float(k) / n
		ph += f0 * pow(f1 / f0, u) / RATE
		var fr := ph - floorf(ph)
		var x := 0.0
		match type:
			"sine": x = sin(TAU * ph)
			"square": x = 1.0 if fr < 0.5 else -1.0
			"triangle": x = 4.0 * absf(fr - 0.5) - 1.0
			_: x = 2.0 * fr - 1.0
		var tt := float(k) / RATE
		var env := gain * tt / att if tt < att else gain * pow(0.0001 / gain, (tt - att) / maxf(dur - att, 0.001))
		b[i] += x * env


func _osc_filtered(b: PackedFloat32Array, type: String, f0: float, f1: float, dur: float, gain: float, att: float, cutoff: float) -> void:
	var tmp := _buf(dur)
	_osc(tmp, type, f0, f1, dur, gain, 0.0, att)
	_filter(tmp, "lowpass", cutoff, 0.7)
	for i in mini(tmp.size(), b.size()):
		b[i] += tmp[i]


## filtered white noise, fading out exponentially
## att: seconds to fade in (0 = starts at full, a click)
func _noise(b: PackedFloat32Array, freq: float, q: float, dur: float, gain: float, t0 := 0.0, type := "bandpass", att := 0.0) -> void:
	var tmp := _buf(dur)
	for i in tmp.size():
		tmp[i] = randf() * 2.0 - 1.0
	_filter(tmp, type, freq, q)
	var i0 := int(t0 * RATE)
	for k in tmp.size():
		var i := i0 + k
		if i >= b.size():
			break
		var tt := float(k) / RATE
		var rise := minf(1.0, tt / att) if att > 0.0 else 1.0
		b[i] += tmp[k] * gain * pow(0.0001 / gain, tt / dur) * rise


## a biquad filter (lowpass, highpass or bandpass), in place
func _filter(b: PackedFloat32Array, type: String, freq: float, q: float) -> void:
	var w0 := TAU * minf(freq, RATE * 0.45) / RATE
	var cw := cos(w0)
	var al := sin(w0) / (2.0 * maxf(q, 0.05))
	var b0 := 0.0
	var b1 := 0.0
	var b2 := 0.0
	match type:
		"lowpass":
			b0 = (1.0 - cw) / 2.0
			b1 = 1.0 - cw
			b2 = b0
		"highpass":
			b0 = (1.0 + cw) / 2.0
			b1 = -(1.0 + cw)
			b2 = b0
		_:
			b0 = al
			b2 = -al
	var a0 := 1.0 + al
	var a1 := -2.0 * cw
	var a2 := 1.0 - al
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for i in b.size():
		var x := b[i]
		var y := (b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		b[i] = y


## a sigh: noise whose brightness falls as the breath runs out
func _sigh(b: PackedFloat32Array) -> void:
	var x1 := 0.0
	var y := 0.0
	for i in b.size():
		var tt := float(i) / RATE
		var cut := lerpf(1100.0, 350.0, clampf(tt / 1.4, 0.0, 1.0))
		var k := 1.0 - exp(-TAU * cut / RATE)
		y += (randf() * 2.0 - 1.0 - y) * k
		x1 += (y - x1) * k
		var env := clampf(tt / 0.2, 0.0, 1.0) * clampf((1.5 - tt) / 1.3, 0.0, 1.0)
		b[i] = x1 * 0.6 * env


## a plucked string (Karplus-Strong)
const PLUCK_AT := 6                     # the string is plucked a sixth of the way along (near the bridge: a thin, bright start)
const STRING_BRIGHT := 0.26             # how much each trip round the string dulls it (lower: brighter, rings longer)
const STRING_KEEPS := 0.9984            # how much of the sound is left after each trip round the string

## a zither string (a guzheng's): a metal-bright pluck near the bridge, the nail's click, a long ring
func _zither(f: float, sec: float) -> AudioStreamWAV:
	var b := _buf(sec)
	var n := int(RATE / f)
	var burst := PackedFloat32Array()
	burst.resize(n)
	var p := 0.0
	for i in n:                                      # the pluck: a burst of noise, a little darkened
		p = p * 0.35 + (randf() * 2.0 - 1.0) * 0.65
		burst[i] = p
	var hollow := maxi(1, int(n / float(PLUCK_AT)))  # ...with the hollow that plucking near one end leaves in it
	for i in n:
		b[i] = burst[i] - 0.85 * burst[(i + n - hollow) % n]
	for i in range(n, b.size()):                     # the string: round and round, losing a little each time, the top first
		b[i] = STRING_KEEPS * ((1.0 - STRING_BRIGHT) * b[i - n] + STRING_BRIGHT * b[i - n - 1])
	_noise(b, 3600.0, 1.2, 0.012, 0.22, 0.0, "highpass")     # the nail on the string
	return _wav(b)



func _wav(b: PackedFloat32Array, normalise := true) -> AudioStreamWAV:
	var peak := 0.0001
	for x in b:
		peak = maxf(peak, absf(x))
	var g := 0.8 / peak if normalise else 0.8
	var bytes := PackedByteArray()
	bytes.resize(b.size() * 2)
	for i in b.size():
		bytes.encode_s16(i * 2, int(clampf(b[i] * g, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w
