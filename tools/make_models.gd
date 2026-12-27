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

const STONE := Color(0.56, 0.55, 0.53)
const WOOD := Color(0.52, 0.36, 0.22)
const DARK := Color(0.2, 0.21, 0.23)
const STEEL := Color(0.5, 0.54, 0.58)

func _init() -> void:
	DirAccess.make_dir_recursive_absolute("res://models")
	var only := OS.get_cmdline_user_args()
	for n in ["stone_wall", "slit_wall", "wood_wall", "gate", "ramp", "spikes", "turret",
			"generator", "ruin_s", "hut", "well", "tractor", "log",
			"scrap", "ammo", "medkit", "pistol", "shotgun", "rifle", "pick",
			"alien_shooter", "ufo"]:
		if only.size() > 0 and not only.has(n):
			continue
		rng.seed = hash(n)
		var b := Builder.new(self)
		if n.begins_with("ruin_"):
			ruin(b, Catalog.RUINS[n])
		else:
			call("m_" + n, b)
		if b.st.size() > 0:
			b.mesh_node("Body")
		b.node.name = n
		for c in b.node.get_children():
			c.owner = b.node
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_scene(b.node, state)
		if err == OK:
			err = doc.write_to_filesystem(state, "res://models/%s.glb" % n)
		print(n, " -> ", error_string(err))
		b.node.free()
	quit()

# --- Bauteile. Ursprung unten in der Mitte, Breite X, Höhe Y, Tiefe Z ---

func stones(b: Builder, x0: float, x1: float, y0: float, y1: float, depth: float) -> void:
	var rows := maxi(1, roundi((y1 - y0) / 0.4))
	var rh := (y1 - y0) / rows
	for r in rows:
		var x := x0
		while x < x1 - 0.01:
			var w := rng.randf_range(0.4, 0.75)
			if x1 - x - w < 0.3:
				w = x1 - x
			b.box(Vector3(x + w / 2, y0 + rh * (r + 0.5), 0), Vector3(w - 0.03, rh - 0.03, depth - rng.randf_range(0, 0.09)), vary(STONE, 0.16), "matt", Vector3.ZERO, 0.02)
			x += w
	b.box(Vector3((x0 + x1) / 2, (y0 + y1) / 2, 0), Vector3(x1 - x0 - 0.04, y1 - y0 - 0.04, depth - 0.16), Color(0.36, 0.34, 0.32))

func m_stone_wall(b: Builder) -> void:
	stones(b, -1.5, 1.5, 0, 2.6, 0.5)

func m_slit_wall(b: Builder) -> void:
	stones(b, -1.5, 1.5, 0, 1.2, 0.5)
	stones(b, -1.5, -0.6, 1.2, 2.0, 0.5)
	stones(b, 0.6, 1.5, 1.2, 2.0, 0.5)
	stones(b, -1.5, 1.5, 2.0, 2.6, 0.5)

func planks(b: Builder, x0: float, x1: float, h: float, z: float) -> void:
	var n := roundi((x1 - x0) / 0.3)
	var w := (x1 - x0) / n
	for i in n:
		b.box(Vector3(x0 + w * (i + 0.5), h / 2 - rng.randf_range(0, 0.06), z), Vector3(w - 0.02, h, 0.09), vary(WOOD, 0.16))

func m_wood_wall(b: Builder) -> void:
	planks(b, -1.5, 1.5, 2.6, 0)
	for y in [0.5, 2.0]:
		b.box(Vector3(0, y, 0.09), Vector3(3, 0.18, 0.1), vary(WOOD * 0.75))
	b.box(Vector3(0, 1.25, 0.08), Vector3(0.16, 3.1, 0.08), WOOD * 0.7, "matt", Vector3(0, 0, 60))

func m_gate(b: Builder) -> void:
	for x in [-1.4, 1.4]:
		b.box(Vector3(x, 1.3, 0), Vector3(0.2, 2.6, 0.3), WOOD * 0.65)
	b.box(Vector3(0, 2.5, 0), Vector3(3, 0.2, 0.3), WOOD * 0.65)
	b.mesh_node("Frame")
	planks(b, 0.02, 2.58, 2.35, 0)
	for y in [0.45, 1.85]:
		b.box(Vector3(1.3, y, 0.07), Vector3(2.55, 0.14, 0.08), STEEL * 0.7, "metal")
	b.box(Vector3(2.35, 1.1, 0.1), Vector3(0.08, 0.3, 0.12), DARK, "metal")
	b.mesh_node("Door", Vector3(-1.3, 0, 0))

