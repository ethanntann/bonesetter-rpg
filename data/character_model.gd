class_name CharacterModel
extends Node3D
## A character from the rigged characters file (assets/characters/rigged_characters.glb: a woman,
## "bodychan", and a man, "bodykun", side by side), made ready for the game when it enters the tree.
##
## The file is a Blender Rigify rig, which the game can't bend as it is: its bones are hundreds of
## control and helper bones, the deforming ones ("DEF-") aren't joined to each other (the arms hang
## off a control bone, not the spine; the legs off another), and its bones stand in a pose rather than
## where the body was bound. So the character is rebuilt on a skeleton of its own:
##   - only the deforming bones, under the usual humanoid names (Hips, LeftUpperArm, LeftIndexProximal...),
##     joined as a body is (BONES, PARENT), so BodyRig needs nothing set
##   - helper bones folded into their main one (a twist bone into its arm, a palm into its hand, the
##     lips and jaw into the head), the skin bound to that bone instead
##   - each bone where the body was bound (its rest: the inverse of its bind), plus a HeadTop bone at the crown
##   - its feet on the ground under the origin, facing +Z
## Its meshes are separate body parts (head, torso, upperarms...), plain white in the file: each is
## coloured by which of SLOTS it belongs to: skin, top or bottom (dress()).

const SOURCE := "res://assets/characters/rigged_characters.glb"
## which character in the file is which body: the start of its rig's name
const BODIES := {"woman": "bodychan", "man": "bodykun"}

## the body's parts (the file's mesh names, after the character's name) by what colours them
const SLOTS := {
	"skin": ["head", "neck", "hands", "fingers", "index_1", "index_2", "index_3", "mid_1", "mid_2", "mid_3",
		"ring_1", "ring_2", "ring_3", "pinky_1", "pinky_2", "pinky_3", "thumb_1", "thumb_2", "forearms", "lowerarms", "feet", "foot"],
	"top": ["torso", "tummy", "bust", "core", "upperarms"],
	"bottom": ["hips", "trunk", "thighs", "thigh", "shins"],
}
## the colours a body starts in (yours, as the bonesetter: a plain brown robe)
const DEFAULT_LOOK := {"skin": Color("#e3b98f"), "top": Color("#6b5a45"), "bottom": Color("#3b3430")}

## each bone's parent (the body's chain: arms off the upper chest, legs off the hips)
const PARENT := {
	"Spine": "Hips", "Chest": "Spine", "UpperChest": "Chest", "Neck": "UpperChest", "Head": "Neck", "HeadTop": "Head",
	"Shoulder": "UpperChest", "UpperArm": "Shoulder", "LowerArm": "UpperArm", "Hand": "LowerArm",
	"UpperLeg": "Hips", "LowerLeg": "UpperLeg", "Foot": "LowerLeg", "Toes": "Foot",
	"Proximal": "Hand", "Intermediate": "Proximal", "Distal": "Intermediate",
}
const FINGERS := {"thumb": "Thumb", "f_index": "Index", "f_middle": "Middle", "f_ring": "Ring", "f_pinky": "Little"}
const SEGMENTS := {"01": "Proximal", "02": "Intermediate", "03": "Distal"}
const LIMB := {"shoulder": "Shoulder", "upper_arm": "UpperArm", "forearm": "LowerArm", "hand": "Hand",
	"thigh": "UpperLeg", "shin": "LowerLeg", "foot": "Foot", "toe": "Toes"}
const TRUNK := {"spine": "Hips", "spine.001": "Spine", "spine.002": "Chest", "spine.003": "UpperChest",
	"spine.004": "Neck", "spine.006": "Head"}

@export_enum("woman", "man") var body := "man"
@export var source: PackedScene = preload(SOURCE)

