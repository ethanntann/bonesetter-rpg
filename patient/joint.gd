class_name Joint
extends RefCounted
## One joint of the patient puppet: angles on one or two axes (radians, 0 = relaxed),
## driven by muscle tone, gravity, contact with things, and your hand when you hold it.

const SPARED_NEAR := 0.06               # lying within this share of its range of an end when you take hold, a joint is spared at that end...
const SPARED_UNTIL := 0.1                # ...until you've brought it this share of its range away from it

var key: String
var bone := -1                       # the bone this joint turns
var end_bone := -1                   # the far end of what it carries (for gravity and levers)
var end_local: Variant = null        # ...or, on a model with no bone there, that point in this joint's bone's space (Vector3)
var posed := true                    # it turns its bone (false: another joint already turns that bone on this model, or it's the bone that carries the whole body)
var spot_local: Variant = null       # where the joint is, if not at its bone: that point in the bone's space (Vector3; the spine's thrust joints)
var axes: Array[Vector3] = []        # turning axes, in skeleton space
var lim: Array[Vector2] = []         # (min, max) angle on each axis
var base: Array[float] = []          # angle added on top (how the limb lies when relaxed)
var posture: Array[float] = []       # and on top of that, how a stuck joint is held guarded (eases to posture_want)
var posture_want: Array[float] = []
var a: Array[float] = []             # angle now
var v: Array[float] = []             # angular speed
var tg: Array[float] = []            # where your hand wants it (while held)
var grab := false                    # held by your hand
var spared: Array[int] = []          # per axis: the end of its range it lay at when you took hold (-1 the low end, 1 the high, 0 neither): it can't be forced past that end until you've brought it away from it (see take_hold)
var heavy := true                    # gravity pulls on it
var moves: Array = []                # body capsules this joint carries
var touching := false                # resting on something this frame
var a_before: Array[float] = []      # angles at the start of this physics frame
var contact_normal: Array[float] = [] # which way (in angle space) goes deeper into what it's touching
var axis_w: Array[Vector3] = []      # turning axes in the world, refreshed every frame
var pivot_w := Vector3.ZERO          # where it turns, in the world
var end_w := Vector3.ZERO            # the far end, in the world
var walls: Array[StuckWall] = []     # where it's stuck
var at_wall := false                 # pressed against a wall right now
var leaned_on := false               # your weight is on its sore spot (BodyWeightThrust): it's pressed against its stop where it lies
var spot_side := Vector3.ZERO        # its pressure point: which way from the joint, in its bone's space (ZERO = none)


func _init(k: String) -> void:
	key = k


func add_axis(axis: Vector3, limits: Vector2, base_angle: float) -> void:
	axes.append(axis)
	lim.append(limits)
	base.append(base_angle)
	posture.append(0.0)
	posture_want.append(0.0)
	a.append(0.0)
	v.append(0.0)
	tg.append(0.0)
	spared.append(0)


## back to relaxed and still, nothing stuck
func reset() -> void:
	for i in a.size():
		a[i] = 0.0
		v[i] = 0.0
		tg[i] = 0.0
		posture[i] = 0.0
		posture_want[i] = 0.0
	a_before = a.duplicate()                     # (so drawing doesn't swing in from where it was)
	grab = false
	walls.clear()
	spot_side = Vector3.ZERO


## the first stuck spot not cracked yet, or null
func open_wall() -> StuckWall:
	for w in walls:
		if not w.done:
			return w
	return null


func is_stuck() -> bool:
	return open_wall() != null


## how far it can naturally turn along `dir` (radians, before any forcing): the first of its axes to
## reach the end of its range
func natural_end(dir: Array) -> float:
	var end := INF
	for i in mini(dir.size(), lim.size()):
		var d: float = dir[i]
		if absf(d) < 0.001:
			continue
		end = minf(end, (lim[i].y if d > 0.0 else lim[i].x) / d)
	return end


## how far your hand is forcing it past its natural range (radians, 0 if not)
func overreach() -> float:
	var o := 0.0
	for i in tg.size():
		o = maxf(o, maxf(lim[i].x - tg[i], tg[i] - lim[i].y))
	return o


## ...and as a share of its range on the axis it's forced along (so every joint reads alike)
func overreach_share() -> float:
	var o := 0.0
	for i in tg.size():
		o = maxf(o, maxf(lim[i].x - tg[i], tg[i] - lim[i].y) / maxf(lim[i].y - lim[i].x, 0.01))
	return o


## its whole range along `dir`, end to end (radians)
func range_along(dir: Array) -> float:
	var back: Array = dir.map(func(d): return -d)
	var r := natural_end(dir) + natural_end(back)
	return r if r > 0.01 and r < INF else 1.0


## your hand takes hold: it wants the joint where it is. A joint that lies at an end of its range
## (a straight elbow or knee does, relaxed) is spared at that end: the first stray movement of your
## hand that way can't force it. Bring it SPARED_UNTIL of its range away from that end and it's a
## joint like any other again, which a deliberate push does force
func take_hold() -> void:
	grab = true
	tg = a.duplicate()
	for i in a.size():
		var near := SPARED_NEAR * (lim[i].y - lim[i].x)
		spared[i] = -1 if a[i] < lim[i].x + near else (1 if a[i] > lim[i].y - near else 0)


## how far your hand's target may go on axis i, allowed `margin` past the range (forcing it),
## except past an end it's spared at
func target_range(i: int, margin: float) -> Vector2:
	var away := SPARED_UNTIL * (lim[i].y - lim[i].x)
	if (spared[i] < 0 and a[i] > lim[i].x + away) or (spared[i] > 0 and a[i] < lim[i].y - away):
		spared[i] = 0
	return Vector2(lim[i].x - (0.0 if spared[i] < 0 else margin), lim[i].y + (0.0 if spared[i] > 0 else margin))


## pull your hand's target back inside the natural range
func clamp_target() -> void:
	for i in tg.size():
		tg[i] = clampf(tg[i], lim[i].x, lim[i].y)


## nudge its speed along a direction in angle space (one number per axis)
func push(dir: Array[float], amount: float) -> void:
	for d in mini(dir.size(), v.size()):
		v[d] += dir[d] * amount
