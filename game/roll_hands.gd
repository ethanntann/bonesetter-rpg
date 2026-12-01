class_name RollHands
extends RefCounted
## Feature: your hands turn the patient over. While they roll (PatientRoller: they turn where they
## lie, on the table), you step in to arm's length and your two hands go to the shoulder and the
## hip on the side of the body that's coming up, and stay on those spots as the body turns under
## them. So it reads as you bringing them over. This only places you and your hands
## (Player.lean_over, FpBody.free_hands); the roll itself is the patient's.

const SHOULDER := 0.8                    # how far up the trunk the upper hand goes (0 hips .. 1 neck)...
const HIP := 0.15                        # ...and the lower one
const OUT := 0.55                        # how far out from the spine toward that side (x the trunk's radius)...
const UP := 0.5                          # ...and up from it, as the roll begins (x the trunk's radius)
const STAND_BACK := 0.42                 # you step in to this far from the middle of them (metres)...
const BEND := 0.9                        # ...and bend toward them this much (Player.lean_sink), so your arms reach

var _t: Treatment
var _rolling := false
var _near: Array[Vector3] = []           # the two spots on the side nearest you, in the body's space...
var _far: Array[Vector3] = []            # ...and on the far side
var _was: Array[Vector3] = []            # where the near and far shoulder spots were when it began (world)
var _side: Array[Vector3] = []           # the side chosen: the one coming up ([] until it's clear which)
var _middle := Vector3.ZERO              # the middle of them as the roll began (world): what you step in to


func _init(treatment: Treatment) -> void:
	_t = treatment


func reset() -> void:
	_stop()


## call every frame, after BodyWeightThrust's update (which also places you, and clears that when
## you aren't leaning)
func update() -> void:
	var now := _t.patient.is_rolling()
	if now and not _rolling:
		_begin()
	elif not now and _rolling:
		_stop()
	_rolling = now
	if not _rolling:
		return
	_t.player.lean_over = _middle
	_t.player.lean_back = STAND_BACK
	_t.player.lean_sink = BEND
	var body := _body()
	if body == null:
		return
	var here := _t.patient.global_transform
	if _side.is_empty():                             # which side is coming up? the one whose shoulder has risen
		var near_up := (here * _near[0]).y - _was[0].y
		var far_up := (here * _far[0]).y - _was[1].y
		if absf(near_up - far_up) < 0.004:
			return
		_side = _near if near_up > far_up else _far
	var a := here * _side[0]
	var b := here * _side[1]
	var cam := _t.player.cam
	var a_left: bool = cam.to_local(a).x < cam.to_local(b).x     # (the spot further left in your view takes your left hand: arms don't cross)
	body.free_hands = {"Left": a if a_left else b, "Right": b if a_left else a}


## a roll begins: mark the shoulder and hip spots on both sides of the body, as it lies now
func _begin() -> void:
	var c: Dictionary = _t.patient.caps.torso
	_middle = (c.pa as Vector3).lerp(c.pb, 0.5)
	var spine: Vector3 = ((c.pb as Vector3) - (c.pa as Vector3)).normalized()
	var away: Vector3 = _middle - _t.player.global_position
	away.y = 0.0
	away = (away - spine * away.dot(spine)).normalized()         # straight across the body from you
	var inv := _t.patient.global_transform.affine_inverse()
	_near.clear()
	_far.clear()
	for up_it: float in [SHOULDER, HIP]:
		var on_spine: Vector3 = (c.pa as Vector3).lerp(c.pb, up_it) + Vector3.UP * float(c.r) * UP
		_near.append(inv * (on_spine - away * float(c.r) * OUT))
		_far.append(inv * (on_spine + away * float(c.r) * OUT))
	var here := _t.patient.global_transform
	_was = [here * _near[0], here * _far[0]]
	_side = []


func _stop() -> void:
	if _rolling:
		var body := _body()
		if body:
			body.free_hands = {}
		_t.player.lean_over = null
		_t.player.lean_back = Player.LEAN_BACK
	_rolling = false
	_side = []


## your first-person body (null if there's none)
func _body() -> FpBody:
	return _t.get_tree().get_first_node_in_group(FpBody.GROUP) as FpBody
