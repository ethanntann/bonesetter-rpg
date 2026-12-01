class_name Hands
extends Node3D
## Your two hands. Left click grabs the body part under the crosshair and the limb follows the mouse
## (GripHand); right click sets your other hand on what you aim at, to hold the body still (PinHand).
## A hand goes where you look, so the pin is set before you take hold of a limb. Taking hold where
## your pin already is puts one hand over the other: you lean on that spot instead of levering
## (BodyWeightThrust). A grip or pin out of reach slips away.
## What they show in the world is HandMarkers; aiming is BodyAim.
## The hands report what you do through signals and know nothing about the game's rules; the game
## tells them when they may act (can_act, can_drag) and what your grip feels (set_force).

signal grabbed(key: String)
signal pin_changed(at: Vector3, pinned: bool)
signal pin_while_holding                 # you tried to pin with a limb in your other hand
signal pressed                           # a tap of the press button
signal roll_requested(dir: int)
signal moved_while_holding(relative: Vector2)

const STACK_NEAR := 0.1                  # taking hold this near your pin (metres) puts that hand on top of it
const LEAN_PUSH := 0.5                   # a thrust drives your hands down this much of a shift's flick
const SLIP := 0.25                       # a grip or pin this far beyond your reach slips away

@export var patient: Patient
@export var reach := 1.1                 # how far your hands reach from your eyes
@export var aim_slack := 0.03            # metres of forgiveness around each body part when aiming
@export var follow := 0.9                # how closely a held limb follows the mouse
@export var max_turn := 0.06             # most a joint turns per mouse event (radians)

var can_act := true                      # may grab and pin (set by the game)
var can_drag := true                     # held limbs follow the mouse (off during slow motion)
var shake := 0.0                         # how much your gripping hand trembles (set by the game)
var held: Array[String]:                 # the joints you're holding (the first is the main one)
	get:
		return _grip.held if _grip else ([] as Array[String])

var _grip: GripHand
var _pin: PinHand
var _markers: HandMarkers
var _flick := HandFlick.new()            # your gripping hand snapping out on a shift

@onready var player: Player = get_parent()
@onready var cam: Camera3D = player.get_node("Head/Camera3D")


func _ready() -> void:
	if patient == null:
		push_error("Hands: drag the Patient node into the Patient slot in the Inspector")
		return
	_grip = GripHand.new(patient, cam)
	_pin = PinHand.new(patient)
	_markers = HandMarkers.new(cam)
	add_child(_markers)


# ---------------- what the game reads ----------------

func is_holding() -> bool:
	return _grip.is_holding()


func main_joint() -> String:
	return _grip.main_joint()


## anywhere on a limb works its stuck joint (GripHand.lead_to_stuck): on in the lessons
func lead_to_stuck(on: bool) -> void:
	_grip.lead_to_stuck = on


func has_pin() -> bool:
	return _pin.has_pin()


## the spot you're holding, on the skin (it moves with the bone under it)
func grip_point() -> Vector3:
	return _grip.point()


## the body part your holding hand is on ("" if it isn't holding)
func grip_part() -> String:
	return _grip.part if is_holding() else ""


## where your pin hand presses (it moves with the body under it)
func pin_point() -> Vector3:
	return _pin.point()


## how well your pin holds a joint (0..1)
func pin_hold(key: String) -> float:
	if leaning():                                    # leaning on a spot, it's held if both hands are on it
		return 1.0 if stacked() else 0.0
	return _pin.hold(key)


## where your hand is on the body: the spot you hold, or else the spot under the crosshair (null if
## you're not near the body)
func hand_point() -> Variant:
	if is_holding():
		return grip_point()
	var hit := _aim()
	return null if hit.is_empty() else hit.point


## the body part under the crosshair ("" if none)
func hovered_part() -> String:
	var hit := _aim()
	return "" if hit.is_empty() else hit.part


# ---------------- what the game tells the hands ----------------

## what your grip feels: 0 nothing, 1 on the wall, 2 straining, 3 too rough, 4 ready (and the dot's size)
func set_force(level: int, size := 1.0) -> void:
	_markers.set_force(level, size)


## your hand runs into something solid: it jolts back toward you, the view kicks, the grip dot pops
func bump() -> void:
	_markers.bump((cam.global_position - grip_point()).normalized() if is_holding() else -cam.global_basis.z)


## how far your gripping hand is jolted back right now (the first-person body adds this)
func recoil_offset() -> Vector3:
	return _markers.recoil_offset() + _flick.offset()


## your hands are on a joint you lean your weight into (the mid-back): one over the other, and
## they move together
func leaning() -> bool:
	return is_holding() and _grip.leaning


