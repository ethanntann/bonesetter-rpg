class_name ImpactMasks
extends Node
## What the impact frame needs to see of the patient: two small renders from the game camera, made
## only while an impact plays. body: where the patient's body is (alpha), so the lightning passes
## behind it; bones: the skeleton inside it (PatientLooks.impact_mask draws it plainly on its own
## layer), so it can be drawn x-ray style.

const BODY_LAYER := 19                   # render layers kept for these (nothing else uses them)
const BONE_LAYER := 20
const SCALE := 0.5                       # of the screen's size

var body: ViewportTexture
var bones: ViewportTexture

var _views: Array[SubViewport] = []
var _cams: Array[Camera3D] = []
var _looks: PatientLooks = null          # the patient being drawn, null when off
var _main_cam: Camera3D = null
var _main_mask := 0


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR      # (transparent: nothing but the patient)
	for layer in [BODY_LAYER, BONE_LAYER]:
		var v := SubViewport.new()
		v.transparent_bg = true
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(v)
		var cam := Camera3D.new()
		cam.cull_mask = 1 << (layer - 1)
		cam.environment = env
		v.add_child(cam)
		cam.current = true
		_views.append(v)
		_cams.append(cam)
	body = _views[0].get_texture()
	bones = _views[1].get_texture()


## start drawing this patient's masks. False if it can't (no patient, no skeleton model, no camera).
func start(looks: PatientLooks) -> bool:
	stop()
	var cam := get_viewport().get_camera_3d()
	if looks == null or not is_instance_valid(looks) or cam == null or not looks.impact_mask(true, BODY_LAYER, BONE_LAYER):
		return false
	_looks = looks
	_main_cam = cam
	_main_mask = cam.cull_mask
	cam.set_cull_mask_value(BONE_LAYER, false)            # (the plain skeleton is for the mask only)
	var size := Vector2i((get_viewport().get_visible_rect().size * SCALE).max(Vector2.ONE))
	for v in _views:
		v.size = size
		v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_sync()
	return true


func stop() -> void:
	if _looks and is_instance_valid(_looks):
		_looks.impact_mask(false, BODY_LAYER, BONE_LAYER)
	if _main_cam and is_instance_valid(_main_cam):
		_main_cam.cull_mask = _main_mask
	_looks = null
	_main_cam = null
	for v in _views:
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _process(_dt: float) -> void:
	if _looks:
		_sync()


## the mask cameras see what the game camera sees
func _sync() -> void:
	if _main_cam == null or not is_instance_valid(_main_cam):
		return
	for c in _cams:
		c.global_transform = _main_cam.global_transform
		c.fov = _main_cam.fov
		c.near = _main_cam.near
		c.far = _main_cam.far
		c.keep_aspect = _main_cam.keep_aspect
