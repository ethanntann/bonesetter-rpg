class_name GameData
## Every table the game reads, in one place: what joints and body parts are called,
## where tightness can shift (and which joints tug on each other), positions, reflex grades and looks, and what people say.
## Change the game's content here; the scripts only hold the rules.

## joint key -> [name, region]
const JOINTS := {"arm1": ["Left shoulder", "shoulder"], "arm-1": ["Right shoulder", "shoulder"],
	"leg1": ["Left hip", "hip"], "leg-1": ["Right hip", "hip"], "knee1": ["Left knee", "knee"],
	"knee-1": ["Right knee", "knee"], "neck": ["Neck", "neck"], "twist": ["Waist", "waist"],
	"bend": ["Lower back", "lower back"], "arch": ["Mid-back", "mid-back"], "pelvis": ["Pelvis", "pelvis"], "elbow1": ["Left elbow", "elbow"], "elbow-1": ["Right elbow", "elbow"],
	"wrist1": ["Left wrist", "wrist"], "wrist-1": ["Right wrist", "wrist"],
	"ankle1": ["Left ankle", "ankle"], "ankle-1": ["Right ankle", "ankle"]}

## body part (patient capsule) -> what it's called when you aim at it
const PARTS := {"torso": "Back", "head": "Head", "uparm1": "Left upper arm", "uparm-1": "Right upper arm",
	"forearm1": "Left forearm", "forearm-1": "Right forearm", "hand1": "Left hand", "hand-1": "Right hand",
	"thigh1": "Left thigh", "thigh-1": "Right thigh", "shin1": "Left calf", "shin-1": "Right calf",
	"foot1": "Left foot", "foot-1": "Right foot"}

## where tightness can shift after a crack
const NEIGHBOURS := {"knee1": ["leg1"], "knee-1": ["leg-1"], "arm1": ["neck", "twist"], "arm-1": ["neck", "twist"],
	"leg1": ["twist", "bend", "leg-1", "knee1"], "leg-1": ["twist", "bend", "leg1", "knee-1"],
	"neck": ["arm1", "arm-1", "twist", "arch"], "twist": ["leg1", "leg-1", "neck", "bend", "arch"], "bend": ["twist", "leg1", "leg-1"],
	"arch": ["neck", "twist"],
	"pelvis": ["bend", "twist", "leg1", "leg-1"],
	"elbow1": ["arm1"], "elbow-1": ["arm-1"],
	"wrist1": ["elbow1"], "wrist-1": ["elbow-1"], "ankle1": ["knee1"], "ankle-1": ["knee-1"]}

## how each of the trunk's joints is put right, for the to-do list: they share a body part, so
## the list says which is turned and which is pressed (the limbs are all levered: nothing to say)
const PUT_RIGHT := {"neck": "turn it, on their back", "twist": "turn it, on their side",
	"arch": "press it, face down", "bend": "press it, face down", "pelvis": "press it, face down"}

## positions, by Patient.pose_index(): 0 face down, 1 on a side, 2 on the back
const POSES := ["face down", "on their side", "on their back"]
## joints put right by a thrust, never by levering (BodyWeightThrust): your weight goes into them
## from above, so they're worked face down only
const THRUST_JOINTS := ["arch", "bend", "pelvis"]
## ...and where each is: how far up the trunk (0 hips .. 1 neck). They're spots on the spine, not
## bones: your hands go there, and the joint sits there on any model
const THRUST_SPOT := {"arch": 0.7, "bend": 0.32, "pelvis": 0.06}
## joints that can only be worked in some positions (POSES indices), the way a bonesetter would:
## the neck turns lying on the back; the back twists lying on a side (a lumbar roll); the spine's
## thrust joints are pressed from behind, face down; a knee is worked face down or on the back (lift
## the leg so the heel clears the table), not on a side
const POSE_NEEDED := {"neck": [2], "twist": [1], "bend": [0], "arch": [0], "pelvis": [0], "knee1": [0, 2], "knee-1": [0, 2]}

## merit: what a shift earns and what a mistake costs
const MERIT_PART_SHIFT := 25             # one of several shifts on a joint...
const MERIT_PART_CLEAN := 15             # ...and more if it was clean (straight after a reflex passed)
const MERIT_SHIFT := 60                  # the shift that frees a joint...
const MERIT_SHIFT_CALM := 40             # ...plus up to this much, the calmer they were...
const MERIT_CLEAN := 30                  # ...and more if it was clean
const HURT_COST := 15                    # a hurt
const FLINCH_COST := 20                  # they flinched away from you

## where a pin holds each joint best: [body part, how far along it 0..1]
const PIN_SPOTS := {
	"neck": [["torso", 0.85]],
	"arm1": [["torso", 0.85]], "arm-1": [["torso", 0.85]],
	"elbow1": [["uparm1", 0.5], ["torso", 0.85]], "elbow-1": [["uparm-1", 0.5], ["torso", 0.85]],
	"twist": [["torso", 0.1], ["torso", 0.8]], "bend": [["torso", 0.1]],
	"arch": [["torso", 0.7]],                           # (your other hand goes on top of the first)
	"pelvis": [["torso", 0.06]],
	"leg1": [["torso", 0.1]], "leg-1": [["torso", 0.1]],
	"knee1": [["thigh1", 0.55], ["torso", 0.1]], "knee-1": [["thigh-1", 0.55], ["torso", 0.1]],
	"wrist1": [["forearm1", 0.7]], "wrist-1": [["forearm-1", 0.7]],
	"ankle1": [["shin1", 0.75]], "ankle-1": [["shin-1", 0.75]],
}