func m_ramp(b: Builder) -> void:
	# Aufstieg von +Z nach -Z, oben eine Plattform
	for i in 8:
		var t := (i + 0.5) / 8.0
		b.box(Vector3(0, 1.4 * t - 0.05, 1.7 - 2.2 * t), Vector3(1.8, 0.09, 0.3), vary(WOOD, 0.14), "matt", Vector3(32.5, 0, 0))
	for i in 4:
		b.box(Vector3(0, 1.355, -0.65 - 0.3 * i), Vector3(1.8, 0.09, 0.28), vary(WOOD, 0.14))
	for x in [-0.8, 0.8]:
		b.box(Vector3(x, 0.6, 0.6), Vector3(0.12, 0.14, 2.6), WOOD * 0.6, "matt", Vector3(32.5, 0, 0))
		for z in [-0.6, -1.55]:
			b.box(Vector3(x, 0.65, z), Vector3(0.14, 1.3, 0.14), WOOD * 0.6)

func m_spikes(b: Builder) -> void:
	for z in [-0.8, 0.8]:
		b.box(Vector3(0, 0.08, z), Vector3(2, 0.14, 0.14), WOOD * 0.7)
	for x in 5:
		b.box(Vector3(-0.8 + x * 0.4, 0.1, 0), Vector3(0.12, 0.1, 1.9), vary(WOOD))
		for z in 4:
			b.cyl(Vector3(-0.8 + x * 0.4, 0.33, -0.66 + z * 0.44), 0.055, 0.005, 0.5, STEEL, "metal", Vector3(rng.randf_range(-12, 12), 0, rng.randf_range(-12, 12)), 5)

func m_turret(b: Builder) -> void:
	stones(b, -0.5, 0.5, 0, 0.5, 1.0)
	b.cyl(Vector3(0, 0.85, 0), 0.16, 0.12, 0.8, STEEL * 0.8, "metal")
	b.mesh_node("Base")
	b.box(Vector3(0, 0.05, 0.05), Vector3(0.42, 0.32, 0.6), Color(0.35, 0.42, 0.33), "metal")
	for x in [-0.09, 0.09]:
		b.cyl(Vector3(x, 0.05, -0.55), 0.035, 0.035, 0.7, DARK, "metal", Vector3(90, 0, 0), 6)
	b.box(Vector3(0.3, 0, 0.1), Vector3(0.18, 0.26, 0.3), Color(0.55, 0.45, 0.2), "metal")
	b.ball(Vector3(0, 0.25, -0.12), Vector3(0.06, 0.06, 0.06), Color(1, 0.3, 0.2), "glow_red", 0, 6, 3)
	b.mesh_node("Head", Vector3(0, 1.35, 0))

# --- Gebäude ---

## Mauerreste, oben abgebrochen, mit Schutt davor
func ruin(b: Builder, walls: Array) -> void:
	for w in walls:
		var a: Vector2 = w[0]
		var e: Vector2 = w[1]
		var along := (e - a).normalized()
		var ln := a.distance_to(e)
		var x := -Catalog.RUIN_THICK / 2
		while x < ln + Catalog.RUIN_THICK / 2 - 0.05:
			var sw := minf(rng.randf_range(0.45, 0.8), ln + Catalog.RUIN_THICK / 2 - x)
			var top := lerpf(w[2], w[3], clampf((x + sw / 2) / ln, 0, 1)) + rng.randf_range(-0.2, 0.2)
			var y := -0.3
			while y < top:
				var rh := rng.randf_range(0.32, 0.44)
				var c := a + along * (x + sw / 2)
				var size := Vector3(sw - 0.03, rh - 0.03, Catalog.RUIN_THICK - rng.randf_range(0, 0.1))
				if absf(along.y) > 0.5:
					size = Vector3(size.z, size.y, size.x)
				b.box(Vector3(c.x, y + rh / 2, c.y), size, vary(Color(0.6, 0.57, 0.52), 0.2), "matt", Vector3.ZERO, 0.025)
				y += rh
			x += sw
		for i in int(ln / 2):
			var c := a + along * rng.randf_range(0, ln) + along.orthogonal() * rng.randf_range(0.5, 1.1) * signf(rng.randf() - 0.5)
			var s := rng.randf_range(0.12, 0.3)
			b.box(Vector3(c.x, s * 0.3, c.y), Vector3(s * 1.4, s, s), vary(STONE, 0.2), "matt", Vector3(rng.randf() * 30, rng.randf() * 180, rng.randf() * 30), 0.02)

