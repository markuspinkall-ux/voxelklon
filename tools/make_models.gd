extends SceneTree
## Erzeugt die selbst gebauten Modelle als GLB (alles, was nicht von Sketchfab kommt).
## Aufruf: godot --headless --path . -s tools/make_models.gd
## Mit "-- name1 name2" werden nur einzelne Modelle neu geschrieben.
## Achtung: überschreibt vorhandene Dateien in models/.

var rng := RandomNumberGenerator.new()
var mats := {}

class Builder:
	var st := {}
	var tool: SceneTree
	var node := Node3D.new()

	func _init(t: SceneTree) -> void:
		tool = t

	func tri(a: Vector3, b: Vector3, c: Vector3, mid: Vector3, col: Color, mat: String) -> void:
		var n := (a - c).cross(a - b)
		if n.length_squared() < 1e-12:
			return
		if n.dot((a + b + c) / 3.0 - mid) < 0.0:
			var t := b
			b = c
			c = t
		if not st.has(mat):
			var s := SurfaceTool.new()
			s.begin(Mesh.PRIMITIVE_TRIANGLES)
			s.set_smooth_group(-1)
			s.set_material(tool.material(mat))
			st[mat] = s
		for p in [a, b, c]:
			st[mat].set_color(col.srgb_to_linear())
			st[mat].add_vertex(p)

	## Konvexer Körper aus übereinanderliegenden Ringen.
	func rings(list: Array, col: Color, mat: String, xf: Transform3D) -> void:
		var mid := Vector3.ZERO
		var cnt := 0
		var r: Array = []
		for ring in list:
			var q: Array = []
			for p in ring:
				var v: Vector3 = xf * p
				q.append(v)
				mid += v
				cnt += 1
			r.append(q)
		mid /= cnt
		var n: int = r[0].size()
		for i in r.size() - 1:
			for k in n:
				var k2 := (k + 1) % n
				tri(r[i][k], r[i][k2], r[i + 1][k], mid, col, mat)
				tri(r[i][k2], r[i + 1][k2], r[i + 1][k], mid, col, mat)
		for e in [r[0], r[-1]]:
			for k in range(1, n - 1):
				tri(e[0], e[k], e[k + 1], mid, col, mat)

	func xform(pos: Vector3, rot: Vector3) -> Transform3D:
		return Transform3D(Basis.from_euler(rot * PI / 180.0), pos)

	func box(pos: Vector3, size: Vector3, col: Color, mat := "matt", rot := Vector3.ZERO, jit := 0.0) -> void:
		var h := size / 2.0
		var out: Array = []
		for y in [-h.y, h.y]:
			var ring: Array = []
			for c in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var j := Vector3(tool.rng.randf_range(-jit, jit), tool.rng.randf_range(-jit, jit), tool.rng.randf_range(-jit, jit))
				ring.append(Vector3(c[0] * h.x, y, c[1] * h.z) + j)
			out.append(ring)
		rings(out, col, mat, xform(pos, rot))

	## Zylinder oder Kegel, pos ist die Mitte.
	func cyl(pos: Vector3, r0: float, r1: float, h: float, col: Color, mat := "matt", rot := Vector3.ZERO, sides := 8, jit := 0.0) -> void:
		var out: Array = []
		for e in [[-h / 2, r0], [h / 2, r1]]:
			var ring: Array = []
			for i in sides:
				var a := TAU * i / sides
				var rr: float = e[1] * (1.0 + tool.rng.randf_range(-jit, jit))
				ring.append(Vector3(cos(a) * rr, e[0], sin(a) * rr))
			out.append(ring)
		rings(out, col, mat, xform(pos, rot))

	func ball(pos: Vector3, r: Vector3, col: Color, mat := "matt", jit := 0.0, sides := 9, rows := 5, rot := Vector3.ZERO) -> void:
		var out: Array = []
		for j in rows + 1:
			var b := -PI / 2 + PI * j / rows
			var rad: float = max(cos(b), 0.12)
			var ring: Array = []
			for i in sides:
				var a := TAU * (i + 0.5 * (j % 2)) / sides
				var f: float = 1.0 + tool.rng.randf_range(-jit, jit)
				ring.append(Vector3(cos(a) * rad * r.x, sin(b) * r.y, sin(a) * rad * r.z) * f)
			out.append(ring)
		rings(out, col, mat, xform(pos, rot))

	func mesh_node(n: String, pivot := Vector3.ZERO) -> MeshInstance3D:
		var m := ArrayMesh.new()
		for k in st:
			st[k].generate_normals()
			m = st[k].commit(m)
		st.clear()
		var mi := MeshInstance3D.new()
		mi.name = n
		mi.mesh = m
		mi.position = pivot
		node.add_child(mi)
		return mi

