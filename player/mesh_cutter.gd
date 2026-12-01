class_name MeshCutter
## Cuts parts out of a skinned mesh: rebuilds it without the triangles that belong to chosen bones.


## remove every triangle mostly skinned to bones for which `cut(bone_name)` is true.
## Returns how many triangles were kept (the mesh is hidden if none).
static func cut_bones(mi: MeshInstance3D, skel: Skeleton3D, cut: Callable) -> int:
	var mesh := mi.mesh
	if mesh == null:
		return 0
	var is_cut := _cut_slots(mi, skel, cut)
	var out := ArrayMesh.new()
	var kept := 0
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var keep := _kept_triangles(arrays, is_cut)
		if keep.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = keep
		var flags: int = mesh.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		out.surface_set_material(out.get_surface_count() - 1, mi.get_active_material(s))
		kept += int(keep.size() / 3.0)
	if kept == 0:
		mi.visible = false
	else:
		mi.mesh = out
	return kept


## which of the mesh's bone slots belong to cut bones (slot -> bool)
static func _cut_slots(mi: MeshInstance3D, skel: Skeleton3D, cut: Callable) -> Dictionary:
	var out := {}
	var slots: int = mi.skin.get_bind_count() if mi.skin else skel.get_bone_count()
	for i in slots:
		var bname := ""
		if mi.skin:
			bname = String(mi.skin.get_bind_name(i))
			if bname == "" and mi.skin.get_bind_bone(i) >= 0:
				bname = skel.get_bone_name(mi.skin.get_bind_bone(i))
		else:
			bname = skel.get_bone_name(i)
		out[i] = cut.call(bname)
	return out


## the index list of triangles whose three corners are each less than half skinned to cut bones
static func _kept_triangles(arrays: Array, is_cut: Dictionary) -> PackedInt32Array:
	var keep := PackedInt32Array()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones = arrays[Mesh.ARRAY_BONES]
	var wts = arrays[Mesh.ARRAY_WEIGHTS]
	if verts.is_empty():
		return keep
	if bones == null or wts == null:                 # not skinned to any bone (a prop, a rigid piece): none of it is cut
		var all = arrays[Mesh.ARRAY_INDEX]
		if all != null:
			return PackedInt32Array(all)
		for v in verts.size():
			keep.append(v)
		return keep
	var per: int = int((bones as PackedInt32Array).size() / float(verts.size()))
	var cut_w := PackedFloat32Array()
	cut_w.resize(verts.size())
	for v in verts.size():
		var sum := 0.0
		for n in per:
			if is_cut.get(bones[v * per + n], false):
				sum += wts[v * per + n]
		cut_w[v] = sum
	var idx = arrays[Mesh.ARRAY_INDEX]
	if idx == null:
		idx = PackedInt32Array(range(verts.size()))
	for t in range(0, (idx as PackedInt32Array).size() - 2, 3):
		if cut_w[idx[t]] < 0.5 and cut_w[idx[t + 1]] < 0.5 and cut_w[idx[t + 2]] < 0.5:
			keep.append(idx[t])
			keep.append(idx[t + 1])
			keep.append(idx[t + 2])
	return keep
