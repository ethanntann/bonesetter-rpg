class_name Melody
extends RefCounted
## Feature: the visit's music. Nothing is a fixed tune. When your hands find a stuck spot, a melody
## is made up on the spot and its first note sounds. From then on every musical moment, whatever
## the mechanic, plays the notes that come next in that same line: each bit the joint gives, each
## breath you catch, a reflex passed, a shift. A fumbled reflex plays the last notes back, falling;
## the shift that frees the joint walks the line home to its key note and lets it ring. The next
## stuck spot you find starts a new melody.
##
## A melody is in one of two characters, both on a five-note scale (one of the five pentatonic
## modes, in a random key), the way Chinese and Mongolian music is:
## - "silk": the zither music of the Chinese court. It moves by step and turns around a note,
##   repeats notes, and is dressed with quick grace notes and, now and then, a slight slide into a
##   note or a string pressed to nudge a note up and back. Runs of notes go evenly and broaden at
##   the end.
## - "steppe": Mongolian. It leaps by fourths, fifths and whole octaves and then hangs on a long
##   note, which sometimes shakes a little. Runs of notes go at a gallop: long, short-short.
## It is one line, so it never plays two things at once. Notes asked for while others are still
## to sound wait their turn (a note for the joint giving, in the middle of a run), and a moment
## that matters more takes over: a shift or a fumble cuts short whatever was still to come, and
## the line carries on from the last note that actually sounded.
## One instrument plays both: a plucked zither string. The ornaments are kept small: a slide or a
## bend moves the pitch by well under a semitone.
## A melody is built as phrases of four notes from a few small shapes, in the plan A, A again a
## step away, B, then A brought to rest, twice over, so it sounds composed rather than wandering.

## the five modes of the pentatonic scale, as semitones above the key note (their Chinese names)
const MODES := {
	"gong": [0, 2, 4, 7, 9], "shang": [0, 2, 5, 7, 10], "jue": [0, 3, 5, 8, 10],
	"zhi": [0, 2, 5, 7, 9], "yu": [0, 3, 5, 7, 10],
}
## each character: the modes it favours, its phrase shapes (scale steps from the phrase's first
## note; 3 steps is about a fifth, 5 an octave), how often each ornament dresses a note, and how a
## run of notes is spaced (beats from the first note, repeating)
const CHARACTERS := {
	"silk": {
		"modes": ["gong", "gong", "zhi", "zhi", "shang", "yu"],
		"shapes": [[0, 1, 2, 1], [0, -1, 0, 1], [0, 1, 0, -1], [0, 2, 1, 0], [0, 0, 1, 2], [0, 1, 3, 2], [0, -2, -1, 0], [2, 1, 0, 0]],
		"grace": 0.24, "slide": 0.07, "bend_at_rest": 0.12, "shake_at_rest": 0.3,
		"beats": [0.0, 1.0, 2.0, 3.0], "last_longer": 1.6,
	},
	"steppe": {
		"modes": ["yu", "yu", "zhi", "jue", "gong"],
		"shapes": [[0, 3, 2, 3], [0, 3, 3, 2], [0, -2, 0, 3], [0, 5, 3, 2], [0, 3, 1, 0], [0, 0, 3, 2], [0, 2, 3, 5], [3, 2, 0, 0]],
		"grace": 0.1, "slide": 0.1, "bend_at_rest": 0.05, "shake_at_rest": 0.45,
		"beats": [0.0, 2.0, 3.0, 4.0], "last_longer": 1.0,                    # (a gallop: long, short-short)
	},
}
const KEY_FROM := 55                     # the lowest key note (MIDI: G3)...
const KEYS := 10                         # ...and how many semitones up from it a key may be
const PHRASE := 4                        # notes to a phrase
const LOWEST := -3                       # the line stays between this many scale steps below the key note...
const HIGHEST := 8                       # ...and this many above
const RESTS := [0, 3, 5]                 # the notes a phrase may come to rest on: the key note, its fifth, the key note above
const BEAT := 0.085                      # a beat of a run of notes (seconds), at the usual pace
const USUAL_GAP := 0.07                  # callers give a run's pace as a gap between notes: this one is the usual pace
const GRACE_BEFORE := 0.055              # a grace note sounds this long before its note (seconds)...
const GRACE_DB := -7.0                   # ...this much quieter
const GRACE_ROOM := 0.11                 # ...and only where the note before it is at least this far off (seconds): in a quick run there's no room for one
const FALL_OCTAVE := 12                  # a fumble's notes sound this many semitones lower
const SLIDE_FROM := 0.6                  # a slide comes into its note from this far off (semitones)...
const BEND_TO := 0.7                     # ...and a bend presses the note up this far and lets it back
const BEHIND_MOST := 0.5                 # a single note never waits its turn longer than this (seconds): it takes over instead
const RING := 0.22                       # the line's last note rings this long before anything follows it (seconds)
const ROLL_CHANCE := 0.25                # how often the freed joint's last note is followed by a roll (the rest of the time it just rings)
const TREMOLO := 6                       # the last note of all is rolled: this many quick plucks...
const TREMOLO_GAP := 0.06                # ...this far apart (seconds)