var rig := BodyRig.new()                 # (the usual names: nothing to set)
var skel: Skeleton3D
var look := DEFAULT_LOOK.duplicate()
var _trunk := Vector2.ZERO               # the trunk's middle (x: how far in front of the spine) and half its depth (y), model units; zero: not measured
var _radius := {}                        # limb bone -> how thick the limb is at its start (model units; limb_radius())
static var _measured := {}               # a body -> [its trunk, its limbs' radii]: measured once (it goes through every vertex)
var _parts := {}                         # part name -> MeshInstance3D


func _ready() -> void:
	if skel == null:
		build(body)


## (re)build the character as this body ("woman" or "man")
func build(which: String) -> void:
	body = which
	if skel != null:
		remove_child(skel)
		skel.free()
	_parts.clear()
	var src := source.instantiate()
	var their: Node = null
	for n in src.find_children(str(BODIES.get(body, "bodykun")) + "-rig*", "", true, false):
		their = n
		break
	var found := their.find_children("*", "Skeleton3D", true, false) if their else []
	if found.is_empty():
		push_error("CharacterModel: no %s in %s" % [body, source.resource_path])
		src.free()
		return
	var old: Skeleton3D = found[0]
	_rebuild(old)
	src.free()
	dress(look)


## colour the body: {"skin": Color, "top": Color, "bottom": Color} (a slot left out keeps its colour)
func dress(colours: Dictionary) -> void:
	for slot in colours:
		look[slot] = colours[slot]
	for part in _parts:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = look[slot_of(part)]
		mat.roughness = 0.85
		(_parts[part] as MeshInstance3D).material_override = null
		var mi: MeshInstance3D = _parts[part]
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, mat)


## the slot a part is coloured by ("skin" if it isn't listed)
static func slot_of(part: String) -> String:
	for slot in SLOTS:
		if part in SLOTS[slot]:
			return slot
	return "skin"


## how thick the limb starting at this bone is where it starts (its radius, in the model's units,
## tapering to half by its end as the patient's body parts do), measured from its skin; -1 if it
## isn't measured (the trunk, hands, feet). A bone's length doesn't say: a thigh is thicker than an arm
func limb_radius(role: String) -> float:
	return float(_radius.get(role, -1.0))


## the trunk, measured from its skin: [how far its middle lies in front of the spine (hips to neck),
## half its depth] in the model's units; [0, 0] if not measured. (A rig's spine runs near the back:
## a body part centred on it would stand out behind them, and they'd lie too high on the table.)
func trunk() -> Vector2:
	return _trunk


## the part meshes, by name ("head", "torso"...)
func parts() -> Dictionary:
	return _parts


## the humanoid bone a Rigify deforming bone becomes ("" : none, not a deforming bone). Helper bones
## become their main bone: twist bones (".001") their limb's, palms the hand, lips and jaw the head
static func bone_for(def: String) -> String:
	if not def.begins_with("DEF-"):
		return ""
	var base := def.trim_prefix("DEF-")
	var side := ""
	var m := RegEx.create_from_string("\\.(L|R)(\\.\\d+)?$").search(base)
	if m:
		side = "Left" if m.get_string(1) == "L" else "Right"
		base = base.substr(0, m.get_start())
	if base.begins_with("lip") or base == "jaw":
		return "Head"
	if base == "breast":
		return "UpperChest"
	if base == "pelvis":
		return "Hips"
	if base == "spine.005":
		return "Neck"
	if TRUNK.has(base):
		return TRUNK[base]
	if side == "":
		return ""
	if base.begins_with("palm"):
		return side + "Hand"
	if LIMB.has(base):
		return side + LIMB[base]
	var bits := base.split(".")
	if bits.size() == 2 and FINGERS.has(bits[0]) and SEGMENTS.has(bits[1]):
		return side + FINGERS[bits[0]] + SEGMENTS[bits[1]]
	return ""


## a bone that is its humanoid bone itself (not a helper folded into it)
static func is_main(def: String) -> bool:
	var base := def.trim_prefix("DEF-")
	return not (base.ends_with(".001") and not base.begins_with("spine")) and not base.begins_with("palm") \
		and not base.begins_with("lip") and base != "jaw" and not base.begins_with("breast") \
		and not base.begins_with("pelvis") and base != "spine.005"