## ...and that spot is a joint's sore spot
func on_spot() -> bool:
	return leaning() and _grip.on_spot


## ...and your other hand is on top of the first
func stacked() -> bool:
	return leaning() and has_pin() and pin_point().distance_to(grip_point()) <= STACK_NEAR


## the spot on the spine your hand goes to for a joint you lean on (world)
func lean_spot(key: String) -> Vector3:
	return _grip.lean_spot(key)


## the body part your gripping hand is on ("" if it's on none)
func held_part() -> String:
	return _grip.part if is_holding() else ""


## a slash flings the limb you hold the way the mouse went (power: 1 for a crack, less otherwise)
func fling(dir: Vector2, power: float) -> void:
	if leaning():
		_flick.start(Vector3.DOWN * LEAN_PUSH * power)          # both hands drive straight down, whichever way the mouse went
	elif is_holding() and dir != Vector2.ZERO:
		_flick.start(HandFlick.world_dir(cam, dir) * power)     # your hand goes with it
	_grip.fling(dir, power)


func let_go() -> void:
	if stacked():                                    # stacked hands come off together: the next time, you set one down again first
		_pin.unpin()
	_grip.release()
	player.holding_limb = false


func unpin() -> void:
	_pin.unpin()


# ---------------- input ----------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("grab") and can_act:
		_try_grab()
	elif event.is_action_released("grab"):
		if is_holding():
			let_go()
	elif event.is_action_pressed("pin") and can_act:
		_pin_action()
	elif event.is_action_pressed("press"):
		pressed.emit()
	elif event.is_action_pressed("roll_right"):
		roll_requested.emit(1)
	elif event.is_action_pressed("roll_left"):
		roll_requested.emit(-1)
	elif event is InputEventMouseMotion and is_holding():
		moved_while_holding.emit(event.relative)
		if can_drag:
			_grip.drag(event.relative, follow, max_turn)


func _process(dt: float) -> void:
	if is_holding() and (not Input.is_action_pressed("grab") or _too_far(grip_point())):
		let_go()
	player.follow_point = grip_point() if is_holding() else null
	player.pinning = has_pin()
	if has_pin() and _too_far(pin_point()):
		unpin()
	var grip: Variant = null
	var pin: Variant = null
	if is_holding():
		grip = grip_point()
	if has_pin():
		pin = pin_point()
	_markers.update(dt, grip, pin)
	_flick.update(dt)


func _too_far(p: Vector3) -> bool:
	return p.distance_to(cam.global_position) > reach + SLIP


func _aim() -> Dictionary:
	return BodyAim.pick(cam, patient, reach, aim_slack)


func _try_grab() -> void:
	var hit := _aim()
	var onto_pin: bool = has_pin() and not hit.is_empty() and (hit.point as Vector3).distance_to(pin_point()) <= STACK_NEAR
	if has_pin() and not hit.is_empty() and not onto_pin:    # on the back, reaching for the same joint your other hand is on is reaching for that hand
		var pinned_on := _grip.lean_joint(BodyAim.part_near(patient, pin_point()), pin_point())
		onto_pin = pinned_on != "" and pinned_on == _grip.lean_joint(hit.part, hit.point)
	if onto_pin:                                     # taking hold where your other hand already is: one over the other, to lean on it
		if not _grip.grab_stacked(BodyAim.part_near(patient, pin_point()), pin_point()):
			return
	elif not _grip.grab(hit):
		return
	player.holding_limb = true
	grabbed.emit(main_joint())


## take hold of a body part at a point on it (as a click on it would)
func grab_part(part: String, point: Vector3) -> bool:
	return _grip.grab({"part": part, "t": 0.5, "point": point})


## set your gripping hand on top of your pin (as a click on your pinning hand would)
func grab_onto_pin() -> bool:
	return has_pin() and _grip.grab_stacked(BodyAim.part_near(patient, pin_point()), pin_point())


## pin what you aim at, or lift your pin if you aim at it, as right-click does. The game never places
## your pin for you: it goes where you look, so set it before you take hold of a limb
func pin_action() -> void:
	_pin_action()


func _pin_action() -> void:
	if is_holding():                                 # a hand goes where you look, and holding a limb you can't look about: let go first
		pin_while_holding.emit()
		return
	var hit := _aim()
	if hit.is_empty():
		return
	if _pin.is_on_pin(hit.point):
		unpin()
		pin_changed.emit(hit.point, false)
		return
	_pin_here(hit.part, hit.point)


func _pin_here(part: String, p: Vector3) -> void:
	if _pin.pin_at(part, p):
		pin_changed.emit(p, true)