func material(n: String) -> StandardMaterial3D:
	if mats.has(n):
		return mats[n]
	var m := StandardMaterial3D.new()
	m.resource_name = n
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.92
	match n:
		"metal":
			m.metallic = 0.55
			m.roughness = 0.45
		"skin":
			m.roughness = 0.4
		"glow_green":
			m.emission_enabled = true
			m.emission = Color(0.3, 1.0, 0.45)
			m.emission_energy_multiplier = 1.0
		"glow_warm":
			m.emission_enabled = true
			m.emission = Color(1.0, 0.72, 0.32)
			m.emission_energy_multiplier = 1.0
		"glow_red":
			m.emission_enabled = true
			m.emission = Color(1.0, 0.18, 0.12)
			m.emission_energy_multiplier = 1.0
	mats[n] = m
	return m

func vary(c: Color, a := 0.08) -> Color:
	var f := 1.0 + rng.randf_range(-a, a)
	return Color(c.r * f, c.g * f, c.b * f)

func _init() -> void:
	var only := OS.get_cmdline_user_args()
	for f in ["log", "spear", "stone", "flint", "leaf", "blueprint", "bamboo_pole", "spring"]:
		if not only.is_empty() and not f in only:
			continue
		rng.seed = hash(f)
		var b := Builder.new(self)
		call("m_" + f, b)
		if not b.st.is_empty():
			b.mesh_node(f)
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		doc.append_from_scene(b.node, state)
		doc.write_to_filesystem(state, "res://models/%s.glb" % f)
		b.node.free()
		print(f)
	quit()

const WOOD := Color(0.42, 0.29, 0.18)
const FIBRE := Color(0.72, 0.6, 0.36)

func m_log(b: Builder) -> void:
	b.cyl(Vector3(0, 0.09, 0), 0.09, 0.08, 0.8, WOOD, "matt", Vector3(0, 0, 90), 9, 0.06)
	for s in [-1, 1]:
		b.cyl(Vector3(0.402 * s, 0.09, 0), 0.07, 0.07, 0.01, Color(0.75, 0.6, 0.4), "matt", Vector3(0, 0, 90), 9, 0.04)
	b.cyl(Vector3(0.1, 0.17, 0.02), 0.025, 0.015, 0.1, WOOD, "matt", Vector3(10, 0, 20), 6)

## Bambusstange mit Knoten, von y0 bis y1
func cane(b: Builder, r: float, y0: float, y1: float) -> void:
	var y := y0
	while y < y1 - 0.02:
		var l := minf(0.24, y1 - y)
		b.cyl(Vector3(0, y + l / 2, 0), r, r * 0.97, l, vary(Color(0.78, 0.68, 0.27), 0.1), "matt", Vector3.ZERO, 10)
		b.cyl(Vector3(0, y + l - 0.008, 0), r * 1.13, r * 1.13, 0.014, Color(0.55, 0.45, 0.16), "matt", Vector3.ZERO, 10)
		y += l

func lash(b: Builder, y: float, r: float, n: int) -> void:
	for i in n:
		b.cyl(Vector3(0, y + i * 0.016, 0), r, r, 0.014, vary(FIBRE, 0.12), "matt", Vector3(rng.randf_range(-7, 7), 0, rng.randf_range(-7, 7)), 10)

func m_spear(b: Builder) -> void:   # Spitze oben, Ursprung am unteren Ende
	cane(b, 0.021, 0.0, 1.72)
	lash(b, 1.62, 0.03, 7)
	var c := Color(0.33, 0.34, 0.36)
	b.rings([[Vector3(-0.02, 1.68, 0), Vector3(0, 1.68, 0.012), Vector3(0.02, 1.68, 0), Vector3(0, 1.68, -0.012)],
		[Vector3(-0.05, 1.8, 0), Vector3(0, 1.8, 0.018), Vector3(0.045, 1.79, 0), Vector3(0, 1.8, -0.018)],
		[Vector3(-0.003, 2.02, 0), Vector3(0, 2.02, 0.003), Vector3(0.003, 2.02, 0), Vector3(0, 2.02, -0.003)]], c, "matt", Transform3D.IDENTITY)

