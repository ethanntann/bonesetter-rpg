class_name Shift
extends RefCounted
## Feature: the shift. A flick of the mouse on a joint that's ready puts it right: the limb snaps
## the way you flicked, the bone goes home (BoneAnatomy), the impact frame and slow motion play
## (Cinematics, GameUI.impact), merit is earned, and the joint either needs working again (one of
## several shifts) or is free. A flick too early only jerks the limb, with a dull knock and a shake
## of the force meter (Treatment.refuse): not yet.
## Other mechanics end in the same shift without a flick of their own: the spasm's release, the
## body-weight thrust, a dislocation's swing home (they call shift_held).

const FLING_NOT_READY := 0.5             # a flick that doesn't shift still jerks the limb (this much of a shift's)
const PART_PUSH := 2.0                   # how hard a part-shift kicks the joint on (angular speed)...
const FULL_PUSH := 4.5                   # ...and the one that frees it
const PART_CRACK_DB := -4.0              # a part-way shift's crack, this much quieter than the joint freed
const PART_KEEPS_TENSION := 0.5          # a part-shift leaves them this much of their tension
const PART_JERK := 0.6                   # how hard a part-shift jolts the body
const PART_HITSTOP := 0.08               # the freeze on a part-shift (seconds)
const ROOM_SHORT := 0.04                 # the stop never moves closer than this to the joint's natural end (radians)
const GOLD := Color(1, 0.78, 0.36)
## each kind of shift's impact frame: what plays on top of its black-and-white ink (ScreenEffects)
## ("ripple" isn't on the screen: it's the patient's own skin rippling out from your hands, just after the
## ink; "plain": no ink at all, nothing on the screen, no see-through body with its bones in the
## close-up, and a ripple starts at once)
const IMPACT := {
	"part": [["lines"], ["shock"]],      # one of several shifts: speed lines or a shockwave, either at random
	"free": ["bolt"],                    # the shift that frees it: lightning
	"thrust": ["ripple", "plain"],       # your weight dropped through the back: no ink, no bones; the flesh ripples out from your hands
}
const RIPPLE_TIME := 0.6                 # the skin's ripple runs this long (seconds), once the ink is over

var _t: Treatment


func _init(treatment: Treatment) -> void:
	_t = treatment


func reset() -> void:
	pass


## a flick of the mouse (dir: the way it went on screen; was_ready: the joint was ready a moment ago)
func flick(dir: Vector2, was_ready: bool) -> void:
	if _t.thrust.active():                           # hands stacked: the flick is a thrust, by its own rule
		_t.thrust.slash(dir)
		return
	var work := _t.held_work()
	if work.is_empty():
		return
	var j: Joint = work[0]
	var w: StuckWall = work[1]
	if w.out:                                        # a dislocation doesn't go back with a flick
		_t.reduction.slash(j, w)
		return
	if not (j.at_wall or was_ready):
		return
	if w.ready or was_ready:
		_shift(j, w, dir)
		return
	_t.hands.fling(dir, FLING_NOT_READY)
	_t.refuse()


## shift the stuck spot you hold on joint `key` now (dir: the way your hand goes with it)
func shift_held(key: String, dir: Vector2) -> void:
	var j := _t.joint(key)
	if j and j.open_wall():
		_shift(j, j.open_wall(), dir)


func _shift(j: Joint, w: StuckWall, dir: Vector2) -> void:
	var clean := _t.take_opening(j.key)              # (clean: straight after a reflex passed)
	if not w.out:
		_t.hands.fling(dir, 1.0)                     # the limb snaps the way you flicked (a dislocation slides home: no fling)
	_t.anatomy.snap(j.key)
	_t.stop_reflex()                                 # the shift ends whatever the body was doing
	_t.shifts += 1
	_t.rules.last_ready_time = -9.0                  # (a shift uses up the joint being ready: the next flick needs it ready again, however the mouse goes on after this one or however long a pause held the clock)
	if w.left > 1:
		_part(j, w, clean)
	else:
		_free(j, w, clean)
	_t.ignore_mouse_for(_t.cine.time_left())
	_t.refresh_todo()