## reflex grades by how late you are: [word, style, give, merit]  (0 = perfect, 1 = great)
const GRADES := [["Perfect", "gold", 0.35, 10], ["Great", "jade", 0.25, 7]]
## how long the joint stays open after a perfect / great reflex (seconds)
const OPEN_TIME := [1.7, 1.4]

const REFLEX_KANJI := {"pull": "反", "spasm": "痉", "breath": "屏"}
const REFLEX_COLOR := {"pull": Color("#ff6a3a"), "spasm": Color("#4fd2ff"), "breath": Color("#b98cff")}

## what the patient says, by moment: data/patient_lines.json ({moment: [lines]}), so it can be
## rewritten without touching code (tools/dialogue_editor.html edits that file). Read once
const LINES_FILE := "res://data/patient_lines.json"
static var _lines := {}

static func joint_name(key: String) -> String:
	return JOINTS[key][0] if JOINTS.has(key) else key


## where the patient asks you to hold them, for a joint your pin can't hold (the "pin_here" lines)
const PIN_WORDS := {"arm": "my shoulders", "neck": "my shoulders", "leg": "my hips", "twist": "my hips",
	"knee": "my thigh", "elbow": "my upper arm", "wrist": "my forearm", "ankle": "my calf"}


static func pin_words(key: String) -> String:
	return PIN_WORDS.get(key.trim_suffix("-1").trim_suffix("1"), "me")


static func region(key: String) -> String:
	return JOINTS[key][1] if JOINTS.has(key) else key


static func part_name(part: String) -> String:
	return PARTS.get(part, part)


## moving one joint tugs on the other (they're neighbours, either way round)
static func tugs(moved: String, other: String) -> bool:
	return moved != other and (other in NEIGHBOURS.get(moved, []) or moved in NEIGHBOURS.get(other, []))


## a joint lets go without a reflex when you've earned it: the patient calm (tension no more than
## SPARE_CALM), your pin good (at least SPARE_PIN of a full one), the joint never hurt and never pressed
## into the red this shift, and your pressure held in the band where it gives for SPARE_HOLD seconds
## on end. Even then it's only a chance (SPARE_CHANCE): otherwise the reflex comes as usual, as it does
## if you lose any of that.
const SPARE_CHANCE := 0.3
const SPARE_CALM := 0.1
const SPARE_PIN := 0.85
const SPARE_HOLD := 1.5

## joints that may come in dislocated instead of stuck (Reduction): they need two axes, to line up
const CAN_DISLOCATE := ["arm1", "arm-1", "leg1", "leg-1"]
## the ways the back is stuck are worked through the same part of the body (the trunk)
const SAME_PART := ["twist", "bend", "arch", "pelvis"]
## joints whose sore spot is on the back of the body (the rest: on the front)
const SPOT_ON_BACK := ["twist", "bend", "arch", "pelvis"]


## the ways of lying (POSES indices) a part of the body can be worked in, from the joints holding it
## moves: any way at all, unless some joint of it needs certain ways (then only those). The trunk
## takes both of the back's joints together: every way one of them is worked in
static func part_poses(keys: Array) -> Array:
	var out: Array = range(POSES.size())
	var trunk: Array = []
	for k in keys:
		if k in SAME_PART:
			for same in SAME_PART:
				for pose in poses_for(same):
					if not pose in trunk:
						trunk.append(pose)
		elif not poses_for(k).is_empty():
			out = out.filter(func(pose: int) -> bool: return pose in poses_for(k))
	if not trunk.is_empty():
		out = out.filter(func(pose: int) -> bool: return pose in trunk)
	return out


## how they lie after so many quarter turns (0 on the back, 1 / -1 on a side, 2 face down), as a POSES index
static func pose_of(quarters: int) -> int:
	return 2 - absi(quarters)


## the quarter turns (signed) that bring them from how they lie (quarters: 0 on the back, 1 / -1 on a
## side, 2 face down) to the nearest of the `wanted` ways of lying (POSES indices) that isn't how they
## lie now, going `prefer`'s way round (1 / -1) when it's no further. 0 if there is none.
static func roll_to(wanted: Array, quarters: int, prefer: int) -> int:
	var now := pose_of(quarters)
	for steps in [1, 2]:
		for dir in [prefer, -prefer]:
			var pose := pose_of(wrapi(quarters + dir * steps, -1, 3))
			if pose != now and pose in wanted:
				return dir * steps
	return 0


## can this joint be worked lying this way (a POSES index)?
static func pose_ok(key: String, pose: int) -> bool:
	return poses_for(key).is_empty() or pose in poses_for(key)


## the ways joint `key` can be worked lying (POSES indexes; [] = any)
static func poses_for(key: String) -> Array:
	return POSE_NEEDED.get(key, [])


## the ways it can be worked, in words ("face down or on their back"; "" if any)
static func pose_words(key: String) -> String:
	return " or ".join(poses_for(key).map(func(i: int) -> String: return POSES[i]))


## one of the things they say at a moment, picked at random
static func line(moment: String) -> String:
	var all := lines(moment)
	return all.pick_random() if not all.is_empty() else "..."


## everything they can say at a moment, in the file's order ([] and an error if there's nothing)
static func lines(moment: String) -> Array:
	if _lines.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LINES_FILE))
		if parsed is Dictionary:
			_lines = parsed
		else:
			push_error("GameData: %s is missing or isn't valid JSON" % LINES_FILE)
	var all: Variant = _lines.get(moment, [])
	if not all is Array or (all as Array).is_empty():
		push_error("GameData: %s has no lines for \"%s\"" % [LINES_FILE, moment])
		return []
	return all


## what they say when moving one part pulls at a stuck joint elsewhere: it's not where your hands are,
## and which region it is
static func tug_line(region_name: String) -> String:
	return line("tug_at") % region_name
