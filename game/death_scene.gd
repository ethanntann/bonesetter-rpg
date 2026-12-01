class_name DeathScene
extends RefCounted
## Feature: losing a patient. Hurt one joint too often, or lose too much merit, and they die: the
## screen letterboxes, the joint that killed them breaks with a crunch (in x-ray: wrenched out of
## place and fractured, see BoneAnatomy), the colour drains, a low gong sounds, then the card.

const CRUNCH_AT := 0.45                  # seconds in: the joint breaks
const GONG_AT := 1.6                     # the gong
const CARD_AT := 4.6                     # the card
const FALLBACK_JOINT := "neck"

var key := ""                            # the joint that killed them
var t := -1.0                            # seconds since they died (-1 = alive)
var crunched := false

var _treatment: Treatment
var _gonged := false


func _init(treatment: Treatment) -> void:
	_treatment = treatment


func reset() -> void:
	t = -1.0
	crunched = false


func start(joint_key: String) -> void:
	key = joint_key if _treatment.patient.get_joint(joint_key) else FALLBACK_JOINT
	t = 0.0
	crunched = false
	_gonged = false
	_treatment.ui.letterbox(true)
	_treatment.ui.set_death_title(_title(), 0.0)


## how much of the colour has drained (0..1)
func grey() -> float:
	return clampf((t - 0.6) / 2.2, 0, 1) if t >= 0.0 else 0.0


## 1 while alive, fading to 0 as they die (their breathing stops)
func alive() -> float:
	return 1.0 if t < 0.0 else maxf(0.0, 1.0 - t / 1.2)


## where the camera looks while it plays (null when it isn't)
func focus() -> Variant:
	var game := _treatment
	if t >= 0.0 and (game.phase == Treatment.Phase.DYING or (game.phase == Treatment.Phase.DONE and not game.ui.is_card_shown())):
		return game.patient.get_joint(key).pivot_w
	return null


## play it out (real time); true once it's over and the card should show
func update(rdt: float) -> bool:
	t += rdt
	_treatment.ui.set_death_title(_title(), clampf((t - 2.6) / 1.4, 0, 1))
	if not crunched and t >= CRUNCH_AT:
		crunched = true
		_crunch()
	if not _gonged and t > GONG_AT:
		_gonged = true
		Sfx.play("die")
	return t > CARD_AT


func _crunch() -> void:
	var game := _treatment
	var j := game.patient.get_joint(key)
	for d in j.v.size():
		j.v[d] += (5.0 if d == 0 else -3.0) * (1.0 if randf() < 0.5 else -1.0)
	Effects.burst(game, j.pivot_w, 100, Color(1, 0.12, 0.08), 0.9)
	game.anatomy.break_joint(key)
	Sfx.play("crunch")
	Sfx.play("grunt")
	game.ui.impact(j.pivot_w, true, game.patient.looks)


func _title() -> String:
	return _treatment.profile.first_name() + " has died."