var character := ""                      # "silk" or "steppe" ("" before the first melody)
var mode := ""                           # the mode of the melody now playing
var key := 0                             # its key note (MIDI)
var heard: Array[int] = []               # every note sounded this visit (MIDI), in order...
var heard_at: Array[float] = []          # ...and when each sounded (seconds, the game's clock)

var _t: Treatment
var _line: Array[int] = []               # the melody, as scale steps from the key note
var _dress: Array[String] = []           # how each note is ornamented: "", "grace_up", "grace_down", "slide", "bend", "shake"
var _at := 0                             # the next note to play
var _sounded := 0                        # how far along the line the notes have actually sounded (the rest are still to come)
var _free_at := 0.0                      # when the last note asked for will have sounded (seconds, the game's clock): the next waits till then
var _take := 0                           # which take this is: notes still to come from an earlier one are dropped
var _last_at := -9.0                     # when the latest note asked for sounds (seconds, the game's clock)


func _init(treatment: Treatment) -> void:
	_t = treatment


func reset() -> void:
	character = ""
	mode = ""
	_line.clear()
	_dress.clear()
	_at = 0
	_sounded = 0
	_free_at = 0.0
	_take += 1
	heard.clear()
	heard_at.clear()


## a new melody, and its first note (a stuck spot found)
func begin(db := 0.0) -> void:
	_compose()
	step(db)


## the next note (it waits its turn if a run is still sounding, but not for long)
func step(db := 0.0) -> void:
	run(1, USUAL_GAP, db, _free_at - _now() > BEHIND_MOST)


## the next `count` notes, in the character's rhythm (gap: the pace, as the seconds between notes
## of an even run; real time, so slow motion doesn't drag them). They follow whatever is still to
## sound, unless take_over: then that is cut short and these start now
func run(count: int, gap := USUAL_GAP, db := 0.0, take_over := false) -> void:
	_ready_line()
	if take_over:
		_cut()
	if count <= 0:
		return
	var from := maxf(0.0, _free_at - _now())
	var times := _times(count, gap)
	for i in count:
		if _at >= _line.size():
			_add_half(false)
		_sound(_at, from + times[i], db)
		_at += 1
	_free_at = _now() + from + times[-1] + BEAT * gap / USUAL_GAP


## the last `count` notes again, backwards and lower: a fumble. It cuts short whatever was still
## to come, and the line doesn't move on
func fall(count: int, gap := 0.14, db := -3.0) -> void:
	_ready_line()
	_cut()
	for i in count:
		var midi := _midi(_line[maxi(0, _at - 1 - i)]) - FALL_OCTAVE
		_queue(gap * i, -1, midi, db, "slide", _hz(midi) * _ratio(SLIDE_FROM))     # (each sags a little into its note)
	_free_at = _now() + gap * count


## the next notes, then home: the line walks on for `count - 1` notes and lands on the key note,
## which rings. It cuts short whatever was still to come
func resolve(count: int, gap := 0.05, db := 0.0) -> void:
	_ready_line()
	run(maxi(0, count - 1), gap, db, true)
	var last := _line[_at - 1] if _at > 0 else 0
	var home_step := 5 if last >= 3 else 0           # the key note nearest where the line had got to (5 scale steps = an octave)
	_line.insert(_at, home_step)
	_dress.insert(_at, "shake")
	var from := maxf(0.0, _free_at - _now()) + BEAT * 0.6
	_sound(_at, from, db)
	_at += 1
	_free_at = _now() + from + RING


