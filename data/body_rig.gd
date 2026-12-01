class_name BodyRig
extends Resource
## Which bone of a character model plays which part. The game never names a model's bones itself:
## the patient, the x-ray and your own first-person body all ask a BodyRig for a part by its role
## ("LeftUpperArm", "HeadTop") and get that model's bone back, or -1 if it has none.
##
## To use a different character model: give the Patient (and FpBody, if your body is a different
## model) a BodyRig. A model imported with Godot's humanoid bone map, or with common names (Mixamo,
## with or without a "mixamorig:" prefix), needs nothing set here. For any other rig, fill in
## `names`: role -> that rig's bone name.
##
## Roles: Hips, Spine, Chest, UpperChest, Neck, Head, and for Left and Right: Shoulder, UpperArm,
## LowerArm, Hand, UpperLeg, LowerLeg, Foot. Three more mark where a part ends, and are optional (a
## model without them has the point worked out from its proportions): HeadTop (the crown),
## LeftFingers / RightFingers (the knuckles), LeftToes / RightToes.
## Needed for the patient to work at all: Hips, Neck, Head and both UpperArms.

## role -> this model's bone name, for roles its bones aren't found by the names below
@export var names := {}
## bones whose name contains any of these are cut from your first-person body (they'd sit around your eyes)
@export var head_cut := PackedStringArray(["Head", "Eye", "Jaw"])
## which way the palms face in the model's rest pose, in the skeleton's own space (a T-pose: down)
@export var palm_rest := Vector3.DOWN

const REQUIRED := ["Hips", "Neck", "Head", "LeftUpperArm", "RightUpperArm"]
## other names a role's bone commonly goes by, tried in order after the role's own name
const ALSO := {
	"Spine": ["Spine1", "spine_01"],
	"Chest": ["Spine1", "Spine2", "spine_02"],
	"UpperChest": ["Spine2", "Spine3", "spine_03"],
	"HeadTop": ["HeadTop_End", "Head_End", "HeadEnd", "head_end"],
	"LeftShoulder": ["LeftCollar", "clavicle_l"], "RightShoulder": ["RightCollar", "clavicle_r"],
	"LeftUpperArm": ["LeftArm", "upperarm_l"], "RightUpperArm": ["RightArm", "upperarm_r"],
	"LeftLowerArm": ["LeftForeArm", "lowerarm_l"], "RightLowerArm": ["RightForeArm", "lowerarm_r"],
	"LeftHand": ["hand_l"], "RightHand": ["hand_r"],
	"LeftFingers": ["LeftHandIndex1", "LeftIndexProximal", "LeftHandMiddle1", "LeftMiddleProximal", "index_01_l"],
	"RightFingers": ["RightHandIndex1", "RightIndexProximal", "RightHandMiddle1", "RightMiddleProximal", "index_01_r"],
	"LeftUpperLeg": ["LeftUpLeg", "thigh_l"], "RightUpperLeg": ["RightUpLeg", "thigh_r"],
	"LeftLowerLeg": ["LeftLeg", "calf_l"], "RightLowerLeg": ["RightLeg", "calf_r"],
	"LeftFoot": ["foot_l"], "RightFoot": ["foot_r"],
	"LeftToes": ["LeftToeBase", "ball_l"], "RightToes": ["RightToeBase", "ball_r"],
}


## the bone playing `role` in this skeleton (-1 if it has none)
func bone(skel: Skeleton3D, role: String) -> int:
	if names.has(role):
		return skel.find_bone(str(names[role]))
	for candidate: String in [role] + ALSO.get(role, []):
		var b := skel.find_bone(candidate)
		if b < 0:
			b = _find_after_prefix(skel, candidate)
		if b >= 0:
			return b
	return -1


## the roles in REQUIRED this skeleton has no bone for
func missing(skel: Skeleton3D) -> Array:
	return REQUIRED.filter(func(role: String) -> bool: return bone(skel, role) < 0)


## a bone named `wanted` behind a namespace prefix ("mixamorig:Hips", "Armature_Hips")
static func _find_after_prefix(skel: Skeleton3D, wanted: String) -> int:
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i)
		if n.ends_with(":" + wanted) or n.ends_with("_" + wanted):
			return i
	return -1
