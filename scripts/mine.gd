class_name Mine
## Der Stollen: ein Gang im Hügel, in dem man Schwarzpulver abbaut. Der Eingang liegt im Ursprung, der Gang führt nach -z
## und biegt hinten nach +x ab. Das Gelände darüber schüttet Terrain.dig auf.

const LIFT := 0.1    # so viel höher als der Vorplatz liegt das Modell
const ROOF := 4.0    # so hoch liegt die Erde mindestens über dem Eingang
const PAD := 6       # ebener Vorplatz
const TUNNEL := [Rect2(-2, -18, 4, 16), Rect2(-2, -24, 16, 12)]   # Grundriss in x und z
## Wo Schwarzpulver in der Wand steckt: Ort und Drehung
const ORE := [[Vector3(0.95, -0.12, -4.2), 0.4], [Vector3(-0.95, -0.1, -7.4), 2.1], [Vector3(0.75, -0.06, -11.4), 4.0],
	[Vector3(0.1, -0.35, -16.1), 1.2], [Vector3(5.6, -0.45, -21.2), 5.2], [Vector3(8.4, -0.4, -19.9), 3.3], [Vector3(11.3, -0.35, -20.6), 0.9]]
const LAMPS := [Vector3(0.3, 1.9, -3.2), Vector3(0, 1.85, -9.2), Vector3(0.6, 1.75, -14.8), Vector3(4.4, 1.7, -19.3), Vector3(9.6, 1.7, -20.4)]
const ROCK := Color(0.5, 0.46, 0.4)

static var shape: ConcavePolygonShape3D
static var wood: StandardMaterial3D
static var iron: StandardMaterial3D
static var stone: StandardMaterial3D

## Abstand eines Orts vom Grundriss des Gangs, im Stollen gemessen
static func gap(x: float, z: float) -> float:
	var out := 1e9
	for r in TUNNEL:
		var dx: float = maxf(maxf(r.position.x - x, x - r.end.x), 0.0)
		var dz: float = maxf(maxf(r.position.y - z, z - r.end.y), 0.0)
		out = minf(out, sqrt(dx * dx + dz * dz))
	return out

## Fels zwischen Hang und Eingang: schliesst die Lücke, die im Gelände für den Eingang bleibt
const SILL := Vector3(5.4, 0.1, 2.6)       # Steinplatte unter der Schwelle
const SILL_AT := Vector3(0, -0.24, -0.9)

static func _collar() -> PackedVector3Array:
	var y := -LIFT
	var out := [Vector3(-2, y, 0), Vector3(-2, y + ROOF, -2), Vector3(0, y + ROOF, -2), Vector3(2, y + ROOF, -2), Vector3(2, y, 0)]
	var inn := [Vector3(-1.35, y, 0.1), Vector3(-1.35, 2.35, 0.1), Vector3(0, 2.6, 0.1), Vector3(1.35, 2.35, 0.1), Vector3(1.35, y, 0.1)]
	var f := PackedVector3Array()
	for i in 4:
		f.append_array([out[i], out[i + 1], inn[i], out[i + 1], inn[i + 1], inn[i]])
	return f

static func collision() -> ConcavePolygonShape3D:
	if shape == null:
		var faces := _collar()
		var sill := BoxMesh.new()   # die Steinplatte unter der Schwelle, siehe SILL
		sill.size = SILL
		for v in sill.get_faces():
			faces.append(v + SILL_AT)
		var m := Catalog.scene("mine")
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			var at := Transform3D.IDENTITY
			var n: Node = mi
			while n != m:
				at = n.transform * at
				n = n.get_parent()
			at = m.transform * at
			for i in mi.mesh.get_surface_count():
				if not mi.mesh.surface_get_material(i).resource_name in ["Material.001", "Ende", "Kragen"]:
					continue   # nur der Fels, an Balken und Lampen soll niemand hängenbleiben
				var a: Array = mi.mesh.surface_get_arrays(i)
				for k in a[Mesh.ARRAY_INDEX]:
					faces.append(at * a[Mesh.ARRAY_VERTEX][k])
		m.free()
		shape = ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
	return shape