func m_stone(b: Builder) -> void:
	b.ball(Vector3(0, 0.1, 0), Vector3(0.17, 0.11, 0.14), Color(0.5, 0.49, 0.46), "matt", 0.13, 9, 5)

func m_flint(b: Builder) -> void:
	b.ball(Vector3(0, 0.05, 0), Vector3(0.11, 0.045, 0.06), Color(0.17, 0.17, 0.2), "metal", 0.25, 7, 4)
	b.ball(Vector3(0.05, 0.05, 0.01), Vector3(0.05, 0.035, 0.05), Color(0.62, 0.58, 0.5), "matt", 0.2, 6, 3)

func m_leaf(b: Builder) -> void:
	var g := Color(0.3, 0.5, 0.16)
	b.cyl(Vector3(0, 0.03, 0.28), 0.014, 0.01, 0.4, Color(0.55, 0.5, 0.22), "matt", Vector3(90, 0, 0), 6)
	for i in 11:
		var a := lerpf(-78, 78, i / 10.0)
		var d := Vector3(0, 0, -1).rotated(Vector3.UP, deg_to_rad(a))
		b.box(Vector3(0, 0.03, 0.08) + d * 0.22 + Vector3.UP * (0.04 - absf(a) * 0.0005), Vector3(0.035, 0.006, 0.44), vary(g, 0.2), "matt", Vector3(6, a, 0))

func m_blueprint(b: Builder) -> void:   # Pergament im Hochformat, Blick auf +Z
	var paper := Color(0.86, 0.76, 0.55)
	for i in 6:
		b.box(Vector3(0, 0.035 + i * 0.07, -absf(i - 2.5) * 0.004), Vector3(0.52, 0.074, 0.004), vary(paper, 0.03), "matt", Vector3((i - 2.5) * 2.2, 0, 0))
	for s in [0.0, 0.42]:
		b.cyl(Vector3(0, s, -0.005), 0.017, 0.017, 0.56, paper.darkened(0.12), "matt", Vector3(0, 0, 90), 10)
	var ink := Color(0.16, 0.2, 0.36)
	var line := func(x0: float, y0: float, x1: float, y1: float) -> void:
		var d := Vector2(x1 - x0, y1 - y0)
		b.box(Vector3((x0 + x1) / 2, (y0 + y1) / 2, 0.006), Vector3(d.length(), 0.005, 0.004), ink, "matt", Vector3(0, 0, rad_to_deg(d.angle())))
	for l in [[-0.17, 0.13, -0.13, 0.07], [-0.13, 0.07, 0.11, 0.07], [0.11, 0.07, 0.17, 0.14], [-0.17, 0.13, 0.17, 0.14], [0.17, 0.14, 0.23, 0.17],   # Rumpf
			[-0.01, 0.135, -0.01, 0.38], [-0.1, 0.34, 0.08, 0.34], [-0.13, 0.18, 0.11, 0.18], [-0.1, 0.34, -0.13, 0.18], [0.08, 0.34, 0.11, 0.18],
			[-0.21, 0.045, 0.21, 0.045], [-0.21, 0.035, -0.21, 0.055], [0.21, 0.035, 0.21, 0.055]]:
		line.call(l[0], l[1], l[2], l[3])

func m_bamboo_pole(b: Builder) -> void:
	cane(b, 0.035, 0.0, 1.2)

func m_spring(b: Builder) -> void:   # Quelle: Steinkranz, das Wasser legt das Spiel hinein
	for i in 15:
		var a := TAU * i / 15 + rng.randf() * 0.1
		b.ball(Vector3(cos(a) * 1.25, 0.12, sin(a) * 1.25), Vector3(0.34, rng.randf_range(0.2, 0.36), 0.3), vary(Color(0.47, 0.46, 0.42), 0.1), "matt", 0.12, 8, 5, Vector3(0, rng.randf() * 360, 0))
	for i in 7:
		b.ball(Vector3(-0.9 + rng.randf() * 0.5, 0.3 + i * 0.1, -0.95 + rng.randf() * 0.5), Vector3(0.42, 0.28, 0.36) * (1.0 - i * 0.07), vary(Color(0.44, 0.44, 0.41), 0.1), "matt", 0.14, 8, 5)
