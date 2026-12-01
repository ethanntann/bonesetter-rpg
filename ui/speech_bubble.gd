class_name SpeechBubble
extends Control
## What the patient says, as words floating over their head: cream lettering with a dark outline
## and a soft shadow, no box. Pain lines are tinged red. A line fades in, is written out a letter at a
## time, each letter spoken as it comes (Sfx.babble), stays a few seconds, and fades out; the words
## follow the head and stay on screen. A sound they can't help (an "Agh!") comes all at once, unspoken:
## it has its own grunt.

const FONT_SIZE := 18
const WIDTH := 240.0                     # lines wrap at this width (pixels)
const CREAM := Color("#f6ead6")
const PAIN := Color("#ffb7a8")
const OUTLINE := Color(0.05, 0.02, 0.01, 0.95)
const FADE := 4.0                        # fades in/out over 1/FADE seconds
const ABOVE_HEAD := 40.0                 # pixels between the words and the head
const LETTERS_PER_SEC := 30.0            # how fast a line is written out (and spoken)
const COMMA_WAIT := 0.12                 # it stops this long at a comma...
const STOP_WAIT := 0.22                  # ...and this long at the end of a sentence (. ! ? ...)

var _text: Label
var _time := 0.0                         # seconds left on screen
var _shown := 0.0                        # letters written out so far (a fraction: part-way to the next)
var _wait := 0.0                         # a pause at a comma or a full stop, still to wait
var _speak := false                      # the letters are spoken as they come
var _bad := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text = Label.new()
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.custom_minimum_size = Vector2(WIDTH, 0)
	_text.add_theme_font_override("font", UiKit.SERIF)
	_text.add_theme_font_size_override("font_size", FONT_SIZE)
	if UiKit.edges:
		_text.add_theme_color_override("font_outline_color", OUTLINE)
		_text.add_theme_constant_override("outline_size", 6)
		_text.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
		_text.add_theme_constant_override("shadow_offset_y", 3)
	add_child(_text)
	modulate.a = 0.0


## say a line, there for `sec` seconds once it's written out (bad: it hurts, the words are tinged
## red). speak: written out a letter at a time and spoken; or all at once, unspoken
func say(text: String, bad: bool, sec: float, speak := true) -> void:
	_text.text = text
	_text.add_theme_color_override("font_color", PAIN if bad else CREAM)
	_speak = speak
	_bad = bad
	_wait = 0.0
	_shown = 0.0 if speak else float(text.length())
	_text.visible_characters = 0 if speak else -1
	_time = sec + (text.length() / LETTERS_PER_SEC if speak else 0.0)


## the line is still being written out
func writing() -> bool:
	return _text.visible_characters >= 0 and _text.visible_characters < _text.text.length()


## the letters due by now: each spoken as it appears, with a stop after a comma or a sentence
func _write(dt: float) -> void:
	var line := _text.text
	while dt > 0.0 and writing():
		if _wait > 0.0:
			var w := minf(_wait, dt)
			_wait -= w
			dt -= w
			continue
		_shown += dt * LETTERS_PER_SEC
		dt = 0.0
		while _text.visible_characters < mini(int(_shown), line.length()):
			var i := _text.visible_characters
			_text.visible_characters = i + 1
			if _speak:
				Sfx.babble(line, i, _bad)
			var next := line[i + 1] if i + 1 < line.length() else " "
			if line[i] == "," or (line[i] in ".!?" and next == " "):
				_wait = COMMA_WAIT if line[i] == "," else STOP_WAIT
				_shown = float(i + 1)
				break
	if not writing():
		_text.visible_characters = -1


## call every frame with where their head is on screen
func update(dt: float, head: Vector2, view: Vector2) -> void:
	_time -= dt
	if writing():
		_write(dt)
	modulate.a = move_toward(modulate.a, 1.0 if _time > 0.0 else 0.0, dt * FADE)
	if modulate.a <= 0.0:
		return
	_text.reset_size()
	size = _text.size
	position = Vector2(clampf(head.x - size.x / 2.0, 10.0, view.x - size.x - 10.0), clampf(head.y - size.y - ABOVE_HEAD, 80.0, view.y - 200.0))