## one of several shifts: it frees a little range and needs working again
func _part(j: Joint, w: StuckWall, clean: bool) -> void:
	w.crack_once(j.natural_end(w.dir) - StuckWall.GIVE_SHOW - ROOM_SHORT)
	_t.score += GameData.MERIT_PART_SHIFT + (GameData.MERIT_PART_CLEAN if clean else 0)
	_t.tension *= PART_KEEPS_TENSION
	_t.jerk = PART_JERK
	_t.cine.hitstop(PART_HITSTOP)
	if clean:
		_t.ui.pop("Clean +%d" % GameData.MERIT_PART_CLEAN, "gold", j.pivot_w, GameUI.NOTES_Y)
	j.push(w.dir, PART_PUSH)
	var fx := ScreenEffects.effects_for(IMPACT.thrust if _t.thrust.active() else IMPACT.part.pick_random())
	_t.cine.play_crack(j.pivot_w, true, j.bone, not "plain" in fx)
	_impact(j, false, fx)
	Sfx.play("crack", PART_CRACK_DB)                 # (every shift cracks: part-way a little quieter, with a pop on top)
	Sfx.play("pop")
	if _t.thrust.active():
		Sfx.play("crackle", -2.0)
	_t.melody.run(3, 0.05, 0.0, true)                # (a shift takes over from whatever the melody was still playing)
	Effects.burst(_t, j.pivot_w, 30, GOLD, 0.5)
	_t.ui.pop("Shift!", "gold", j.pivot_w, GameUI.WORDS_Y, true)
	_t.later(0.35, func(): _t.say(GameData.line("part_crack"), false))


## the last shift: the joint is free (or moves on to its other stuck way)
func _free(j: Joint, w: StuckWall, clean: bool) -> void:
	w.done = true
	_t.patient.posture.guard(j.key, j.is_stuck())    # freed: it relaxes (or guards its next stuck way)
	_t.cracks += 1
	_t.score += int(round(GameData.MERIT_SHIFT + GameData.MERIT_SHIFT_CALM * (1.0 - _t.tension))) + (GameData.MERIT_CLEAN if clean else 0)
	if clean:
		_t.ui.pop("Clean shift +%d" % GameData.MERIT_CLEAN, "gold", j.pivot_w, GameUI.NOTES_Y)
	if not w.out:
		j.push(w.dir, FULL_PUSH)
	_t.tension = 0.0
	var fx := ScreenEffects.effects_for(IMPACT.thrust if _t.thrust.active() else IMPACT.free)
	_t.cine.play_crack(j.pivot_w, false, j.bone, not "plain" in fx)
	_impact(j, true, fx)
	_t.perfect_char = "骨"
	_t.perfect_key = j.key
	_t.perfect_fx = 1.0
	Sfx.play("crack")
	if _t.thrust.active():
		Sfx.play("crackle")                          # (the spine: a run of pops down it under your weight)
	_t.melody.resolve(6, 0.05)                       # the melody walks home to its key note
	Effects.burst(_t, j.pivot_w, 70, GOLD, 0.7)
	_t.ui.pop("SHIFT!", "gold", j.pivot_w, GameUI.WORDS_Y, true)
	var relief := "reduced" if w.out else "crack"
	_t.later(0.42, func():
		_t.say(GameData.line(relief), false)
		Sfx.play("sigh")
		_t.melody.home())
	if not j.is_stuck():
		_t.joint_freed(j.key)
	_t.later(1.6, _t.finish_if_free)


## the impact frame on joint j (heavy: the shift that frees it), with these effects on its ink; a
## ripple runs out over their skin from your hands as the ink ends
func _impact(j: Joint, heavy: bool, fx: Array) -> void:
	var plain := "plain" in fx
	if not plain:
		_t.ui.impact(j.pivot_w, heavy, _t.patient.looks, fx)
	if "ripple" in fx:
		var from: Vector3 = _t.hands.grip_point() if _t.hands.is_holding() else j.pivot_w
		_t.patient.looks.ripple(from, 0.0 if plain else ScreenEffects.hold(heavy), RIPPLE_TIME / ScreenEffects.preview_speed)