## now and then (ROLL_CHANCE), the key note once more, rolled softly: the joint is free and the
## line has come to rest. It follows whatever is still sounding. always: for listening to it
func home(db := -4.0, always := false) -> void:
	_ready_line()
	if not always and randf() >= ROLL_CHANCE:
		return
	var from := maxf(0.0, _free_at - _now())
	for i in TREMOLO:
		var swell := -absf(i - (TREMOLO - 1) * 0.4) * 1.2            # it swells a little, then fades
		_queue(from + TREMOLO_GAP * i, -1, key, db + swell, "shake" if i == TREMOLO - 1 else "", 0.0)
	_free_at = _now() + from + TREMOLO_GAP * TREMOLO + RING


## cut short whatever is still to come: the line carries on from the last note that sounded
func _cut() -> void:
	_take += 1
	_at = _sounded
	_free_at = _now()
	_last_at = heard_at[-1] if not heard_at.is_empty() else -9.0


static func _now() -> float:
	return Clock.msec() / 1000.0


## play a whole made-up melody through as a visit would: the find, the joint giving, a reflex
## passed, a fumble, a part shift, then the shift that frees it and the line coming home. For
## listening to a character on its own (the demo menu). which: "silk" or "steppe"
func audition(which: String) -> void:
	_compose(which)
	var at := 0.0
	var plan := [
		[func(): step(), 0.9], [func(): step(-2.0), 0.7], [func(): step(-2.0), 0.7], [func(): step(-2.0), 0.9],
		[func(): run(3), 1.3], [func(): step(-2.0), 0.7], [func(): step(-2.0), 0.9],
		[func(): run(3, 0.05), 1.4], [func(): step(-2.0), 0.7], [func(): fall(2), 1.1],
		[func(): step(-2.0), 0.7], [func(): step(-2.0), 0.7], [func(): run(2), 1.2],
		[func(): resolve(6, 0.05), 1.5], [func(): home(-4.0, true), 0.0],
	]
	for part: Array in plan:
		_later(at, part[0])
		at += float(part[1])


## is this note (MIDI) in the melody's scale?
func in_scale(midi: int) -> bool:
	return mode != "" and posmod(midi - key, 12) in MODES[mode]


func _ready_line() -> void:
	if _line.is_empty():                             # (a musical moment before any spot was found: make one up quietly)
		_compose()


# ---------------- making the melody up ----------------

## a new character (or the one asked for), mode, key and line
func _compose(which := "") -> void:
	character = which if CHARACTERS.has(which) else CHARACTERS.keys().pick_random()
	mode = (CHARACTERS[character].modes as Array).pick_random()
	key = KEY_FROM + randi() % KEYS
	_line.clear()
	_dress.clear()
	_at = 0
	_sounded = 0
	_free_at = 0.0
	_take += 1
	_add_half(true)
	_add_half(false)


## eight more bars of it: A, A again a step away, B, A brought to rest
func _add_half(opening: bool) -> void:
	var shapes: Array = CHARACTERS[character].shapes
	var a: Array = shapes.pick_random()
	var b: Array = shapes.pick_random()
	while b == a:
		b = shapes.pick_random()
	var from: int = randi_range(0, 2) if opening or _line.is_empty() else clampi(_line[-1], 0, 3)
	var away: int = [-1, 1, 1, 2].pick_random()
	_add_phrase(a, from, -1)
	_add_phrase(a, from + away, -1)
	_add_phrase(b, from + [1, 2, 3].pick_random(), -1)
	_add_phrase(a, from, 0 if not opening else [0, 3].pick_random())       # (the first half may rest on the fifth; the second comes home)