## a humanoid bone's parent
static func parent_of(bone_name: String) -> String:
	var side := ""
	var rest := bone_name
	for s in ["Left", "Right"]:
		if bone_name.begins_with(s):
			side = s
			rest = bone_name.trim_prefix(s)
	if PARENT.has(rest):
		var p: String = PARENT[rest]
		return p if p in ["Hips", "UpperChest"] else side + p
	for f in FINGERS.values():
		if rest.begins_with(f):
			var seg := rest.trim_prefix(f)
			return side + (PARENT[seg] if PARENT[seg] == "Hand" else f + PARENT[seg])
	return "Hips"


static func _plain(n: String) -> String:
	return RegEx.create_from_string("_\\d+$").sub(n, "")


func _rebuild(old: Skeleton3D) -> void:
	var meshes: Array = old.get_children().filter(func(c: Node) -> bool: return c is MeshInstance3D and (c as MeshInstance3D).skin != null)
	var names: Array = old.get_parent().get_children().filter(func(c: Node) -> bool: return c != old and not (c is Skeleton3D))
	# where each humanoid bone was bound: the inverse of its main deforming bone's bind
	var rest := {}
	var bind := {}                                   # humanoid bone -> its main bone's bind, as bound
	var top := -INF
	for mi: MeshInstance3D in meshes:
		var skin := mi.skin
		for k in skin.get_bind_count():
			var def := _plain(_bind_name(skin, k, old))
			var b := bone_for(def)
			if b != "" and is_main(def) and not rest.has(b):
				rest[b] = skin.get_bind_pose(k).affine_inverse().orthonormalized()
				bind[b] = skin.get_bind_pose(k)
		top = maxf(top, mi.mesh.get_aabb().end.y)
	if not rest.has("Hips") or not rest.has("Head"):
		push_error("CharacterModel: the rig has no hips or head")
		return
	var head: Transform3D = rest.Head
	rest["HeadTop"] = Transform3D(head.basis, Vector3(head.origin.x, top, head.origin.z))
	_measure(meshes, old, rest)
	for side in ["Left", "Right"]:                   # (bound with the elbows and wrists a little bent: the game takes the rest pose as straight)
		_straighten(rest, side + "LowerArm", side + "Hand", side + "UpperArm")
		_straighten(rest, side + "Hand", side + "MiddleProximal", side + "LowerArm")
		_straighten(rest, side + "LowerLeg", side + "Foot", side + "UpperLeg")
		_leg_in_line(rest, side)
	# the new skeleton: parents before children
	skel = Skeleton3D.new()
	skel.name = "Skeleton3D"
	var order: Array = []
	var pending: Array = rest.keys()
	while not pending.is_empty():
		var progressed := false
		pending.sort()                                 # (the same bones in the same order whichever body)
		for b: String in pending.duplicate():
			var p := parent_of(b) if b != "Hips" else ""
			if p == "" or p in order or not rest.has(p):
				order.append(b)
				pending.erase(b)
				progressed = true
		if not progressed:
			push_error("CharacterModel: can't join bones %s" % [pending])
			break
	for b: String in order:
		var i := skel.add_bone(b)
		var p := parent_of(b) if b != "Hips" else ""
		var local: Transform3D = rest[b]
		if p != "" and rest.has(p):
			skel.set_bone_parent(i, skel.find_bone(p))
			local = (rest[p] as Transform3D).affine_inverse() * rest[b]
		skel.set_bone_rest(i, local)
		skel.reset_bone_pose(i)
	var hips: Transform3D = rest.Hips
	skel.position = Vector3(-hips.origin.x, 0.0, -hips.origin.z)      # (the body over the origin)
	add_child(skel)
	# its meshes, bound to the new bones
	var prefix := str(BODIES.get(body, "")) + "-"
	for n in meshes.size():
		var mi: MeshInstance3D = meshes[n]
		var skin := Skin.new()
		var old_skin := mi.skin
		for k in old_skin.get_bind_count():
			var def := _plain(_bind_name(old_skin, k, old))
			var b := bone_for(def)
			if b == "" or not rest.has(b):
				b = "Hips"
			skin.add_named_bind(b, bind[b] if not is_main(def) or bone_for(def) == "" else old_skin.get_bind_pose(k))   # (a helper bone's skin goes with its main bone)
		old.remove_child(mi)
		mi.owner = null
		mi.name = _plain(str(names[n].name)).trim_prefix(prefix) if n < names.size() else "part%d" % n
		skel.add_child(mi)
		mi.skin = skin
		mi.skeleton = NodePath("..")
		_parts[str(mi.name)] = mi


