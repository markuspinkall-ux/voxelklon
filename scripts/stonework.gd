class_name Stonework
## Steinwand als Verstärkung einer Holzwand. Das Relief der Steine steckt im Netz, die 4K-Textur liegt passend darauf.
## Muster und Netz wiederholen sich mit der Rasterweite, deshalb gehen benachbarte Wände ohne Naht ineinander über.

const SIDE := 1.6        # etwas breiter als das Raster, damit die Hausecken schliessen
const BACK := 0.08       # verschwindet in der Holzwand
const FRONT := 0.13
const RELIEF := 0.2
const STEP := 0.075
const CLAY := 0.115       # Lehm liegt dünner und fast glatt auf
const CLAY_RELIEF := 0.045

static var meshes := {}
static var mats := {}

static func _lines(marks: Array) -> Array:
	var out := [marks[0]]
	for i in range(1, marks.size()):
		var n := ceili((marks[i] - marks[i - 1]) / STEP)
		for k in range(1, n + 1):
			out.append(lerpf(marks[i - 1], marks[i], float(k) / n))
	return out

## Oberfläche: "stone" oder "clay"
static func material(look: String) -> StandardMaterial3D:
	if not mats.has(look):
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = load("res://textures/%s.jpg" % look)
		mat.albedo_color = Color(0.9, 0.88, 0.85) if look == "stone" else Color(1.0, 0.86, 0.7)
		mat.normal_enabled = true
		mat.normal_texture = load("res://textures/%s_n.jpg" % look)
		mat.roughness = 0.95
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		mats[look] = mat
	return mats[look]

## hole: Öffnung für Tür oder Fenster, ohne Fläche bei einer geschlossenen Wand
static func mesh(hole: Rect2, top := Catalog.WALL_H, look := "stone") -> ArrayMesh:
	var key := [hole, top, look]
	if meshes.has(key):
		return meshes[key]
	var relief: Image = load("res://textures/%s_h.png" % look).get_image()
	var deep := func(x: float, y: float) -> float:
		var u := fposmod(x / Catalog.CELL, 1.0) * relief.get_width()
		var v := fposmod(-y / Catalog.WALL_H, 1.0) * relief.get_height()
		var h := relief.get_pixel(int(u) % relief.get_width(), int(v) % relief.get_height()).r
		return FRONT + RELIEF * smoothstep(0.35, 0.95, h) if look == "stone" else CLAY + CLAY_RELIEF * h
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
	st.set_material(material(look))
	meshes[key] = st.commit()
	return meshes[key]

static func model(hole: Rect2, top := Catalog.WALL_H, look := "stone") -> Node3D:
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(hole, top, look)
	n.add_child(mi)
	return n

## Lehm nach Bauteil: Putz auf einer Seite, freistehende Wand mit zwei Seiten oder Dreieck für den Giebel
static func clay(d: Dictionary) -> Node3D:
	if not d.has("solid"):
		return model(d.hole, Catalog.WALL_H, "clay")
	var n := Node3D.new()
	if d.has("hole"):
		for k in 2:
			var side := model(d.hole, Catalog.WALL_H, "clay")
			side.rotation.y = k * PI
			n.add_child(side)
		return n
	var mi := MeshInstance3D.new()
	mi.mesh = _wedge(d.solid)
	n.add_child(mi)
	return n

## Dreieckiges Feld wie der Giebel aus Holz, half: halbe Dicke
static func _wedge(half: float) -> ArrayMesh:
	var key := ["wedge", half]
	if meshes.has(key):
		return meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p := [Vector2(-1.5, 0), Vector2(-1.5, 2.1), Vector2(1.5, 0)]
	for s in [1.0, -1.0]:
		for i in ([0, 1, 2] if s > 0.0 else [0, 2, 1]):
			st.set_normal(Vector3(0, 0, s))
			st.set_uv(Vector2(p[i].x * s, -p[i].y) / Catalog.CELL)
			st.add_vertex(Vector3(p[i].x, p[i].y, half * s))
	for i in 3:
		var a: Vector2 = p[i]
		var b: Vector2 = p[(i + 1) % 3]
		var out := Vector2(a.y - b.y, b.x - a.x).normalized()
		var long := a.distance_to(b)
		for c in [[a, 1, 0.0], [a, -1, 0.0], [b, -1, long], [a, 1, 0.0], [b, -1, long], [b, 1, long]]:
			st.set_normal(Vector3(out.x, out.y, 0))
			st.set_uv(Vector2(c[2], half * c[1]) / Catalog.CELL)
			st.add_vertex(Vector3(c[0].x, c[0].y, half * c[1]))
	st.generate_tangents()
	st.set_material(material("clay"))
	meshes[key] = st.commit()
	return meshes[key]
