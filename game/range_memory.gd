class_name RangeMemory
extends RefCounted
## How far your hands have moved each joint, per direction, this visit: so the body can be compared
## with itself. A limb is compared with the same limb on the other side (left shoulder against right
## shoulder); the neck and back with themselves turned the other way (left turn against right).
## Joint angles are already mirrored between sides, so the same angles mean the same motion.

const BINS := 8                          # directions remembered for two-axis joints (single axis: + and -)
const MIN_REACH := 0.08                  # radians: less than this isn't a test of anything

var _reach := {}                         # joint key -> furthest reach (radians) per direction bin


func clear() -> void:
	_reach.clear()


## note how far joint j is moved right now
func record(j: Joint) -> void:
	var r := _length(j.a)
	if r < MIN_REACH:
		return
	if not _reach.has(j.key):
		var bins: Array[float] = []
		bins.resize(BINS if j.a.size() > 1 else 2)
		bins.fill(0.0)
		_reach[j.key] = bins
	var b := _bin(j.a)
	_reach[j.key][b] = maxf(_reach[j.key][b], r)


## how far the matching joint went the matching way (0 if you haven't tried it)
func other_side(key: String, dir: Array) -> float:
	var other := mirror(key)
	var d := dir.duplicate()
	if other == key:                     # the neck or back: compare with turning the other way
		for i in d.size():
			d[i] = -d[i]
	elif other == "":
		return 0.0
	if not _reach.has(other) or _length(d) < 0.0001:
		return 0.0
	var bins: Array = _reach[other]
	if d.size() == 1:
		return bins[_bin(d)]
	# its own direction's slice, and the neighbouring slice it's nearer to: a limb stopped at the end of
	# one axis turns a little off the way you pushed it, which can tip it into the next slice
	var width := TAU / BINS
	var angle := atan2(d[1], d[0]) / width
	var near := posmod(int(round(angle)), BINS)
	var next := posmod(int(round(angle)) + (1 if angle > round(angle) else -1), BINS)
	return maxf(bins[near], bins[next])


## the joint on the other side ("arm1" <-> "arm-1"); itself for the neck and back
static func mirror(key: String) -> String:
	if key.ends_with("-1"):
		return key.trim_suffix("-1") + "1"
	if key.ends_with("1"):
		return key.trim_suffix("1") + "-1"
	return key


static func _length(a: Array) -> float:
	var s := 0.0
	for x in a:
		s += x * x
	return sqrt(s)


static func _bin(a: Array) -> int:
	if a.size() == 1:
		return 0 if a[0] >= 0.0 else 1
	return posmod(int(round(atan2(a[1], a[0]) / (TAU / BINS))), BINS)
