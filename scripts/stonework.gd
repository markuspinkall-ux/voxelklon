class_name Stonework
## Steinwand als Verstärkung einer Holzwand. Das Relief der Steine steckt im Netz, die 4K-Textur liegt passend darauf.
## Muster und Netz wiederholen sich mit der Rasterweite, deshalb gehen benachbarte Wände ohne Naht ineinander über.

const SIDE := 1.6        # etwas breiter als das Raster, damit die Hausecken schliessen
const BACK := 0.08       # verschwindet in der Holzwand
const FRONT := 0.13
const RELIEF := 0.2
const STEP := 0.075

static var meshes := {}
static var mat: StandardMaterial3D

static func _lines(marks: Array) -> Array:
	var out := [marks[0]]
	for i in range(1, marks.size()):
		var n := ceili((marks[i] - marks[i - 1]) / STEP)
		for k in range(1, n + 1):
			out.append(lerpf(marks[i - 1], marks[i], float(k) / n))
	return out

## hole: Öffnung für Tür oder Fenster, ohne Fläche bei einer geschlossenen Wand
static func mesh(hole: Rect2, top := Catalog.WALL_H) -> ArrayMesh:
	var key := [hole, top]
	if meshes.has(key):
		return meshes[key]
	var relief: Image = load("res://textures/stone_h.png").get_image()
	var deep := func(x: float, y: float) -> float:
		var u := fposmod(x / Catalog.CELL, 1.0) * relief.get_width()
		var v := fposmod(-y / Catalog.WALL_H, 1.0) * relief.get_height()
		return FRONT + RELIEF * smoothstep(0.35, 0.95, relief.get_pixel(int(u) % relief.get_width(), int(v) % relief.get_height()).r)
	var xs := _lines([-SIDE, hole.position.x, hole.end.x, SIDE] if hole.has_area() else [-SIDE, SIDE])
	var ys := _lines([0.0, top] if not hole.has_area() or hole.end.y == top else ([0.0, hole.end.y, top] if hole.position.y <= 0.0 else [0.0, hole.position.y, hole.end.y, top]))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := xs.size()
	for y in ys:
		for x in xs:
			st.set_uv(Vector2(x / Catalog.CELL, -y / Catalog.WALL_H))
			st.add_vertex(Vector3(x, y, deep.call(x, y)))
	var solid := func(i: int, k: int) -> bool:
		if i < 0 or k < 0 or i >= w - 1 or k >= ys.size() - 1:
			return false
		return not hole.has_area() or not hole.has_point(Vector2((xs[i] + xs[i + 1]) / 2.0, (ys[k] + ys[k + 1]) / 2.0))
	for k in ys.size() - 1:
		for i in w - 1:
			if solid.call(i, k):
				var a := k * w + i
				for n in [a, a + w, a + 1, a + 1, a + w, a + w + 1]:
					st.add_index(n)
	# Laibung: am Rand und in der Öffnung bis zur Holzwand zurück
	var count := w * ys.size()
	for k in ys.size() - 1:
		for i in w - 1:
			if not solid.call(i, k):
				continue
			var p := [Vector2(xs[i], ys[k]), Vector2(xs[i], ys[k + 1]), Vector2(xs[i + 1], ys[k + 1]), Vector2(xs[i + 1], ys[k])]
			for e in [[0, 1, -1, 0], [1, 2, 0, 1], [2, 3, 1, 0], [3, 0, 0, -1]]:
				if solid.call(i + e[2], k + e[3]):
					continue
				for c in [[e[0], false], [e[1], false], [e[1], true], [e[0], true]]:
					var q: Vector2 = p[c[0]]
					var z: float = BACK if c[1] else deep.call(q.x, q.y)
					var side: Vector2 = Vector2(q.x, -q.y) + Vector2(e[2], -e[3]) * (deep.call(q.x, q.y) - z)
					st.set_uv(Vector2(side.x / Catalog.CELL, side.y / Catalog.WALL_H))
					st.add_vertex(Vector3(q.x, q.y, z))
				for n in [0, 2, 1, 0, 3, 2]:
					st.add_index(count + n)
				count += 4
	st.generate_normals()
	st.generate_tangents()
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.albedo_texture = load("res://textures/stone.jpg")
		mat.albedo_color = Color(0.9, 0.88, 0.85)
		mat.normal_enabled = true
		mat.normal_texture = load("res://textures/stone_n.jpg")
		mat.roughness = 0.95
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	st.set_material(mat)
	meshes[key] = st.commit()
	return meshes[key]

static func model(hole: Rect2, top := Catalog.WALL_H) -> Node3D:
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(hole, top)
	n.add_child(mi)
	return n