static func _materials() -> void:
	wood = StandardMaterial3D.new()
	wood.albedo_texture = load("res://textures/ship_mast.jpg")
	wood.normal_enabled = true
	wood.normal_texture = load("res://textures/ship_mast_n.jpg")
	wood.albedo_color = Color(0.72, 0.62, 0.52)
	wood.uv1_triplanar = true
	wood.uv1_scale = Vector3.ONE * 0.9
	iron = StandardMaterial3D.new()
	iron.albedo_color = Color(0.25, 0.2, 0.17)
	iron.metallic = 0.4
	iron.roughness = 0.6
	stone = StandardMaterial3D.new()
	stone.albedo_texture = load("res://textures/stone.jpg")
	stone.normal_enabled = true
	stone.normal_texture = load("res://textures/stone_n.jpg")
	stone.albedo_color = ROCK
	stone.uv1_triplanar = true
	stone.uv1_scale = Vector3.ONE * 0.4
	stone.cull_mode = BaseMaterial3D.CULL_DISABLED

static func _box(to: Node3D, size: Vector3, at: Vector3, tilt := 0.0, mat: Material = wood) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	b.material = mat
	mi.mesh = b
	mi.position = at
	mi.rotation.z = tilt
	to.add_child(mi)

static func model() -> Node3D:
	if wood == null:
		_materials()
	var root := Node3D.new()
	var cave := Catalog.scene("mine")
	root.add_child(cave)
	var wall: Texture2D
	for mi in cave.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(i).resource_name == "Material.001":
				wall = mi.mesh.surface_get_material(i).albedo_texture
	for mi in cave.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh.surface_get_material(0).resource_name == "Kragen":   # liegt draußen im Tageslicht
			mi.set_surface_override_material(0, stone)
			continue
		mi.layers = 2   # die Sonne scheint nicht durch den Berg
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mi.mesh.get_surface_count():
			var m: StandardMaterial3D = mi.mesh.surface_get_material(i).duplicate()
			m.disable_ambient_light = true
			m.metallic_specular = 0.1
			if m.resource_name == "Material.001":
				m.albedo_color = Color(0.62, 0.66, 0.74)   # weniger gelb
			if m.resource_name == "Ende":   # derselbe Fels, nach hinten immer dunkler
				m.albedo_color = Color(0.62, 0.66, 0.74)
				m.albedo_texture = wall
				m.vertex_color_use_as_albedo = true
				m.uv1_triplanar = true
				m.uv1_scale = Vector3.ONE * 0.5
			if m.resource_name == "Material.003":
				m.emission_enabled = true
				m.emission_texture = m.albedo_texture
				m.emission_energy_multiplier = 0.7
			mi.set_surface_override_material(i, m)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in _collar():
		st.add_vertex(p)
	st.generate_normals()
	st.set_material(stone)
	var front := MeshInstance3D.new()
	front.mesh = st.commit()
	root.add_child(front)
	_box(root, SILL, SILL_AT, 0.0, stone)
	# Türstock aus Balken
	for x in [-1.5, 1.5]:
		_box(root, Vector3(0.3, 2.75, 0.34), Vector3(x, 1.2, 0.28), -signf(x) * 0.05)
		_box(root, Vector3(0.16, 0.16, 1.1), Vector3(x * 1.02, 2.4, 0.75))
	_box(root, Vector3(3.9, 0.32, 0.38), Vector3(0, 2.72, 0.3), 0.015)
	_box(root, Vector3(3.5, 0.12, 0.2), Vector3(0, 2.42, 1.2), -0.02)
	for i in 5:   # Vordach aus Brettern
		_box(root, Vector3(0.62, 0.05, 1.5), Vector3(-1.35 + i * 0.67, 2.93 + (i % 2) * 0.03, 0.72), 0.02 * (i % 3 - 1))
	# Schild
	_box(root, Vector3(1.7, 0.42, 0.06), Vector3(0, 2.14, 1.22), 0.03)
	var l := Label3D.new()
	l.text = "STOLLEN"
	l.font_size = 96
	l.pixel_size = 0.0033
	l.modulate = Color(0.12, 0.07, 0.03)
	l.outline_size = 0
	l.shaded = true
	l.position = Vector3(0, 2.14, 1.26)
	l.rotation.z = 0.03
	root.add_child(l)
	# Felsen links und rechts vom Eingang
	for e in [[Vector3(-2.7, 0.1, 0.0), 2.3, 0.3], [Vector3(2.8, 0.0, -0.1), 2.5, 2.0], [Vector3(-2.3, 1.7, -0.9), 1.7, 4.0], [Vector3(2.4, 1.8, -1.0), 1.6, 1.0],
			[Vector3(-0.9, 3.4, -1.3), 1.5, 5.0], [Vector3(1.0, 3.45, -1.4), 1.3, 2.7], [Vector3(-3.4, -0.1, 1.4), 1.1, 1.7], [Vector3(3.5, -0.1, 1.5), 0.9, 3.0]]:
		var r := rock(ROCK)
		r.position = e[0]
		r.scale = Vector3.ONE * e[1]
		r.rotation.y = e[2]
		root.add_child(r)
	# Schienen für die Lore, die es nicht mehr gibt
	for i in 15:
		_box(root, Vector3(1.05, 0.08, 0.16), Vector3(0, -0.03, 3.9 - i * 0.85), 0.0)
	for x in [-0.36, 0.36]:
		_box(root, Vector3(0.05, 0.07, 12.6), Vector3(x, 0.04, -2.1), 0.0, iron)
	for e in [["flotsam#barrel", Vector3(-2.35, -0.1, 1.9), 0.4], ["flotsam#barrel", Vector3(-3.1, -0.1, 2.8), 1.9], ["flotsam#crate", Vector3(2.5, -0.1, 2.1), 0.35]]:
		var d := Catalog.scene(e[0])
		d.position += e[1]
		d.rotation.y = e[2]
		root.add_child(d)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1, 0.8, 0.45)
	glow.emission_enabled = true
	glow.emission = Color(1, 0.62, 0.25)
	glow.emission_energy_multiplier = 1.6
	_box(root, Vector3(0.02, 0.3, 0.02), Vector3(1.2, 2.25, 1.2), 0.0, iron)
	_box(root, Vector3(0.16, 0.05, 0.16), Vector3(1.2, 2.1, 1.2), 0.0, iron)
	_box(root, Vector3(0.12, 0.2, 0.12), Vector3(1.2, 1.98, 1.2), 0.0, glow)
	_box(root, Vector3(0.16, 0.04, 0.16), Vector3(1.2, 1.87, 1.2), 0.0, iron)
	for i in LAMPS.size() + 1:
		var o := OmniLight3D.new()
		o.light_color = Color(1, 0.72, 0.4)
		o.light_energy = 1.5
		o.omni_range = 7.5
		o.omni_attenuation = 1.1
		o.position = LAMPS[i] if i < LAMPS.size() else Vector3(0.7, 1.75, 1.0)
		if i == LAMPS.size():
			o.omni_range = 5.5
		o.distance_fade_enabled = true
		o.distance_fade_begin = 45.0
		o.distance_fade_length = 15.0
		root.add_child(o)
	return root

static func rock(tint: Color) -> Node3D:
	var r := Catalog.scene("ore")
	for mi in r.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m: StandardMaterial3D = mi.mesh.surface_get_material(i).duplicate()
			m.albedo_color = tint
			m.emission_enabled = false   # im Original leuchtet und glänzt der Stein
			m.clearcoat_enabled = false
			m.roughness_texture = null
			m.roughness = 0.9
			m.metallic_specular = 0.25
			mi.set_surface_override_material(i, m)
	return r