func m_generator(b: Builder) -> void:
	b.box(Vector3(0, 0.12, 0), Vector3(2.0, 0.24, 1.2), DARK, "metal")
	b.box(Vector3(-0.35, 0.72, 0), Vector3(1.2, 0.95, 1.0), Color(0.75, 0.52, 0.16), "metal")
	for i in 6:
		b.box(Vector3(-0.8 + i * 0.18, 0.75, 0.505), Vector3(0.07, 0.6, 0.03), DARK, "metal")
	b.cyl(Vector3(0.62, 0.72, 0), 0.42, 0.42, 0.6, STEEL, "metal", Vector3(0, 0, 90), 14)
	b.box(Vector3(0.3, 1.3, 0.2), Vector3(0.4, 0.34, 0.3), Color(0.3, 0.33, 0.36), "metal")
	b.box(Vector3(0.3, 1.32, 0.36), Vector3(0.28, 0.16, 0.02), Color(0.5, 1, 0.6), "glow_green")
	b.cyl(Vector3(-0.7, 1.6, -0.3), 0.06, 0.06, 0.9, DARK, "metal")
	b.cyl(Vector3(-0.1, 2.0, -0.4), 0.03, 0.02, 1.7, STEEL, "metal")
	b.ball(Vector3(-0.1, 2.87, -0.4), Vector3(0.07, 0.07, 0.07), Color(1, 0.3, 0.2), "glow_red", 0, 7, 4)

func m_hut(b: Builder) -> void:
	var c := Color(0.42, 0.38, 0.33)
	for i in 6:
		b.box(Vector3(-1.75 + i * 0.7, 1.25, -1.9), Vector3(0.67, 2.5, 0.14), vary(c, 0.15))
	for s in [-1.0, 1.0]:
		for i in 5:
			if s > 0 and i == 3:
				continue
			b.box(Vector3(s * 2.05, 1.25, -1.6 + i * 0.76), Vector3(0.14, 2.5, 0.7), vary(c, 0.15))
	b.box(Vector3(0, 2.62, 0), Vector3(4.8, 0.12, 4.6), Color(0.45, 0.28, 0.2), "metal", Vector3(5, 0, 0))
	b.box(Vector3(-1.2, 0.45, -1.4), Vector3(1.5, 0.08, 0.7), WOOD)
	for x in [-1.85, -0.55]:
		b.box(Vector3(x, 0.22, -1.4), Vector3(0.08, 0.44, 0.6), WOOD * 0.7)

func m_well(b: Builder) -> void:
	for i in 10:
		var a := TAU * i / 10
		for y in 2:
			b.box(Vector3(cos(a) * 0.95, 0.22 + y * 0.42, sin(a) * 0.95), Vector3(0.3, 0.4, 0.56), vary(STONE, 0.14), "matt", Vector3(0, -rad_to_deg(a), 0), 0.02)
	b.cyl(Vector3(0, 0.35, 0), 0.8, 0.8, 0.1, Color(0.12, 0.25, 0.32), "metal", Vector3.ZERO, 10)
	for x in [-0.95, 0.95]:
		b.box(Vector3(x, 1.3, 0), Vector3(0.14, 2.0, 0.14), WOOD * 0.7)
	b.cyl(Vector3(0, 1.8, 0), 0.1, 0.1, 1.9, WOOD, "matt", Vector3(0, 0, 90))
	for s in [-1.0, 1.0]:
		b.box(Vector3(0, 2.5, s * 0.45), Vector3(2.5, 0.08, 1.15), Color(0.5, 0.25, 0.18), "matt", Vector3(s * 35, 0, 0))