## turn the leg on `side` about the hip so it runs straight down in line with the trunk (hips to
## head), seen from the side; how far apart the legs stand is kept. (The hip joints sit in front of
## the spine, and this rig's legs lean back from there: laid flat, the thighs would point up off the
## table and the knees would have to bend to bring the feet down.)
static func _leg_in_line(rest: Dictionary, side: String) -> void:
	var hip := side + "UpperLeg"
	var foot := side + "Foot"
	if not (rest.has(hip) and rest.has(foot) and rest.has("Hips") and rest.has("Head") and rest.has("LeftUpperArm") and rest.has("RightUpperArm")):
		return
	var up: Vector3 = ((rest.Head as Transform3D).origin - (rest.Hips as Transform3D).origin).normalized()
	var across: Vector3 = (rest.LeftUpperArm as Transform3D).origin - (rest.RightUpperArm as Transform3D).origin
	across = (across - up * across.dot(up)).normalized()
	var front := across.cross(up).normalized()
	var pivot: Vector3 = (rest[hip] as Transform3D).origin
	var leg: Vector3 = (rest[foot] as Transform3D).origin - pivot
	var want := leg - front * leg.dot(front)
	var axis := leg.cross(want)
	if axis.length() < 0.000001:
		return
	_turn_from(rest, hip, pivot, Basis(axis.normalized(), leg.angle_to(want)))


## turn `bone` and everything it carries about its own head so that it runs on from `before` in a
## straight line (toward `toward`, the next bone's head), in the rest poses `rest` (bone -> global)
static func _straighten(rest: Dictionary, bone: String, toward: String, before: String) -> void:
	if not (rest.has(bone) and rest.has(toward) and rest.has(before)):
		return
	var pivot: Vector3 = (rest[bone] as Transform3D).origin
	var now: Vector3 = ((rest[toward] as Transform3D).origin - pivot).normalized()
	var want: Vector3 = (pivot - (rest[before] as Transform3D).origin).normalized()
	var axis := now.cross(want)
	if axis.length() < 0.0001:
		return
	_turn_from(rest, bone, pivot, Basis(axis.normalized(), now.angle_to(want)))


## turn `bone` and everything it carries by `turn` about `pivot`, in the rest poses `rest`
static func _turn_from(rest: Dictionary, bone: String, pivot: Vector3, turn: Basis) -> void:
	for b: String in rest:
		var up := b
		while up != "" and up != bone:
			up = parent_of(up) if up != "Hips" else ""
		if up == bone:
			var t: Transform3D = rest[b]
			rest[b] = Transform3D(turn * t.basis, pivot + turn * (t.origin - pivot))


## measure each limb's thickness (_radius) from the skin that moves with it: how far its vertices
## lie from the bone, along the middle of it (the ends are joints, where the skin is shared)
func _measure(meshes: Array, old: Skeleton3D, bound: Dictionary) -> void:
	var key := source.resource_path + body
	if not _measured.has(key):
		_measure_skin(meshes, old, bound)
		_measured[key] = [_trunk, _radius.duplicate()]
	_trunk = _measured[key][0]
	_radius = (_measured[key][1] as Dictionary).duplicate()


