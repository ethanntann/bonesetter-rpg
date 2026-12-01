class_name HandMarkers
extends Node3D
## What your hands show in the world: a gold ring where your pin presses, a glowing dot on your grip
## coloured by what it feels (see set_force), and the jolt
## when your hand runs into something solid (the hand jerks back, the view kicks, the dot pops).
## The view also shudders while you strain.

const FORCE_COLORS := [Color.TRANSPARENT, Color(0.79, 0.71, 0.54), Color(1.0, 0.79, 0.29), Color(1.0, 0.29, 0.16), Color(1, 1, 1)]

var _cam: Camera3D
var _ring: MeshInstance3D                # where your pin presses
var _dot: MeshInstance3D                 # the force dot on your grip
var _level := 0                          # what your grip feels: 0 nothing .. 4 ready
var _size := 1.0
var _recoil := Vector3.ZERO              # your hand jolted back (world offset, fading)
var _kick := 0.0                         # the view's little jolt with it (fading)
var _pop := 0.0                          # the grip dot popping bigger (fading)


func _init(cam: Camera3D) -> void:
	_cam = cam


func _ready() -> void:
	_ring = _marker(Glow.billboard(Glow.ring_texture(), Color(1.0, 0.78, 0.3, 0.95), 0.08))
	_dot = _marker(Glow.billboard(Glow.dot_texture(), Color.WHITE, 0.09))


## what your grip feels: 0 nothing, 1 on the wall, 2 straining, 3 too rough, 4 ready (and the dot's size)
func set_force(level: int, size := 1.0) -> void:
	_level = level
	_size = size


## your hand ran into something solid; back: the way it jolts (toward you)
func bump(back: Vector3) -> void:
	_recoil = back * 0.025
	_kick = 1.0
	_pop = 1.0


## how far your gripping hand is jolted back right now
func recoil_offset() -> Vector3:
	return _recoil


## grip, pin: where they are (null when not gripping / pinned)
func update(dt: float, grip: Variant, pin: Variant) -> void:
	var fade := exp(-dt * 12.0)
	_recoil *= fade
	_kick *= fade
	_pop *= exp(-dt * 7.0)
	_ring.visible = pin != null
	if pin != null:
		_ring.global_position = pin
	_show_force(grip)


## the force dot on your grip, and your view shuddering while you strain
func _show_force(grip: Variant) -> void:
	var lvl := _level if grip != null else 0
	_dot.visible = lvl > 0
	if lvl > 0:
		_dot.global_position = grip
		Glow.tint(_dot, FORCE_COLORS[lvl])
		_dot.scale = Vector3.ONE * _size * (1.0 + 1.2 * _pop)
	var shudder := 0.0012 * (2.0 if lvl == 3 else 1.0) if lvl >= 2 else 0.0
	shudder += 0.006 * _kick
	_cam.h_offset = randf_range(-shudder, shudder)
	_cam.v_offset = randf_range(-shudder, shudder)


func _marker(mi: MeshInstance3D) -> MeshInstance3D:
	mi.visible = false
	mi.top_level = true
	add_child(mi)
	return mi