func m_tractor(b: Builder) -> void:
	var g := Color(0.3, 0.42, 0.2)
	b.box(Vector3(0, 1.05, -0.9), Vector3(0.85, 0.75, 1.8), g, "metal")
	b.box(Vector3(0, 0.95, 0.5), Vector3(1.1, 0.5, 1.2), g * 0.85, "metal")
	b.box(Vector3(0, 1.3, 0.75), Vector3(0.6, 0.5, 0.12), DARK)
	for p in [Vector3(-0.55, 2, -0.05), Vector3(0.55, 2, -0.05), Vector3(-0.55, 2, 1), Vector3(0.55, 2, 1)]:
		b.box(p, Vector3(0.07, 1.5, 0.07), DARK)
	b.box(Vector3(0, 2.78, 0.48), Vector3(1.4, 0.08, 1.4), Color(0.5, 0.3, 0.2), "metal", Vector3(0, 0, 4))
	b.cyl(Vector3(0.25, 1.8, -1.2), 0.05, 0.05, 0.9, DARK, "metal")
	for s in [-1.0, 1.0]:
		b.cyl(Vector3(s * 0.8, 0.75, 0.6), 0.75, 0.75, 0.4, DARK, "matt", Vector3(0, 0, 90), 14)
		b.cyl(Vector3(s * 0.83, 0.75, 0.6), 0.35, 0.35, 0.42, Color(0.75, 0.6, 0.2), "metal", Vector3(0, 0, 90), 10)
		b.cyl(Vector3(s * 0.65, 0.42, -1.4), 0.42, 0.42, 0.25, DARK, "matt", Vector3(0, 0, 90), 12)

# --- Fundsachen ---

func m_log(b: Builder) -> void:
	for p in [Vector3(-0.13, 0.12, 0), Vector3(0.13, 0.12, 0.05), Vector3(0, 0.33, 0)]:
		b.cyl(p, 0.125, 0.12, 0.95, vary(Color(0.45, 0.3, 0.18), 0.12), "matt", Vector3(90, 0, 0), 7)
		b.cyl(p, 0.1, 0.1, 0.97, Color(0.8, 0.64, 0.42), "matt", Vector3(90, 0, 0), 7)

func m_scrap(b: Builder) -> void:
	for i in 7:
		b.box(Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(0.05, 0.22), rng.randf_range(-0.25, 0.25)), Vector3(rng.randf_range(0.2, 0.5), 0.04, rng.randf_range(0.1, 0.3)), vary([STEEL, Color(0.55, 0.33, 0.2)][i % 2], 0.15), "metal", Vector3(rng.randf_range(-40, 40), rng.randf_range(0, 180), rng.randf_range(-30, 30)))
	b.cyl(Vector3(0.1, 0.18, 0), 0.13, 0.13, 0.08, DARK, "metal", Vector3(60, 0, 20), 8)

func m_ammo(b: Builder) -> void:
	b.box(Vector3(0, 0.16, 0), Vector3(0.55, 0.32, 0.32), Color(0.3, 0.36, 0.2), "metal")
	b.box(Vector3(0, 0.34, 0), Vector3(0.58, 0.06, 0.35), Color(0.24, 0.3, 0.16), "metal")
	b.box(Vector3(0, 0.17, 0.165), Vector3(0.36, 0.12, 0.01), Color(0.95, 0.8, 0.25))
	b.box(Vector3(0, 0.4, 0), Vector3(0.22, 0.03, 0.05), DARK, "metal")

func m_medkit(b: Builder) -> void:
	b.box(Vector3(0, 0.15, 0), Vector3(0.5, 0.3, 0.32), Color(0.93, 0.93, 0.9))
	for z in [-0.165, 0.165]:
		b.box(Vector3(0, 0.15, z), Vector3(0.2, 0.06, 0.01), Color(0.85, 0.12, 0.12))
		b.box(Vector3(0, 0.15, z), Vector3(0.06, 0.2, 0.01), Color(0.85, 0.12, 0.12))
	b.box(Vector3(0, 0.305, 0), Vector3(0.2, 0.01, 0.06), Color(0.85, 0.12, 0.12))
	b.box(Vector3(0, 0.305, 0), Vector3(0.06, 0.01, 0.2), Color(0.85, 0.12, 0.12))

# --- Waffen: Griff im Ursprung, Lauf nach -Z ---

func m_pistol(b: Builder) -> void:
	b.box(Vector3(0, -0.03, 0.02), Vector3(0.036, 0.13, 0.055), DARK, "matt", Vector3(-12, 0, 0))
	b.box(Vector3(0, 0.05, -0.07), Vector3(0.036, 0.042, 0.22), Color(0.33, 0.35, 0.38), "metal")
	b.box(Vector3(0, 0.022, -0.06), Vector3(0.03, 0.022, 0.18), DARK, "metal")
	b.box(Vector3(0, -0.005, -0.045), Vector3(0.012, 0.03, 0.05), DARK)
	b.box(Vector3(0, 0.077, -0.165), Vector3(0.006, 0.014, 0.01), Color(1, 0.4, 0.2))

