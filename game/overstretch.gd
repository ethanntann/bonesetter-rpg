class_name Overstretch
extends RefCounted
## Feature: stretching a joint further than it goes. Two ways to do it: forcing a joint past the
## natural end of its range, and dragging a stuck joint on past its stop by hand (it gives to
## pressure, Space, not to pulling). Both fill that joint's meter: the further past you are, the
## faster it fills. It never drains: backing off only stops it filling, and what you've done to a
## joint stays done for the visit. Part-way up they warn you; full, it hurts, and it starts again
## from empty.
## "How far past" is a share of that joint's own range, so a wrist and a hip feel alike, and a
## frail patient (PatientProfile.frail) fills faster. To make hurting them easier or harder
## overall, change FILL_TIME.
##
## The stuck stop's window: touch the stop and hold, and it's firm. Keep shoving your hand on at
## it (StuckWall.shove) while you aren't pressing, and a window opens that the joint creeps into
## (StuckWall.soft). Pushing on while you press, or in a reflex, is holding it there: not counted.

const FILL_TIME := 0.6                   # held DEEP past, the meter fills in this long (seconds)
const DEEP := 0.08                       # ...DEEP being this share of the joint's range past where it stops
const FREE := 0.015                      # this little past (share of range) is nothing
const FASTEST := 2.0                     # however far past, it fills at most this many times faster than at DEEP
const WARN := 0.33                       # the meter this full, they warn you
const WARN_GAP := 2.0                    # ...at most this often (seconds)
const WARN_TENSES := 0.08                # ...and tense this much
const PAST_SHARE := 0.07                 # how far past a stuck joint's stop your hand can drag it (share of its range)
const SHOVE_FREE := 0.1                  # your hand aimed on this far past the stop (radians) is nothing: you found it...
const SHOVE_FULL := 0.45                 # ...and this much further has the window fully open
const PAST_OPENS := 0.75                 # the window takes this long to open (seconds): the joint creeps past, it doesn't lurch
const PAST_CLOSES := 0.4                 # ...and closes in this long once you press: pressing is how it gives
const PRESS_BEGUN := 0.01                # the first touch of pressure: from here on, being past the stop adds nothing to the meter
const PRESSING := 0.05                   # pressure above this: you're pressing it, not dragging it

var level := 0.0                         # the meter of the joint being overstretched now (0..1; 0 when none is)
var key := ""                            # ...and which joint that is ("" if none)

var _t: Treatment
var _at_stop := false                    # ...and it's a stuck stop it's being dragged past (not the natural end)
var _warned_at := -9.0
var _levels := {}                        # joint key -> its meter (0..1): kept all visit


func _init(treatment: Treatment) -> void:
	_t = treatment


func reset() -> void:
	level = 0.0
	key = ""
	_warned_at = -9.0
	_levels.clear()


## how full a joint's meter is (0..1)
func level_of(joint_key: String) -> float:
	return _levels.get(joint_key, 0.0)


## call every frame while playing
func update(dt: float) -> void:
	var depth := _past_natural_end()
	var past_stop := _past_stuck_stop(dt)
	_at_stop = past_stop > depth
	if _at_stop:
		depth = past_stop
		key = _t.held_work()[0].key
	if depth <= FREE:
		key = ""
		level = 0.0
		return
	level = level_of(key) + dt * minf(depth / DEEP, FASTEST) / FILL_TIME * _t.profile.frail
	_levels[key] = level
	if level >= 1.0:
		_hurt()
	elif level >= WARN and _t.game_time - _warned_at > WARN_GAP:
		_warned_at = _t.game_time
		_t.tension = minf(1.0, _t.tension + WARN_TENSES)
		Sfx.play("strain")
		_t.say(GameData.line("over_warn"), true)


## how far your hand is forcing a held joint past the end of its range (share of that range)
func _past_natural_end() -> float:
	var most := 0.0
	for k: String in _t.hands.held:
		var j := _t.patient.get_joint(k)
		if j.at_wall:                                # (held at a stuck stop, it's nowhere near its natural end that way: your aim running on past both is the stop's business, below)
			continue
		var share := j.overreach_share()
		if share > most:
			most = share
			key = k
	return most


## open or close each stuck stop's window, and return how far the worked joint has been dragged
## into its own (share of its range)
func _past_stuck_stop(dt: float) -> float:
	var work := _t.held_work()
	var worked: StuckWall = work[1] if not work.is_empty() else null
	for k: String in _t.problems():
		var j := _t.patient.get_joint(k)
		for w: StuckWall in j.walls:
			var open: bool = w == worked and not w.out and _t.reflex == null and _t.press < PRESSING and not _t.cine.is_playing()   # (a dislocated joint doesn't creep past its stop: it's rigid)
			if not open:
				w.shove = 0.0
			var window := PAST_SHARE * j.range_along(w.dir)
			var wide := window * clampf((w.shove - SHOVE_FREE) / SHOVE_FULL, 0.0, 1.0)
			w.soft = move_toward(w.soft, wide, dt * window / (PAST_OPENS if wide > w.soft else PAST_CLOSES))
	if worked == null or worked.soft <= 0.0:
		return 0.0
	if _t.press >= PRESS_BEGUN or _t.reflex != null: # (pressing, the window is closing and the joint is on its way back to the stop:
		return 0.0                                   # that isn't dragging it past, so it adds nothing. Pressing is the right thing to do)
	var j0: Joint = work[0]
	return maxf(0.0, worked.along(j0.a) - worked.limit(_t.tension)) / j0.range_along(worked.dir)


## the meter filled: one hurt, and they pull it back to where it should stop
func _hurt() -> void:
	level = 0.0
	_levels[key] = 0.0
	var j := _t.patient.get_joint(key)
	if _at_stop:
		j.open_wall().soft = 0.0
	else:
		j.clamp_target()
	_t.hurt_by(GameData.line("over_hurt"), key)
