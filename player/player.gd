class_name Player
extends CharacterBody3D
## You: walk around the table (move_* actions), sprint (hold Shift), crouch (C toggles it), jump
## (Space) and look with the mouse. While you hold a limb the mouse moves the limb instead of the
## view and you stand still; Space then presses instead of jumping. The game turns you off (enabled)
## during menus and cutscenes.

@export var walk_speed := 1.6
@export var sprint_speed := 3.2
@export var crouch_speed := 0.9
@export var jump_speed := 3.6            # upward speed at take-off (m/s): about a 65 cm hop
@export var mouse_sensitivity := 0.0025
@export var pitch_min := -1.3            # how far you can look down (radians)
@export var pitch_max := 0.9

const CROUCH_DROP := 0.5                 # how much lower your eyes (and your body) go crouched (m)
const CROUCH_RATE := 8.0                 # how fast you sink and rise (higher: quicker)
const FOLLOW_FREE := 0.08                # while you hold a limb your grip can wander this far off centre (radians)...
const LEAN_HEIGHT := 0.6                 # leaning over a spot (lean_over), your eyes come this far above it (m)...
const LEAN_BACK := 0.14                  # ...and stay this far back from it, toward where you stand
const LEAN_LOWEST := 0.5                 # ...but no lower than at this much of it: lower, and your forearms went into their side
const LEAN_DIP := 0.13                   # ...dropping this much further with all your weight on it (lean_sink 1)
const LEAN_RATE := 3.5                   # how fast you lean in and straighten up (per second)
const LEAN_BODY := 1.0                   # how much of the way your body comes with your eyes
const FOLLOW_RATE := 8.0                 # ...before the view turns after it, this quickly

var holding_limb := false                # set by the hands
var pinning := false                     # set by the hands: your other hand is set on them (Space presses, it doesn't jump)
var can_jump := true                     # set by the game (not in the tutorial: Space is for pressing there)
var enabled := true                      # set by the game
var reading := false                     # your case notes are out (CaseScroll): you stand still and don't look about
var crouching := false
var follow_point: Variant = null         # set by the hands: what you hold, which the view keeps in sight
var lean_over: Variant = null            # set by the game: a spot (world) you lean right over, both hands on it (BodyWeightThrust)
var lean_sink := 0.0                     # ...and how much of your weight is on it (0..1; a thrust goes past 1)
var lean_back := LEAN_BACK               # ...and how far back from it you stay (m): right over it for a thrust, at arm's length to turn them over

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _crouch := 0.0                       # 0 standing .. 1 crouched, easing toward `crouching`
var _head_y := 0.0                       # the head's standing height
var _shape: CapsuleShape3D
var _shape_h := 0.0                      # the body's standing height
var _shape_y := 0.0
var _lean := 0.0                         # 0 upright .. 1 leaning right over lean_over
var _lean_at := Vector3.ZERO             # the spot last leaned over (so you straighten up from it smoothly)
var _was := Vector3.ZERO                 # where the last two physics ticks left you: the view and body
var _now := Vector3.ZERO                 # are drawn between them, so they glide at any frame rate

@onready var head: Node3D = $Head
@onready var cam: Camera3D = $Head/Camera3D
@onready var _collision: CollisionShape3D = $Collision
@onready var body: Node3D = $Body


func _ready() -> void:
	_head_y = head.position.y
	_shape = (_collision.shape as CapsuleShape3D).duplicate()   # our own copy: its height changes
	_collision.shape = _shape
	_shape_h = _shape.height
	_shape_y = _collision.position.y
	_was = global_position
	_now = global_position


