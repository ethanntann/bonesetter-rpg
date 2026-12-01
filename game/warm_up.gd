class_name WarmUp
extends CanvasLayer
## For the browser version (the Compatibility renderer): everything that is slow the first time it's
## drawn or built is drawn or built once behind the title page as the game opens, so the game doesn't
## stop for it in the middle of a treatment. That's the effects' shaders (the x-ray, the impact frame, the
## ripple, the skin's flush, sparks, the range arc, the case notes' paper), the big glowing letters, and
## both bodies' measurements. It goes away when it's done.

const LAYER := -1                        # drawn over the room, under the game's own screens
const HOLD := 4                          # frames each thing is drawn for
const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
const MARKS := "0123456789+-!?.,'%:"

static var _kept: Array[Material] = []   # materials held on to: a shader nothing uses is thrown away, and made again the next time
var _t: Treatment
var _shown: Array[Node] = []
var _showing := false                    # the effects are being drawn now...
var _frame := 0
var _spot := Vector3.ZERO                # ...some of them here


func _init(treatment: Treatment) -> void:
	_t = treatment
	layer = LAYER
	process_priority = 1000                          # (after the game has set its own looks this frame)


static func needed() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility" and DisplayServer.get_name() != "headless"


func _ready() -> void:
	await _frames(2)
	Glow.dot_texture()
	Glow.ring_texture()
	for kanji: String in GameData.REFLEX_KANJI.values() + ["骨", "开"]:
		_words(128, kanji, null)
	_words(108, "开", null)
	_words(52, "SHIFT", UiKit.DISPLAY)
	await _frames(HOLD)
	_clear()
	for size in [40, 22]:
		for text in [LETTERS.substr(0, 26), LETTERS.substr(26), MARKS]:
			_words(size, text, UiKit.DISPLAY)
		await _frames(HOLD)
		_clear()
	await _bodies()
	await _effects()
	queue_free()


## both bodies, so neither is measured in the middle of a day
func _bodies() -> void:
	var model := _t.patient.character()
	if model == null:
		return
	var first := model.body
	for body: String in CharacterModel.BODIES:
		if body != first and _waiting():
			_t.patient.dress(body, {})
			await _frames(2)
	if _waiting():
		_t.patient.dress(first, {})
		await _frames(2)


func _effects() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not _waiting():
		return
	var ahead := cam.global_transform * Vector3(0, -0.1, -1.2)
	var looks := _t.patient.looks
	_keep()
	Effects.burst(_t, ahead, 2, Color(1, 0.78, 0.36), 0.1)
	for tex: Texture2D in [Glow.dot_texture(), Glow.ring_texture()]:
		_put(Glow.billboard(tex, Color.WHITE, 0.05), ahead)
	_put(_stroke(), ahead)
	var mid: Vector3 = _t.patient.caps.torso.pa
	looks.ripple(mid, 0.0, 0.2)
	_spot = ahead
	_showing = true
	await _frames(HOLD * 3)
	_showing = false
	_hide()
	_t.ui.warm_impact(get_viewport().get_visible_rect().size / 2.0, looks)
	await _frames(HOLD)
	_clear()


## (each frame, after the game has set its own looks: the x-ray, half the time as the flesh is drawn another
## way in it; a tight muscle; a flush; the case notes)
func _process(_dt: float) -> void:
	if not _showing or not _waiting():
		return
	var looks := _t.patient.looks
	var mid: Vector3 = _t.patient.caps.torso.pa
	_frame += 1
	looks.set_look(0.6 if _frame % 8 < 4 else 0.0, 0.0)
	looks.set_tendon("warm", _spot, _spot + Vector3.UP * 0.1, 0.02, 0.5, 0.0, 1.0)
	looks.set_skin("warm", mid, Vector3.UP, 1.0, 0.1, mid, mid + Vector3.RIGHT * 0.2, 0.1, 0.1, 1.0)
	looks._process(0.0)                              # (so its skeleton and skin take them too)
	_t.ui.warm_notes(true)


func _hide() -> void:
	var looks := _t.patient.looks
	looks.set_look(0.0, 0.0)
	looks.set_skin("warm", Vector3.ZERO, Vector3.UP, 0.0, 0.0, Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, 0.0)
	looks.hide_tendon("warm")
	_t.ui.warm_notes(false)


## the flesh, solid and see-through, is a material of each patient's own: hold one of each
func _keep() -> void:
	for see_through in [false, true]:
		var m := StandardMaterial3D.new()
		m.roughness = 0.85
		if see_through:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_kept.append(m)
		_kept.append(Glow.material(Glow.dot_texture(), Color.WHITE, true, see_through))
		_kept.append(Glow.material(Glow.dot_texture(), Color.WHITE, false, see_through))
	_kept.append(RangeArc.stroke_material())
	for m in _kept:
		m.get_rid()                                  # (a material makes its shader only once it's asked for)


## still behind the title (begin a day before it's done and it stops where it is)
func _waiting() -> bool:
	return _t.profile == null


func _words(size: int, text: String, font: Font) -> void:
	var l := GlowText.new(size, text, font)
	add_child(l)
	_shown.append(l)


func _put(node: Node3D, at: Vector3) -> void:
	_t.add_child(node)
	node.global_position = at
	_shown.append(node)


## a stroke drawn as the range arc's are
func _stroke() -> MeshInstance3D:
	var lines := ImmediateMesh.new()
	lines.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for v: Vector3 in [Vector3.ZERO, Vector3.RIGHT * 0.02, Vector3.UP * 0.02]:
		lines.surface_set_color(Color.WHITE)
		lines.surface_add_vertex(v)
	lines.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = lines
	mi.material_override = RangeArc.stroke_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _clear() -> void:
	for n in _shown:
		n.queue_free()
	_shown.clear()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
