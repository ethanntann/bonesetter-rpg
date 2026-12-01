class_name WallMaker
## Decides where a joint is stuck: a direction the limb can actually reach from how the body lies
## now (not into the table or the body), and how the patient would describe it in words.


const CRACK_STEP := 0.1                  # each crack moves the stop at least about this far (radians)
const HIP_STOP := Vector2(0.4, 0.6)      # how far a stuck hip moves before its stop (radians, from..to): enough to feel it move first
const ARCH_WAY := -1.0                   # the mid-back gives one way only: arching back, as weight on it face down pushes it


## the walls for a stuck joint: one, or two for a limb stuck two ways. `cracks` = (min, max) per wall.
static func make(patient: Patient, key: String, two_way: bool, cracks: Vector2i, check_reach := true) -> Array[StuckWall]:
	var out: Array[StuckWall] = []
	var j := patient.get_joint(key)
	if j == null or j.axis_w.is_empty():
		return out
	for option in _options(j, two_way):
		var wanted := randi_range(cracks.x, cracks.y)
		var drawn: Array[float] = []                 # (one stop drawn per direction, kept for both passes)
		for dir in option.dirs:
			drawn.append(randf_range(option.range.x, option.range.y))
		# every direction and stop with room for all its cracks first; only if none has, fewer (a joint
		# without the range for every crack, a short-ranged back say, takes fewer rather than none)
		for fewer: bool in [false, true]:
			var wall := _first_fit(patient, j, option, drawn, wanted, fewer, check_reach)
			if wall != null:
				out.append(wall)
				break
	return out


## the first direction and stop (the drawn one, then nearer in: a wrist's range is short, one far out
## doesn't fit) with the room for `wanted` cracks; fewer: or as many as fit
static func _first_fit(patient: Patient, j: Joint, option: Dictionary, drawn: Array[float], wanted: int, fewer: bool, check_reach: bool) -> StuckWall:
	for d in option.dirs.size():
		var dir: Array[float] = option.dirs[d]
		for at: float in [drawn[d], lerpf(drawn[d], option.range.x, 0.5), option.range.x]:
			var n := wanted
			while fewer and n > 1 and not _fits(patient, j, dir, at + (n - 1) * CRACK_STEP, check_reach):
				n -= 1
			if _fits(patient, j, dir, at + (n - 1) * CRACK_STEP, check_reach):
				return StuckWall.new(dir, at, n, describe(patient, j, dir))
	return null


## the candidate directions (shuffled) and how far out the wall may sit, per wall to make
static func _options(j: Joint, two_way: bool) -> Array:
	if j.axes.size() == 2:
		# a limb: somewhere between swinging it and lifting it
		var far := Vector2(0.3, 0.7) if j.key.begins_with("arm") else HIP_STOP
		var degs: Array = [randf_range(0.0, 30.0), randf_range(60.0, 90.0)] if two_way else [randf_range(0.0, 90.0)]
		var out: Array = []
		for deg in degs:
			# the chosen angle first; if the limb can't get there either way (on some bodies a swing
			# straight out runs into the table or the body), angles nearer the middle instead
			var dirs: Array = []
			var tries: Array = [deg, lerpf(deg, 45.0, 0.5), 45.0]
			if not two_way:
				tries.append_array([20.0, 0.0])
			for a in tries:
				var th := deg_to_rad(a)
				var these: Array = []
				for sg in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
					var d: Array[float] = [cos(th) * sg.x, sin(th) * sg.y]
					these.append(d)
				these.shuffle()
				dirs.append_array(these)
			out.append({"dirs": dirs, "range": far})
		return out
	# one axis: either way (a knee only bends one way)
	var r := Vector2(0.15, 0.3)
	var signs := [1.0, -1.0]
	if j.key.begins_with("knee"):
		r = Vector2(0.45, 1.0)
		signs = [1.0]
	elif j.key == "neck":
		r = Vector2(0.35, 0.7)
	elif j.key.begins_with("wrist") or j.key.begins_with("ankle"):
		r = Vector2(0.2, 0.4)
	elif j.key == "bend":
		r = Vector2(0.12, 0.25)
	elif j.key == "arch":
		r = Vector2(0.1, 0.16)
		signs = [ARCH_WAY]
	elif j.key == "pelvis":
		r = Vector2(0.04, 0.07)                      # (it's never turned: this only sets how tight it is)
	signs.shuffle()
	var dirs1: Array = []
	for s in signs:
		var d1: Array[float] = [s]
		dirs1.append(d1)
	return [{"dirs": dirs1, "range": r}]