func _measure_skin(meshes: Array, old: Skeleton3D, bound: Dictionary) -> void:
	const LIMBS := {"UpperArm": "LowerArm", "LowerArm": "Hand", "UpperLeg": "LowerLeg", "LowerLeg": "Foot"}
	var found := {}                                  # bone -> [radius, as if at the start]
	for mi: MeshInstance3D in meshes:
		var names: Array[String] = []
		for k in mi.skin.get_bind_count():
			names.append(bone_for(_plain(_bind_name(mi.skin, k, old))))
		for sf in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(sf)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			if verts.is_empty() or bones.is_empty():
				continue
			var per := bones.size() / verts.size()
			for v in verts.size():
				var best := 0
				for k in per:
					if weights[v * per + k] > weights[v * per + best]:
						best = k
				var bi := bones[v * per + best]
				var b: String = names[bi] if bi < names.size() else ""
				var side := "Left" if b.begins_with("Left") else "Right"
				var role := b.trim_prefix(side)
				if not LIMBS.has(role) or not bound.has(side + LIMBS[role]):
					continue
				var a: Vector3 = (bound[b] as Transform3D).origin
				var e: Vector3 = (bound[side + LIMBS[role]] as Transform3D).origin
				var t := (verts[v] - a).dot(e - a) / maxf((e - a).length_squared(), 0.000001)
				if t < 0.15 or t > 0.85:
					continue
				var off := verts[v] - a.lerp(e, t)
				if not found.has(b):
					found[b] = []
				(found[b] as Array).append(off.length() / (1.0 - 0.5 * t))
	# the trunk: how far its skin lies behind and in front of the spine (hips to neck), at the pelvis and the chest
	var up: Vector3 = ((bound.Head as Transform3D).origin - (bound.Hips as Transform3D).origin).normalized()
	var across: Vector3 = (bound.LeftUpperArm as Transform3D).origin - (bound.RightUpperArm as Transform3D).origin
	across = (across - up * across.dot(up)).normalized()
	var front := across.cross(up).normalized()
	var h0: Vector3 = (bound.Hips as Transform3D).origin
	var h1: Vector3 = (bound.Neck as Transform3D).origin
	var depth := {"Hips": [], "Spine": [], "Chest": [], "UpperChest": []}
	for mi: MeshInstance3D in meshes:
		var names: Array[String] = []
		for k in mi.skin.get_bind_count():
			names.append(bone_for(_plain(_bind_name(mi.skin, k, old))))
		var arr := mi.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / maxi(verts.size(), 1)
		for v in verts.size():
			var best := 0
			for k in per:
				if weights[v * per + k] > weights[v * per + best]:
					best = k
			var b: String = names[bones[v * per + best]]
			if depth.has(b):
				var t := (verts[v] - h0).dot(h1 - h0) / (h1 - h0).length_squared()
				var off := verts[v] - h0.lerp(h1, t)
				if absf(off.dot(across)) < 0.06:
					(depth[b] as Array).append(off.dot(front))
	var back := 0.0
	var fronts: Array = []
	for b in ["Hips", "Spine", "Chest"]:            # (the upper chest's few vertices are mostly the shoulders)
		var d: Array = depth[b]
		if d.size() < 20:
			continue
		d.sort()
		back = minf(back, d[int(d.size() * 0.03)])  # (what they lie on: the furthest back, a stray vertex aside)
		fronts.append(d[int(d.size() * 0.97)])
	_trunk = Vector2.ZERO
	if not fronts.is_empty():
		fronts.sort()
		var ahead: float = fronts[fronts.size() / 2]
		_trunk = Vector2((ahead + back) * 0.5, (ahead - back) * 0.5)
	_radius.clear()
	for b in found:
		var all: Array = found[b]
		all.sort()
		_radius[b] = all[int(all.size() * 0.5)]          # (the middle one: a crease or a cuff doesn't sway it)


static func _bind_name(skin: Skin, k: int, skel: Skeleton3D) -> String:
	var n := str(skin.get_bind_name(k))
	if n == "" and skin.get_bind_bone(k) >= 0:
		n = skel.get_bone_name(skin.get_bind_bone(k))
	return n
