class_name ScreenEffects
extends Control
## Whole-screen effects: the impact frame of a shift (impact_frame.gdshader: a few frames of black
## and white ink, the patient flat with its skeleton showing, anime style, always; and on top of that
## any of its effects: "bolt" (lightning behind them), "shock" (a shockwave), "lines" (speed lines)),
## a white flash, the letterbox bars and title when a patient dies. (The coloured edge glow is the Vignette, which hides with the
## HUD; these don't.)

## an impact's frames, in real time (the slow motion of a shift mustn't stretch them): [until (seconds),
## ink amount, inverted, bolt]. Each frame re-jags the bolt (a flicker). Heavy: a full shift or a
## death; light: one of several shifts. The bolt strikes down from the top in STRIKE (it then stays).
const HEAVY := [[0.08, 1.0, 1.0, 1.0], [0.13, 1.0, 0.0, 1.0], [0.2, 1.0, 1.0, 1.0], [0.25, 1.0, 0.0, 0.8], [0.42, 0.0, 0.0, 0.0]]
const LIGHT := [[0.06, 1.0, 1.0, 1.0], [0.1, 1.0, 0.0, 0.8], [0.24, 0.0, 0.0, 0.0]]
const STRIKE := 0.09
## the effects an impact can have on top of its ink. They all play out within the ink, and are gone
## with it
const EFFECTS := ["bolt", "shock", "lines"]

## a developer showing one effect alone: every impact uses these effects instead ([] the game's own)...
static var preview: Array = []
## ...and plays this many times slower than real (1: as in the game)
static var preview_speed := 1.0

var _flash: ColorRect
var _bar_top: ColorRect
var _bar_bottom: ColorRect
var _title: Label
var _impact: ColorRect
var _impact_mat: ShaderMaterial
var _frames: Array = []                  # the impact playing (HEAVY or LIGHT), [] none...
var _impact_start := 0                   # ...since (usec, real time)
var _masks: ImpactMasks                  # the patient's body and skeleton, for the impact frame
var _bolt := 1.0                         # the impact has its bolt (1) or not (0)


func _ready() -> void:
	UiKit.full_rect(self)
	_flash = UiKit.full_rect(ColorRect.new()) as ColorRect
	_flash.color = Color(1, 1, 1, 0)
	add_child(_flash)
	_bar_top = _black_bar()
	_bar_bottom = _black_bar()
	_title = UiKit.full_rect(Label.new()) as Label
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.add_theme_font_override("font", UiKit.SERIF)
	_title.add_theme_font_size_override("font_size", 44)
	_title.add_theme_color_override("font_color", Color("#e6dcd0"))
	_title.modulate.a = 0.0
	add_child(_title)
	_impact_mat = ShaderMaterial.new()
	_impact_mat.shader = preload("res://ui/impact_frame.gdshader")
	_impact = UiKit.full_rect(ColorRect.new()) as ColorRect
	_impact.material = _impact_mat
	_impact.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_impact.visible = false
	add_child(_impact)
	_masks = ImpactMasks.new()
	add_child(_masks)
	_impact_mat.set_shader_parameter("body_mask", _masks.body)
	_impact_mat.set_shader_parameter("bone_mask", _masks.bones)


## an impact frame centred on a point of the screen (heavy: a full shift or a death), with these
## effects on top of its ink (see the top). With the patient's looks, it shows them flat with their
## skeleton, and the bolt passes behind them.
func impact(at: Vector2, heavy: bool, looks: PatientLooks = null, effects: Array = ["bolt"]) -> void:
	effects = effects_for(effects)
	for fx: String in EFFECTS:
		_impact_mat.set_shader_parameter(fx, 1.0 if fx in effects else 0.0)
	_bolt = 1.0 if "bolt" in effects else 0.0
	_impact_mat.set_shader_parameter("masks", 1.0 if _masks.start(looks) else 0.0)
	var vs := get_viewport().get_visible_rect().size
	_impact_mat.set_shader_parameter("center", at / vs if at.x > -9000.0 else Vector2(0.5, 0.5))
	_impact_mat.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
	_frames = HEAVY if heavy else LIGHT
	_impact_mat.set_shader_parameter("fx_len", float(_frames[-2][0]))   # (the last frame is the fade back: the effects are over by then)
	_impact_start = Clock.usec()
	_impact.visible = true


## the effects an impact of these will really have (a developer's preview overrides them)
static func effects_for(effects: Array) -> Array:
	return preview if not preview.is_empty() else effects


## how long an impact's ink holds before it fades back to the picture (seconds, real time)
static func hold(heavy: bool) -> float:
	return float((HEAVY if heavy else LIGHT)[-2][0]) / preview_speed


## how long an impact lasts, fade and all (seconds, real time)
static func length(heavy: bool) -> float:
	return float((HEAVY if heavy else LIGHT)[-1][0]) / preview_speed


func flash(strength := 1.0) -> void:
	_flash.color.a = maxf(_flash.color.a, strength)


func letterbox(on: bool) -> void:
	var vs := get_viewport().get_visible_rect().size
	var h := vs.y * (0.12 if on else 0.0)
	_bar_top.size.x = vs.x
	_bar_bottom.size.x = vs.x
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_bar_top, "size:y", h, 0.2)
	tw.tween_property(_bar_bottom, "size:y", h, 0.2)
	tw.tween_property(_bar_bottom, "position:y", vs.y - h, 0.2)


func set_title(text: String, alpha: float) -> void:
	_title.text = text
	_title.modulate.a = alpha


func _process(dt: float) -> void:
	_flash.color.a = move_toward(_flash.color.a, 0.0, dt * 6.0)
	_play_impact()


## step the impact through its frames: each holds, the last fades back to the picture (and its
## effects with it)
func _play_impact() -> void:
	if _frames.is_empty():
		return
	var t := (Clock.usec() - _impact_start) / 1000000.0 * preview_speed
	_impact_mat.set_shader_parameter("fx_t", t)
	var last: Array = _frames[_frames.size() - 1]
	if t >= float(last[0]):
		_frames = []
		_impact.visible = false
		_masks.stop()
		return
	for i in _frames.size():
		var f: Array = _frames[i]
		if t < float(f[0]):
			var amount: float = f[1]
			var bolt: float = f[3]
			if i == _frames.size() - 1:                  # the last: fade from the frame before it
				var before: Array = _frames[i - 1]
				var k := (t - float(before[0])) / (float(f[0]) - float(before[0]))
				amount = lerpf(float(before[1]), 0.0, k)
				bolt = lerpf(float(before[3]), 0.0, k)
			_impact_mat.set_shader_parameter("amount", amount)
			_impact_mat.set_shader_parameter("invert", f[2])
			_impact_mat.set_shader_parameter("bolt", bolt * _bolt)
			_impact_mat.set_shader_parameter("reach", clampf(t / STRIKE, 0.0, 1.0) * 1.05)
			_impact_mat.set_shader_parameter("seed", float(i))
			return


func _black_bar() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color.BLACK
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size = Vector2.ZERO
	add_child(r)
	return r
