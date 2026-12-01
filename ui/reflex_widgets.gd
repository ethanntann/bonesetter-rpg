class_name ReflexWidgets
extends Control
## What appears over a joint during a reflex: the big glowing kanji, the reflex bar under the joint,
## the "开" (open) sign once it's passed, and CRACK at your hand when it's ready, with an animated
## flick (FlickStreak) showing what to do.

const HOT_GLOW := Color("#ffb020")       # a white kanji (a perfect) glows gold
const KANJI_Y := -265.0                  # the kanji's centre above the joint (pixels; clear of the words)
const OPEN_AT := Vector2(210, -40)       # the open sign, to the right of the joint
const BAR_BELOW := 50.0                  # the reflex bar's top below the joint

var _to_screen: Callable                 # world point -> screen point
var _kanji: GlowText
var _bar: ReflexBar
var _open: HBoxContainer
var _crack: GlowText                     # CRACK, over your grip when it's ready...
var _streak: FlickStreak                 # ...with a flick sweeping across it


func _init(to_screen: Callable) -> void:
	_to_screen = to_screen
	UiKit.full_rect(self)


func _ready() -> void:
	_kanji = GlowText.new(128)
	_kanji.modulate.a = 0.0
	add_child(_kanji)
	_bar = ReflexBar.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.visible = false
	add_child(_bar)
	_open = HBoxContainer.new()                   # 开 (no words: it fades as the window for a clean shift closes)
	_open.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_open.alignment = BoxContainer.ALIGNMENT_BEGIN
	var open_sign := GlowText.new(108, "开")
	open_sign.set_colors(Color("#ffd36a"), HOT_GLOW)
	_open.add_child(open_sign)
	_open.modulate.a = 0.0
	add_child(_open)
	_streak = FlickStreak.new()
	_streak.visible = false
	add_child(_streak)
	_crack = GlowText.new(52, "SHIFT", UiKit.DISPLAY)
	_crack.set_colors(Color.WHITE, Color(0.05, 0.3, 0.95))   # a deep blue glow, to read on pale skin
	_crack.visible = false
	add_child(_crack)


## the reflex bar under a joint ({} hides it)
func show_bar(data: Dictionary, at: Vector3) -> void:
	_bar.visible = not data.is_empty()
	if _bar.visible:
		var s: Vector2 = _to_screen.call(at)
		var vs := get_viewport().get_visible_rect().size
		_bar.show_data(data, Vector2(clampf(s.x, 190, vs.x - 190), clampf(s.y + BAR_BELOW, 80, vs.y - 230)))


## a big kanji above a joint: view = [character, colour, opacity, scale]
func show_kanji(view: Array, at: Vector3) -> void:
	_kanji.modulate.a = view[2]
	if view[0] == "" or view[2] <= 0.0:
		return
	var col: Color = view[1]
	_kanji.set_text(view[0])
	_kanji.set_colors(col, HOT_GLOW if col.is_equal_approx(Color.WHITE) else col)
	_kanji.pivot_offset = _kanji.size / 2.0
	_kanji.scale = Vector2.ONE * float(view[3])
	_kanji.position = _to_screen.call(at) + Vector2(0, KANJI_Y) - _kanji.size / 2.0


## the "开" open sign over a joint; strength 0..1 (0 hides it)
func show_open(strength: float, at: Vector3, now: float) -> void:
	_open.modulate.a = minf(1.0, strength * 2.5)
	if strength <= 0.0:
		return
	_open.reset_size()
	_open.pivot_offset = _open.size / 2.0
	_open.scale = Vector2.ONE * (0.75 + 0.35 * strength + 0.04 * sin(now * 24.0))
	_open.position = _to_screen.call(at) + OPEN_AT - _open.size / 2.0


## the slash prompt at your hand (null hides it). straight: the flick it asks for goes straight up
## or down (a thrust), so the streak sweeps down instead of across
func show_slash(at: Variant, now: float, straight := false) -> void:
	_streak.angle = FlickStreak.STRAIGHT_DOWN if straight else FlickStreak.ANGLE
	_crack.visible = at != null
	_streak.visible = at != null
	if at != null:
		var s: Vector2 = _to_screen.call(at)
		_streak.position = s
		_crack.pivot_offset = _crack.size / 2.0
		_crack.scale = Vector2.ONE * (1.0 + 0.06 * sin(now * 14.0))
		_crack.position = s + Vector2(-_crack.size.x / 2.0, 54.0)   # below the grip: the words above it are taken
		var vs := get_viewport().get_visible_rect().size
		_crack.position.y = minf(_crack.position.y, vs.y - _crack.size.y - 12.0)   # (but never off the bottom)
