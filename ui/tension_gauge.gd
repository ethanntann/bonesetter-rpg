class_name TensionGauge
extends Control
## How tense the patient is, bottom centre under the hint: a word (Calm, Uneasy, Tense, On edge) over a
## short bar that fills as they tense, green while calm, gold as it builds, red near a flinch. The
## notch near its start is how calm they must be for a joint to let go without a reflex
## (GameData.SPARE_CALM).

const SIZE := Vector2(180, 36)
const BAR := Rect2(0, 24, 180, 8)
const CALM := Color("#5fe0c0")
const BUILDING := Color("#e8b04a")
const NEAR_FLINCH := Color("#ff5a36")
const UNEASY_FROM := GameData.SPARE_CALM  # above this they are no longer calm (nor will a joint let go without a reflex)...
const TENSE_FROM := 0.45                 # ...here they say you're rushing...
const EDGE_FROM := 0.75                  # ...and here a flinch is close

var _tension := 0.0
var _shown := 0.0                        # the bar eases toward the real value


func _ready() -> void:
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_tension(value: float) -> void:
	_tension = clampf(value, 0.0, 1.0)


func _process(dt: float) -> void:
	var to := lerpf(_shown, _tension, 1.0 - exp(-dt * 10.0))
	if absf(to - _shown) > 0.0005:
		_shown = to
		queue_redraw()


## the word for how tense they are
static func word(tension: float) -> String:
	if tension <= UNEASY_FROM:
		return "Calm"
	if tension < TENSE_FROM:
		return "Uneasy"
	return "Tense" if tension < EDGE_FROM else "On edge"


static func color(tension: float) -> Color:
	if tension <= UNEASY_FROM:
		return CALM
	if tension < TENSE_FROM:
		return CALM.lerp(BUILDING, inverse_lerp(UNEASY_FROM, TENSE_FROM, tension))
	return BUILDING.lerp(NEAR_FLINCH, clampf(inverse_lerp(TENSE_FROM, EDGE_FROM, tension), 0.0, 1.0))


func _draw() -> void:
	var c := color(_shown)
	var font := UiKit.SERIF
	var words := word(_shown)
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var left := (SIZE.x - wide) / 2.0
	if UiKit.edges:
		draw_string_outline(font, Vector2(left, 15), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0, 0.85))
	draw_string(font, Vector2(left, 15), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, c)
	draw_rect(BAR.grow(1.5) if UiKit.edges else BAR, Color(0, 0, 0, 0.75) if UiKit.edges else Color(0, 0, 0, 0.4))
	draw_rect(Rect2(BAR.position, Vector2(BAR.size.x * maxf(_shown, 0.02), BAR.size.y)), c)
	var notch := BAR.position.x + BAR.size.x * UNEASY_FROM
	draw_line(Vector2(notch, BAR.position.y - 3), Vector2(notch, BAR.end.y + 3), Color(1, 1, 1, 0.85), 1.5)