func m_shotgun(b: Builder) -> void:
	b.box(Vector3(0, -0.035, 0.24), Vector3(0.045, 0.11, 0.3), WOOD, "matt", Vector3(12, 0, 0))
	b.box(Vector3(0, 0.03, 0.0), Vector3(0.052, 0.085, 0.24), Color(0.36, 0.37, 0.39), "metal")
	b.cyl(Vector3(0, 0.055, -0.38), 0.018, 0.018, 0.56, DARK, "metal", Vector3(90, 0, 0), 8)
	b.cyl(Vector3(0, 0.015, -0.33), 0.017, 0.017, 0.44, DARK, "metal", Vector3(90, 0, 0), 8)
	b.box(Vector3(0, 0.012, -0.3), Vector3(0.056, 0.052, 0.17), WOOD * 0.85)
	b.box(Vector3(0, 0.083, -0.64), Vector3(0.008, 0.014, 0.01), Color(1, 0.7, 0.2))

func m_rifle(b: Builder) -> void:
	b.box(Vector3(0, -0.055, 0.03), Vector3(0.036, 0.12, 0.05), DARK, "matt", Vector3(-15, 0, 0))
	b.box(Vector3(0, 0.035, -0.02), Vector3(0.05, 0.085, 0.32), Color(0.3, 0.34, 0.28), "metal")
	b.box(Vector3(0, 0.015, 0.25), Vector3(0.042, 0.1, 0.24), Color(0.25, 0.28, 0.23))
	b.box(Vector3(0, -0.075, -0.09), Vector3(0.032, 0.17, 0.065), DARK, "metal", Vector3(12, 0, 0))
	b.box(Vector3(0, 0.04, -0.29), Vector3(0.045, 0.06, 0.24), Color(0.25, 0.28, 0.23))
	b.cyl(Vector3(0, 0.045, -0.48), 0.012, 0.012, 0.22, DARK, "metal", Vector3(90, 0, 0), 8)
	b.box(Vector3(0, 0.1, -0.02), Vector3(0.03, 0.035, 0.11), DARK, "metal")
	b.box(Vector3(0, 0.1, -0.08), Vector3(0.018, 0.02, 0.005), Color(1, 0.25, 0.2), "glow_red")

func m_pick(b: Builder) -> void:
	b.cyl(Vector3(0, 0.22, 0), 0.018, 0.022, 0.75, WOOD, "matt", Vector3.ZERO, 7)
	b.cyl(Vector3(0, 0.56, -0.14), 0.035, 0.006, 0.3, STEEL, "metal", Vector3(-100, 0, 0), 5)
	b.cyl(Vector3(0, 0.56, 0.12), 0.035, 0.014, 0.24, STEEL, "metal", Vector3(100, 0, 0), 4)
	b.box(Vector3(0, 0.57, 0), Vector3(0.055, 0.08, 0.09), STEEL * 0.7, "metal")

# --- Figuren: Blick nach -Z ---

func limb(b: Builder, n: String, pivot: Vector3, parts: Array) -> void:
	for p in parts:
		b.cyl(p[0], p[1], p[2], p[3], p[4], p[5], p[6], 7)
	b.mesh_node(n, pivot)

