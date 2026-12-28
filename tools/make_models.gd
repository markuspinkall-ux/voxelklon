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
	var smooth := -1   # Glättungsgruppe, -1: kantig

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
		st[mat].set_smooth_group(smooth)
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
	for f in ["log", "spear", "stone", "flint", "leaf", "bamboo_pole", "powder", "ball", "mussel", "mussel_open", "shovel", "earth", "clay", "paper", "cartridge"]:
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

func m_powder(b: Builder) -> void:   # Beutel aus Leinen, oben zugebunden, etwas Pulver davor
	var bag := Color(0.42, 0.31, 0.18)
	b.ball(Vector3(0, 0.12, 0), Vector3(0.15, 0.125, 0.14), bag, "matt", 0.02, 12, 8)
	b.cyl(Vector3(0, 0.25, 0), 0.055, 0.045, 0.05, bag, "matt", Vector3.ZERO, 10)
	b.cyl(Vector3(0, 0.3, 0), 0.05, 0.09, 0.06, bag * 1.15, "matt", Vector3.ZERO, 10, 0.012)
	b.cyl(Vector3(0, 0.26, 0), 0.062, 0.062, 0.025, Color(0.62, 0.5, 0.3), "matt", Vector3.ZERO, 10)
	b.ball(Vector3(0.12, 0.012, 0.13), Vector3(0.09, 0.03, 0.07), Color(0.05, 0.05, 0.055), "matt", 0.008, 10, 5)

func m_ball(b: Builder) -> void:
	b.ball(Vector3(0, 0.11, 0), Vector3(0.11, 0.11, 0.11), Color(0.1, 0.1, 0.11), "matt", 0.0, 18, 12)

func m_paper(b: Builder) -> void:   # ein paar Bogen aus Palmblattfasern
	for i in 4:
		b.box(Vector3(0, 0.008 + i * 0.008, 0), Vector3(0.26, 0.005, 0.34), vary(Color(0.8, 0.71, 0.52), 0.07), "matt", Vector3(0, i * 7.0 - 9.0, 0), 0.006)

func m_cartridge(b: Builder) -> void:   # Papierpatrone: gerollte Hülse mit Pulver, hinten zugedreht. Die Kugel setzt Catalog.item_model vorn hinein
	var paper := Color(0.84, 0.76, 0.58)
	var twine := Color(0.5, 0.36, 0.2)
	b.smooth = 2
	b.cyl(Vector3(0, 0.155, 0), 0.036, 0.037, 0.2, paper, "matt", Vector3.ZERO, 16)
	b.cyl(Vector3(0, 0.042, 0), 0.011, 0.036, 0.026, paper * 0.95, "matt", Vector3.ZERO, 16)
	b.smooth = -1
	b.cyl(Vector3(0, 0.015, 0), 0.032, 0.011, 0.03, paper * 0.9, "matt", Vector3.ZERO, 9, 0.2)
	b.box(Vector3(0.0345, 0.155, 0.008), Vector3(0.006, 0.19, 0.03), paper * 0.9)   # Kante der Rolle
	for y in [0.03, 0.225, 0.234]:
		b.cyl(Vector3(0, y, 0), 0.0145 if y < 0.1 else 0.0385, 0.0145 if y < 0.1 else 0.0385, 0.007, twine, "matt", Vector3.ZERO, 14)

func m_shovel(b: Builder) -> void:   # Blatt oben wie bei der Spitzhacke, Ursprung am unteren Ende
	cane(b, 0.024, 0.0, 1.05)
	lash(b, 0.95, 0.034, 9)
	var c := Color(0.52, 0.52, 0.54)
	var last := []
	for e in [[0.92, 0.045, 0.0], [0.99, 0.1, 0.008], [1.12, 0.115, 0.022], [1.24, 0.09, 0.02], [1.35, 0.018, 0.004]]:
		for s in [-1, 1]:   # zwei Hälften, in der Mitte vertieft
			var ring := [Vector3(0, e[0], -0.012), Vector3(s * e[1], e[0], e[2] + 0.012), Vector3(s * e[1], e[0], e[2] + 0.024), Vector3(0, e[0], 0.008)]
			if last.size() >= 2:
				b.rings([last[-2], ring], vary(c, 0.05), "metal", Transform3D.IDENTITY)
			last.append(ring)

func m_earth(b: Builder) -> void:
	b.smooth = 1
	b.ball(Vector3(0, 0.02, 0), Vector3(0.2, 0.13, 0.18), Color(0.45, 0.32, 0.22), "matt", 0.12, 13, 8)
	for i in 14:
		var a := i * 2.4
		var r := 0.1 + 0.012 * (i % 9)
		b.ball(Vector3(cos(a) * r, 0.02 + 0.1 * maxf(0.0, 1.0 - r * 4.4), sin(a) * r), Vector3.ONE * rng.randf_range(0.018, 0.04), vary(Color(0.5, 0.36, 0.25), 0.25), "matt", 0.2, 6, 4)
	b.smooth = -1

