class_name Coarse
extends RefCounted
## Einfachere Fassungen eines Netzes aus den Stufen, die die Engine beim Einlesen berechnet hat. Selbst wählt sie bei Schwärmen und
## Riffen zu fein, weil sie alles in einem MultiMesh wie ein einziges nahes Ding behandelt.

## Die gröbste Stufe, die noch wenigstens so viele Dreiecke hat. Kantige Netze haben keine Stufen, bei ihnen rasten die Ecken ein.
static func of(mesh: Mesh, least: int) -> Mesh:
	var out := ArrayMesh.new()
	var whole := 0
	for i in mesh.get_surface_count():
		whole += mesh.surface_get_array_index_len(i) / 3
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var share := least * idx.size() / 3.0 / whole
		var wide := 2 if arrays[Mesh.ARRAY_VERTEX].size() <= 65536 else 4
		var pick := PackedByteArray()
		for l in RenderingServer.mesh_get_surface(mesh.get_rid(), i).get("lods", []):
			var many: int = l.index_data.size() / wide
			if many / 3.0 >= share and many < (pick.size() / wide if not pick.is_empty() else idx.size()):
				pick = l.index_data
		if pick.is_empty() and idx.size() / 3.0 > share * 1.6 and arrays[Mesh.ARRAY_TEX_UV] != null:
			arrays = _snap(arrays, int(share))
		elif not pick.is_empty():
			# Nur die Ecken behalten, die noch vorkommen
			var old := {}
			idx = PackedInt32Array()
			for k in pick.size() / wide:
				var v := pick.decode_u16(k * 2) if wide == 2 else pick.decode_u32(k * 4)
				if not old.has(v):
					old[v] = old.size()
				idx.append(old[v])
			var many: int = arrays[Mesh.ARRAY_VERTEX].size()
			for a in arrays.size():
				if a != Mesh.ARRAY_INDEX and arrays[a] != null:
					var step: int = arrays[a].size() / many
					var kept = arrays[a].slice(0, 0)
					kept.resize(old.size() * step)
					for v in old:
						for s in step:
							kept[old[v] * step + s] = arrays[a][v * step + s]
					arrays[a] = kept
			arrays[Mesh.ARRAY_INDEX] = idx
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, mesh.surface_get_material(i))
	return out

## Ecken, die nah beieinander liegen, fallen zusammen, und Dreiecke, die dabei verschwinden, bleiben weg
static func _snap(arrays: Array, want: int) -> Array:
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var box := AABB(at[0], Vector3.ZERO)
	for p in at:
		box = box.expand(p)
	var tris := PackedInt32Array()
	var spot := PackedVector3Array()
	spot.resize(at.size())
	var grid := box.size.length() / sqrt(want) * 0.8
	for turn in 4:
		var first := {}
		for i in at.size():
			var c := Vector3i((at[i] / grid).round())
			if not first.has(c):
				first[c] = at[i]
			spot[i] = first[c]
		tris.clear()
		for i in range(0, idx.size(), 3):
			var a := spot[idx[i]]
			var b := spot[idx[i + 1]]
			var c := spot[idx[i + 2]]
			if a != b and b != c and a != c:
				tris.append_array([idx[i], idx[i + 1], idx[i + 2]])
		if tris.size() / 3 < want * 1.4:
			break
		grid *= 1.35
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in tris:
		st.set_uv(uv[i])
		st.add_vertex(spot[i])
	st.generate_normals()
	st.index()
	if arrays[Mesh.ARRAY_TANGENT] != null:
		st.generate_tangents()
	return st.commit_to_arrays()

static func count(mesh: Mesh) -> int:
	var n := 0
	for i in mesh.get_surface_count():
		n += mesh.surface_get_array_index_len(i) / 3
	return n