func _unhandled_input(event: InputEvent) -> void:
	if not enabled or reading:
		return
	if event.is_action_pressed("crouch") and not holding_limb:   # (not mid-treatment: it would shift your hands)
		crouching = not crouching
	if holding_limb:
		return
	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotation.x = clampf(head.rotation.x - event.relative.y * mouse_sensitivity, pitch_min, pitch_max)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	var free := enabled and not holding_limb and not reading
	var input := Vector2.ZERO
	if free:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if Input.is_action_just_pressed("jump") and is_on_floor() and not crouching and not pinning and can_jump and not TutorialCard.swallowing():   # (you don't jump with a hand set on them)   # Space is "press" while you hold a limb
			velocity.y = jump_speed
	var dir := (transform.basis * Vector3(input.x, 0, input.y)).normalized()
	var speed := _speed(input)
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	_was = global_position
	move_and_slide()
	_now = global_position
	_size_body()


## what you see (your eyes, your body) is drawn where you are between physics ticks, and crouches
func _process(dt: float) -> void:
	_crouch = move_toward(_crouch, 1.0 if crouching else 0.0, CROUCH_RATE * dt * 0.5)
	var seen := _was.lerp(_now, Engine.get_physics_interpolation_fraction())
	var off := global_basis.inverse() * (seen - global_position)
	var drop := CROUCH_DROP * smoothstep(0.0, 1.0, _crouch)
	head.position = off + Vector3(0, _head_y - drop, 0)
	body.position = off + Vector3(0, -drop, 0)   # the whole body sinks: hips and shoulders go down, knees bend
	_lean_in(dt)
	_follow(dt)


## leaning over the patient: your eyes come forward and down to just above the spot your hands are
## on, and dip as your weight goes onto it; your body follows most of the way
func _lean_in(dt: float) -> void:
	if lean_over != null:
		_lean_at = lean_over
	_lean = move_toward(_lean, 1.0 if lean_over != null and enabled else 0.0, LEAN_RATE * dt)
	if _lean <= 0.0:
		return
	var back := global_position - _lean_at
	back.y = 0.0
	var over := _lean_at + Vector3.UP * (LEAN_HEIGHT - LEAN_DIP * minf(lean_sink, LEAN_LOWEST)) + back.normalized() * lean_back
	var s := smoothstep(0.0, 1.0, _lean)
	var moved := (global_basis.inverse() * (over - global_position) - head.position) * s
	head.position += moved
	body.position += moved * LEAN_BODY


## while you hold a limb the mouse moves the limb, not the view: so the view turns after your grip
## when it wanders too far off centre, and you never end up treating something at the edge of the screen
func _follow(dt: float) -> void:
	if follow_point == null or not enabled or not holding_limb:
		return
	var local := cam.global_transform.affine_inverse() * (follow_point as Vector3)
	if local.z > -0.05:
		return
	var yaw := atan2(-local.x, -local.z)                       # + : to your left
	var pitch := atan2(local.y, Vector2(local.x, local.z).length())   # + : above
	var k := 1.0 - exp(-FOLLOW_RATE * dt)
	if _lean <= 0.0:                                 # (leaning over it the spot is almost straight below: which way it lies swings wildly, so only look down)
		rotate_y(_beyond(yaw, FOLLOW_FREE) * k)
	head.rotation.x = clampf(head.rotation.x + _beyond(pitch, FOLLOW_FREE * 0.75) * k, pitch_min, pitch_max)


## how far an angle goes past a free zone either side of zero
static func _beyond(angle: float, free: float) -> float:
	return signf(angle) * maxf(absf(angle) - free, 0.0)


## crouched is slow; sprinting (forward-ish, on your feet) is fast
func _speed(input: Vector2) -> float:
	if crouching:
		return crouch_speed
	if Input.is_action_pressed("sprint") and input.y < 0.3:
		return sprint_speed
	return walk_speed


## the collision body: shorter as you crouch (your eyes and model sink in _process)
func _size_body() -> void:
	var s := smoothstep(0.0, 1.0, _crouch)
	_shape.height = _shape_h - CROUCH_DROP * s
	_collision.position.y = _shape_y - CROUCH_DROP * s * 0.5


## back to where you started, standing still
func reset_to(t: Transform3D) -> void:
	global_transform = t
	velocity = Vector3.ZERO
	crouching = false
	lean_over = null
	lean_back = LEAN_BACK
	_lean = 0.0
	_was = global_position
	_now = global_position