func m_clay(b: Builder) -> void:   # drei feuchte Klumpen
	for e in [[Vector3(-0.09, 0.07, 0.02), 0.11], [Vector3(0.09, 0.065, 0.05), 0.1], [Vector3(0.0, 0.16, 0.0), 0.1]]:
		b.smooth = 1
		b.ball(e[0], Vector3(1.1, 0.72, 0.95) * e[1], vary(Color(0.72, 0.56, 0.4), 0.06), "matt", 0.05, 12, 8)
	b.smooth = -1

func m_leaf(b: Builder) -> void:
	var g := Color(0.3, 0.5, 0.16)
	b.cyl(Vector3(0, 0.03, 0.28), 0.014, 0.01, 0.4, Color(0.55, 0.5, 0.22), "matt", Vector3(90, 0, 0), 6)
	for i in 11:
		var a := lerpf(-78, 78, i / 10.0)
		var d := Vector3(0, 0, -1).rotated(Vector3.UP, deg_to_rad(a))
		b.box(Vector3(0, 0.03, 0.08) + d * 0.22 + Vector3.UP * (0.04 - absf(a) * 0.0005), Vector3(0.035, 0.006, 0.44), vary(g, 0.2), "matt", Vector3(6, a, 0))

func m_bamboo_pole(b: Builder) -> void:
	cane(b, 0.035, 0.0, 1.2)

## Eine Muschelschale: spitz bei -z, rund bei +z, nach oben gewölbt. Dunkelblau mit hellen Wachstumsringen
func shell(b: Builder, xf: Transform3D, up: float, size: float) -> void:
	const ROWS := 9
	const COLS := 9
	var pts := []
	for i in ROWS + 1:
		var f := float(i) / ROWS
		var wide := 0.5 * pow(sin(PI * pow(f, 0.62)), 0.75) * 0.62
		var row := []
		for k in COLS + 1:
			var s := float(k) / COLS * 2.0 - 1.0
			row.append(xf * (Vector3(s * wide, up * sqrt(maxf(0.0, 1.0 - s * s)) * wide * 0.62 + 0.0, f - 0.5) * size))
		pts.append(row)
	var tone := rng.randf_range(0.8, 1.25)
	b.smooth = 1 if up > 0.0 else 2
	for i in ROWS:
		var c := Color(0.075, 0.09, 0.17).lerp(Color(0.3, 0.33, 0.45), 0.75 if i % 3 == 2 else 0.12) * tone
		if i == 0:
			c = Color(0.45, 0.4, 0.38)
		c.a = 1.0
		for k in COLS:
			var mid: Vector3 = xf * Vector3(0, -up * 9.0, 0)
			b.tri(pts[i][k], pts[i][k + 1], pts[i + 1][k], mid, c, "skin")
			b.tri(pts[i][k + 1], pts[i + 1][k + 1], pts[i + 1][k], mid, c, "skin")
	b.smooth = -1

func m_mussel(b: Builder) -> void:   # Büschel Miesmuscheln
	for e in [[Vector3(0, 0.05, 0), Vector3(20, 10, 70)], [Vector3(0.06, 0.05, 0.03), Vector3(35, 80, 60)], [Vector3(-0.07, 0.045, 0.02), Vector3(-25, 200, 80)], [Vector3(0.01, 0.045, -0.08), Vector3(30, 150, 75)], [Vector3(-0.03, 0.1, -0.01), Vector3(-50, 40, 40)], [Vector3(0.05, 0.09, -0.05), Vector3(40, 290, 55)], [Vector3(-0.01, 0.04, 0.09), Vector3(15, 330, 85)]]:
		var xf := b.xform(e[0], e[1])
		var size := rng.randf_range(0.11, 0.145)
		shell(b, xf, 1.0, size)
		shell(b, xf, -1.0, size)

func m_mussel_open(b: Builder) -> void:   # gebraten: aufgeklappt, mit Fleisch darin
	for e in [[Vector3(0, 0.02, 0), 0.0], [Vector3(0.11, 0.02, 0.04), 130.0], [Vector3(-0.08, 0.02, 0.09), 245.0]]:
		var turn := Transform3D(Basis(Vector3.UP, deg_to_rad(e[1])), e[0])
		shell(b, turn * Transform3D(Basis(Vector3.BACK, 0.15), Vector3(0.03, 0, 0)), -1.0, 0.13)
		shell(b, turn * Transform3D(Basis(Vector3.BACK, -2.2), Vector3(-0.045, 0.028, 0)), -1.0, 0.13)
		var at: Vector3 = turn * Vector3(0.03, 0.008, 0.012)
		b.ball(at, Vector3(0.022, 0.012, 0.04), vary(Color(0.93, 0.55, 0.2), 0.08), "skin", 0.08, 10, 6, Vector3(0, e[1], 0))