## one phrase: a shape set down from a starting note (moved bodily to stay in range), its last
## note brought to the nearest rest note if `rest_on` >= 0 (0: the key note or its octave)
func _add_phrase(shape: Array, from: int, rest_on: int) -> void:
	var notes: Array[int] = []
	for s: int in shape:
		notes.append(from + s)
	var over := maxi(0, (notes.max() as int) - HIGHEST)
	var under := maxi(0, LOWEST - (notes.min() as int))
	for i in notes.size():
		notes[i] += under - over
	if rest_on >= 0:
		var options: Array = [0, 5] if rest_on == 0 else RESTS
		notes[-1] = options.reduce(func(best: int, rest: int) -> int: return rest if absi(rest - notes[-1]) < absi(best - notes[-1]) else best, options[0])
	var c: Dictionary = CHARACTERS[character]
	for i in notes.size():
		var at_rest := i == notes.size() - 1
		var dress := ""
		var leap := absi(notes[i] - (notes[i - 1] if i > 0 else (_line[-1] if not _line.is_empty() else notes[i])))
		if _line.is_empty() and i == 0:
			dress = ""                               # (the find's own note sounds plain)
		elif at_rest and randf() < c.shake_at_rest:
			dress = "shake"
		elif at_rest and randf() < c.bend_at_rest:
			dress = "bend"
		elif leap >= 2 and randf() < c.slide * 2.0:  # (a leap is where a slide belongs)
			dress = "slide"
		elif randf() < c.slide:
			dress = "slide"
		elif randf() < c.grace:
			dress = "grace_up" if randf() < 0.6 else "grace_down"
		_line.append(notes[i])
		_dress.append(dress)


# ---------------- playing it ----------------

## when each of `count` notes of a run sounds (seconds from now), in the character's rhythm
func _times(count: int, gap: float) -> Array[float]:
	var c: Dictionary = CHARACTERS[character]
	var beats: Array = c.beats
	var beat := BEAT * gap / USUAL_GAP
	var bar: float = float(beats[-1]) + 1.0
	var out: Array[float] = []
	for i in count:
		out.append((bar * floorf(i / float(beats.size())) + float(beats[i % beats.size()])) * beat)
	if count >= 3:
		out[-1] += beat * (float(c.last_longer) - 1.0)                       # (the last note waits a moment: the phrase broadens)
	return out


## sound note `i` of the line, `after` seconds from now, with its ornament
func _sound(i: int, after: float, db: float) -> void:
	var step_now := _line[i]
	var midi := _midi(step_now)
	var hz := _hz(midi)
	match _dress[i]:
		"grace_up", "grace_down":                    # a quick neighbour note first, where there's room for one
			if _now() + after - _last_at < GRACE_ROOM:
				_queue(after, i, midi, db, "", 0.0)
			else:
				var beside := _midi(step_now + (1 if _dress[i] == "grace_up" else -1))
				_queue(maxf(0.0, after - GRACE_BEFORE), -1, beside, db + GRACE_DB, "", 0.0)
				_queue(maxf(after, GRACE_BEFORE), i, midi, db, "", 0.0)
		"slide":                                     # into the note, a little, from the side the line came from
			var from_above := i > 0 and _line[i - 1] > step_now
			_queue(after, i, midi, db, "slide", hz * _ratio(SLIDE_FROM if from_above else -SLIDE_FROM))
		"bend":                                      # the string pressed, nudging the note up, and let back
			_queue(after, i, midi, db, "bend", hz * _ratio(BEND_TO))
		"shake":
			_queue(after, i, midi, db, "shake", 0.0)
		_:
			_queue(after, i, midi, db, "", 0.0)


## pluck a note `after` seconds from now, unless a later take has cut it short by then.
## line_note: which note of the line it is (-1: none of them: a grace note, a fumble, the roll)
func _queue(after: float, line_note: int, midi: int, db: float, ornament: String, other_hz: float) -> void:
	var take := _take
	_last_at = maxf(_last_at, _now() + after)
	var pluck := func() -> void:
		if take != _take:
			return
		heard.append(midi)
		heard_at.append(_now())
		_sounded = maxi(_sounded, line_note + 1)
		Sfx.pluck(_hz(midi), db, ornament, other_hz)
	_later(after, pluck)


## a scale step as a MIDI note
func _midi(scale_step: int) -> int:
	var notes: Array = MODES[mode]
	return key + 12 * floori(float(scale_step) / notes.size()) + int(notes[posmod(scale_step, notes.size())])


static func _hz(midi: int) -> float:
	return 440.0 * pow(2.0, (midi - 69) / 12.0)


## how many times higher a pitch is, this many semitones up (down, if negative)
static func _ratio(semitones: float) -> float:
	return pow(2.0, semitones / 12.0)


## do something after a moment of real time (now, if `after` is 0)
func _later(after: float, what: Callable) -> void:
	if after <= 0.0:
		what.call()
	else:
		_t.get_tree().create_timer(after, true, false, true).timeout.connect(what)
