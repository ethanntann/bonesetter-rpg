class_name PinHand
extends RefCounted
## Your other hand, pressing the body down so the force you put into a joint goes into it instead of
## sliding the whole body. The pin sits on a spot of skin and moves with the body under it. How well
## it holds a joint depends on how near it is to that joint's best pin spots (Patient.hold_quality).

const UNPIN_DISTANCE := 0.07             # pinning this close to your pin lifts it instead

var _patient: Patient
var _bone := -1                          # the bone your pin rests on (-1 = no pin)
var _local := Vector3.ZERO


func _init(patient: Patient) -> void:
	_patient = patient


func has_pin() -> bool:
	return _bone >= 0


## where your pin presses
func point() -> Vector3:
	return _patient.bone_transform(_bone) * _local if has_pin() else Vector3.ZERO


## how well your pin holds a joint (0..1)
func hold(key: String) -> float:
	return _patient.hold_quality(key, point()) if has_pin() else 0.0


## pin at a point on a body part; false if there's no bone there
func pin_at(part: String, p: Vector3) -> bool:
	var b := _patient.bone_for_point(part, p)
	if b < 0:
		return false
	_bone = b
	_local = _patient.bone_transform(b).affine_inverse() * p
	return true


func unpin() -> void:
	_bone = -1


## aiming here would lift the pin rather than move it
func is_on_pin(p: Vector3) -> bool:
	return has_pin() and point().distance_to(p) < UNPIN_DISTANCE

