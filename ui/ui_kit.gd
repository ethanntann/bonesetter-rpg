class_name UiKit
## The screen's shared look: its colours and fonts, and small builders for the labels, text boxes,
## columns and panels every widget is made of.

const GOLD := Color("#e8b04a")
const INK := Color("#f6ead6")
const HURT_PIPS := "#ff6a4a"             # the colour of a to-do line's hurt pips (GameUI finds them by it)
const MUTE := Color("#c9b08f")
const STYLE_COLORS := {"gold": Color("#e8b04a"), "jade": Color("#5fe0c0"), "warn": Color("#f0a050"),
	"bad": Color("#ff5a36"), "white": Color(1, 1, 1)}
const SERIF := preload("res://assets/fonts/NotoSerif.ttf")       # bundled, so it looks the same everywhere
const BRUSH := preload("res://assets/fonts/MaShanZheng-Regular.ttf")
const DISPLAY := preload("res://assets/fonts/Cinzel.ttf")   # the floating words (grades, cracks): carved Roman capitals

## dark edges on the HUD: text outlines and drop shadows, the dark rims and underlays on the range
## arc, the force meter and the crosshair, and the panels' gold borders. Off: flat shapes and plain
## text, the low-poly look. (Read as each piece is built or drawn: set it before the game loads.)
static var edges := false

static var _cjk: SystemFont


## a system font with Chinese glyphs, for UI text that may mix them in
static func cjk() -> Font:
	if _cjk == null:
		_cjk = SystemFont.new()
		_cjk.font_names = PackedStringArray(["Microsoft YaHei", "SimHei", "SimSun", "Noto Sans CJK SC", "PingFang SC"])
	return _cjk


## a label (with a soft drop shadow, if edges) (font: null for the default)
static func label(parent: Node, size: int, color: Color, font: Font = null) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if edges:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
		l.add_theme_constant_override("shadow_offset_y", 1)
	if font:
		l.add_theme_font_override("font", font)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## a BBCode text box that grows to fit what's in it
static func rich(parent: Node, size: int, width: float) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.custom_minimum_size = Vector2(width, 0)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_size_override("normal_font_size", size)
	parent.add_child(r)
	return r


## a column that ignores the mouse
static func column(c: VBoxContainer, width: float) -> VBoxContainer:
	c.custom_minimum_size = Vector2(width, 0)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## stretch a control over the whole screen, ignoring the mouse
static func full_rect(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## a flat rounded panel; margins: left, top, right, bottom
static func box(bg: Color, radius: int, margins: Vector4) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.content_margin_left = margins.x
	s.content_margin_top = margins.y
	s.content_margin_right = margins.z
	s.content_margin_bottom = margins.w
	return s