func alien(b: Builder, h: float, skin: Color, bulk: float, eye: String) -> void:
	var s := h / 1.7
	b.ball(Vector3(0, 0.98 * s, 0), Vector3(0.24 * bulk, 0.36, 0.2 * bulk) * s, skin, "skin", 0.05)
	b.ball(Vector3(0, 0.72 * s, 0), Vector3(0.17 * bulk, 0.2, 0.16 * bulk) * s, skin * 0.8, "skin", 0.05)
	for i in 4:
		b.cyl(Vector3(0, (0.8 + i * 0.13) * s, 0.2 * bulk * s), 0.04 * s, 0.004, 0.16 * s, skin * 0.55, "skin", Vector3(70, 0, 0), 5)
	b.mesh_node("Body")
	b.ball(Vector3(0, 0.14 * s, -0.02 * s), Vector3(0.2, 0.23, 0.24) * s, skin * 1.12, "skin", 0.03, 10, 6)
	b.ball(Vector3(0, 0.24 * s, 0.12 * s), Vector3(0.15, 0.15, 0.2) * s, skin * 0.95, "skin", 0.04, 9, 5)
	for x in [-1.0, 1.0]:
		b.ball(Vector3(x * 0.1, 0.15, -0.2) * s, Vector3(0.065, 0.09, 0.045) * s, Color(0.5, 1, 0.6) if eye == "glow_green" else Color(1, 0.4, 0.3), eye, 0, 8, 4, Vector3(0, 0, x * 25))
	b.box(Vector3(0, -0.02, -0.2) * s, Vector3(0.14, 0.025, 0.04) * s, skin * 0.3)
	b.mesh_node("Head", Vector3(0, 1.3 * s, 0))
	for x in [-1.0, 1.0]:
		var side: String = "L" if x < 0 else "R"
		limb(b, "Arm" + side, Vector3(x * 0.25 * bulk, 1.18, 0) * s, [
			[Vector3(x * 0.05, -0.18, 0) * s, 0.045 * bulk * s, 0.06 * bulk * s, 0.4 * s, skin, "skin", Vector3(0, 0, x * 10)],
			[Vector3(x * 0.09, -0.47, -0.12) * s, 0.035 * bulk * s, 0.055 * bulk * s, 0.4 * s, skin * 0.9, "skin", Vector3(40, 0, 0)],
			[Vector3(x * 0.05, -0.65, -0.3) * s, 0.003, 0.022 * bulk * s, 0.2 * s, skin * 0.35, "skin", Vector3(60, 0, 0)],
			[Vector3(x * 0.13, -0.65, -0.3) * s, 0.003, 0.022 * bulk * s, 0.2 * s, skin * 0.35, "skin", Vector3(60, 0, 0)]])
		limb(b, "Leg" + side, Vector3(x * 0.12 * bulk, 0.68, 0) * s, [
			[Vector3(0, -0.15, -0.06) * s, 0.06 * bulk * s, 0.085 * bulk * s, 0.38 * s, skin * 0.9, "skin", Vector3(22, 0, 0)],
			[Vector3(0, -0.46, -0.05) * s, 0.04 * bulk * s, 0.055 * bulk * s, 0.4 * s, skin * 0.8, "skin", Vector3(-18, 0, 0)],
			[Vector3(0, -0.65, -0.06) * s, 0.075 * bulk * s, 0.03 * bulk * s, 0.07 * s, skin * 0.5, "skin", Vector3.ZERO]])

func m_alien_shooter(b: Builder) -> void:
	b.cyl(Vector3(0.36, 0.95, -0.4), 0.05, 0.035, 0.6, DARK, "metal", Vector3(90, 0, 0), 7)
	b.ball(Vector3(0.36, 0.95, -0.72), Vector3(0.055, 0.055, 0.055), Color(0.5, 1, 0.6), "glow_green", 0, 7, 4)
	b.ball(Vector3(0.36, 1.03, -0.25), Vector3(0.06, 0.06, 0.1), Color(0.5, 1, 0.6), "glow_green", 0, 7, 4)
	b.mesh_node("Gun")
	alien(b, 1.8, Color(0.42, 0.4, 0.6), 0.85, "glow_green")

func m_ufo(b: Builder) -> void:
	b.cyl(Vector3(0, 0.0, 0), 3.2, 7.0, 1.0, Color(0.4, 0.44, 0.5), "metal", Vector3.ZERO, 20)
	b.cyl(Vector3(0, 0.85, 0), 7.0, 3.2, 0.9, Color(0.5, 0.54, 0.6), "metal", Vector3.ZERO, 20)
	b.ball(Vector3(0, 1.3, 0), Vector3(2.6, 1.8, 2.6), Color(0.35, 0.8, 0.55), "glow_green", 0, 14, 6)
	b.cyl(Vector3(0, -0.55, 0), 2.2, 2.6, 0.2, Color(0.6, 1, 0.7), "glow_green", Vector3.ZERO, 16)
	for i in 10:
		var a := TAU * i / 10
		b.ball(Vector3(cos(a) * 6.7, 0.42, sin(a) * 6.7), Vector3(0.35, 0.25, 0.35), Color(1, 0.4, 0.3), "glow_red", 0, 7, 4)

