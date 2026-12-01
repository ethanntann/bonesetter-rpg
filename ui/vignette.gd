class_name Vignette
extends TextureRect
## A glow around the screen's edge: the colour of a coming reflex, gold on a perfect, red when hurt
## or tense (the colour's alpha is its strength).

const REFLEX := 0.45                     # a reflex's colour, or a perfect's gold, shows this strongly at most
const TENSE_FROM := 0.2                  # tension shows at the edges from here up...
const TENSE_FULL := 0.75                 # ...this strong when fully tense
const TENSE_PULSE := 0.3                 # how much of it beats (the rest is steady)


## how strongly the edges glow for a patient this tense (0..1): nothing while calm, then growing all
## the way up, beating like a pulse that quickens as they tense
static func tension_glow(tension: float, time: float) -> float:
	if tension <= TENSE_FROM:
		return 0.0
	var u := (tension - TENSE_FROM) / (1.0 - TENSE_FROM)
	var beat := 0.5 + 0.5 * sin(time * TAU * lerpf(0.8, 2.4, u))
	return TENSE_FULL * u * (1.0 - TENSE_PULSE + TENSE_PULSE * beat)


func _ready() -> void:
	UiKit.full_rect(self)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 1))
	g.set_offset(0, 0.55)
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.05, 1.05)
	texture = tex
	stretch_mode = TextureRect.STRETCH_SCALE
	modulate = Color(1, 0.16, 0.08, 0)