## the wall (where its last crack will leave it) and a bit past it lie inside the joint's range, and
## the limb gets there without going into the table or the body
static func _fits(patient: Patient, j: Joint, dir: Array[float], at: float, check_reach: bool) -> bool:
	var reach := at + StuckWall.GIVE_SHOW + 0.08
	for d in dir.size():
		var target := dir[d] * reach
		if target < j.lim[d].x - 0.01 or target > j.lim[d].y + 0.01:
			return false
	if not check_reach:
		return true
	var space := patient.get_world_3d().direct_space_state
	var start := patient.penetration(j, Basis.IDENTITY, space)
	var now := 0.0
	for d in dir.size():
		now += j.a[d] * dir[d]
	for n in range(1, 7):
		if patient.penetration(j, turn_along(j, dir, reach * n / 6.0 - now), space) > start + 0.01:
			return false
	return true


## the joint can be brought to these angles from where it is: inside its range, and the limb gets
## there without going into the table or the body
static func reaches(patient: Patient, j: Joint, angles: Array[float]) -> bool:
	for d in angles.size():
		if angles[d] < j.lim[d].x - 0.01 or angles[d] > j.lim[d].y + 0.01:
			return false
	var space := patient.get_world_3d().direct_space_state
	var start := patient.penetration(j, Basis.IDENTITY, space)
	for n in range(1, 7):
		var part: Array[float] = []
		for d in angles.size():
			part.append((angles[d] - j.a[d]) * n / 6.0)
		if patient.penetration(j, turn_along(j, part, 1.0), space) > start + 0.01:
			return false
	return true


## the world rotation that moves joint j by `amount` along a direction in its angle space
static func turn_along(j: Joint, dir: Array[float], amount: float) -> Basis:
	var b := Basis.IDENTITY
	for d in dir.size():
		b = Basis(j.axis_w[d], dir[d] * amount) * b
	return b


## how a patient would describe it: "swinging it out", "lifting it", "turning to the left"...
static func describe(patient: Patient, j: Joint, dir: Array[float]) -> String:
	if j.key.begins_with("knee"):
		return "bending the knee"
	if j.key == "bend":
		return "bending to the side"
	if j.key == "arch":
		return "arching back"
	if j.key == "pelvis":
		return "standing up straight"
	if j.key.begins_with("wrist"):
		return "bending the wrist"
	if j.key.begins_with("ankle"):
		return "flexing the foot"
	var ax := patient.body_axes()
	var left_w: Vector3 = ax[0]
	if j.key == "twist" or j.key == "neck":
		# which way the front of the chest / face turns
		var front: Vector3 = ax[2]
		var turned := turn_along(j, dir, 0.3) * front
		var verb := "twisting" if j.key == "twist" else "turning"
		return verb + (" to the left" if turned.dot(left_w) > front.dot(left_w) else " to the right")
	var p0 := j.end_w
	var p1 := j.pivot_w + turn_along(j, dir, 0.25) * (j.end_w - j.pivot_w)
	var disp := p1 - p0
	var up := disp.y / maxf(disp.length(), 0.0001)
	var torso: Dictionary = patient.caps.torso
	var outward := Geom.seg_dist(p1, torso.pa, torso.pb) - Geom.seg_dist(p0, torso.pa, torso.pb)
	if up > 0.7:
		return "lifting it"
	if up < -0.7:
		return "pressing it down"
	if outward > 0.0:
		return "swinging it out and up" if up > 0.3 else "swinging it out"
	return "swinging it in"
