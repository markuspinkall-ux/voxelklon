class_name ShipDeck
## Der Einmaster von innen: begehbare Decks, Luke, Kapitänskoje und Ausguck. Alle Orte sind im Schiff gemessen,
## in Metern, Bug bei +z, Kiel bei y = 0.
##
## Das Schiff bewegt sich, laufen soll man darauf trotzdem wie an Land. Deshalb steht weit unter der Welt eine
## unsichtbare, stillstehende Kopie seiner Böden und Wände. Dort läuft man, und das Ergebnis gilt auf dem echten Schiff.

const SIZE := 2.2                        # Vergrößerung des Modells
const AWAY := Vector3(0, -3000, 0)       # Ort der Kopie
const LAYER := 1 << 8
const DRAUGHT := 1.6                     # so tief liegt der Kiel im Wasser
const HALF_LONG := 10.4
const HALF_WIDE := 3.3
const MAIN := 4.27                       # Höhe des Hauptdecks
const HOLD := 1.5                        # Boden unter Deck

const HELM := Vector3(0, 6.32, -6.0)     # hinter dem Steuerrad
const ANCHOR := Vector3(1.5, 4.95, 7.9)  # vorn rechts am Bug
const NEST := Vector3(0.65, 13.0, -0.75)
const FOOT := Vector3(2.75, 4.3, -1.5)   # hier beginnen die Wanten, auf beiden Seiten
const BOARD := Vector3(2.3, 4.3, 0.6)    # hier kommt man an Bord

## Innenkante des Rumpfs auf dem Hauptdeck, von vorn nach hinten: [z, halbe Breite]
const SIDE := [[9.6, 0.5], [8.9, 1.9], [7.7, 2.5], [6.6, 2.8], [5.5, 3.1], [-3.3, 3.1], [-5.5, 2.95], [-7.7, 2.65], [-9.5, 2.35]]
## Dasselbe unter Deck
const BILGE := [[7.0, 1.95], [5.5, 2.45], [-1.0, 2.5], [-3.9, 2.05]]

## Kanonenplätze unter Deck, drei auf jeder Seite, jeder an seiner Schussluke
const GUNS := [Vector3(2.5, HOLD, -2.25), Vector3(-2.5, HOLD, -2.25), Vector3(2.5, HOLD, 0.5), Vector3(-2.5, HOLD, 0.5), Vector3(2.4, HOLD, 5.8), Vector3(-2.4, HOLD, 5.8)]
const GUN_SIZE := 1.35
const PORT := Vector2(2.2, 2.95)         # Unter- und Oberkante der Luken
const STORE := Vector3(0.75, HOLD, -3.4) # Vorratskiste
const BENCH := Vector3(-0.8, HOLD, -3.4) # hier entstehen die Kanonenkugeln

## Laderaum-Luke, Tür der Koje und Fenster. Der Shader schneidet sie aus dem Modell, siehe ShipLook
const HATCH := Rect2(-0.62, 1.6, 1.24, 3.3)   # x, z
const DOOR := 0.52                       # halbe Breite

## Böden, Wände und Rampen: [Mitte, Größe, Neigung um x]
static func solids() -> Array:
	var out := []
	var box := func(from: Vector3, to: Vector3) -> void:
		out.append([(from + to) / 2.0, (to - from).abs(), 0.0])
	# Rampe: Oberkante von a nach b, beide mit gleichem x in der Mitte
	var ramp := func(x: float, wide: float, a: Vector2, b: Vector2) -> void:   # Vector2: z, y
		if a.x > b.x:   # von hinten nach vorn, sonst läge die Rampe auf dem Kopf
			var c := a
			a = b
			b = c
		var d := b - a
		var tilt := -atan2(d.y, d.x)
		var n := Vector3(0, cos(tilt), sin(tilt))
		out.append([Vector3(x, (a.y + b.y) / 2.0, (a.x + b.x) / 2.0) - n * 0.1, Vector3(wide, 0.2, d.length()), tilt])
	# Hauptdeck rund um die Luke
	var h := HATCH
	box.call(Vector3(-3.4, 3.95, -4.1), Vector3(3.4, MAIN, h.position.y))
	box.call(Vector3(-3.4, 3.95, h.end.y), Vector3(3.4, MAIN, 7.1))
	box.call(Vector3(-3.4, 3.95, h.position.y), Vector3(h.position.x, MAIN, h.end.y))
	box.call(Vector3(h.end.x, 3.95, h.position.y), Vector3(3.4, MAIN, h.end.y))
	# Vordeck
	box.call(Vector3(-3.4, 4.5, 7.0), Vector3(3.4, 4.95, 9.9))
	ramp.call(0.0, 6.4, Vector2(6.1, MAIN), Vector2(7.0, 4.95))
	# Achterdeck, davor auf beiden Seiten eine Treppe
	ramp.call(0.0, 6.4, Vector2(-4.1, 5.95), Vector2(-10.0, 7.15))
	for s in [-1.0, 1.0]:
		ramp.call(s * 2.45, 1.25, Vector2(-2.4, MAIN), Vector2(-4.1, 5.95))
		box.call(Vector3(s * 1.78, 5.9, -4.2), Vector3(s * 0.05, 7.0, -4.05))   # Geländer dazwischen
		box.call(Vector3(s * 1.78, 4.2, -4.1), Vector3(s * 1.7, 5.4, -3.0))
		box.call(Vector3(s * 3.2, 3.9, -4.2), Vector3(s * DOOR, 5.7, -4.05))    # Wand der Koje
		box.call(Vector3(s * 1.07, 6.3, -6.95), Vector3(s * 0.9, 7.5, -6.55))
	box.call(Vector3(-0.84, 6.4, -9.5), Vector3(0.84, 7.4, -7.75))   # Oberlicht
	box.call(Vector3(-1.0, 5.9, -5.3), Vector3(1.0, 7.5, -4.85))     # Steuerrad
	box.call(Vector3(-0.3, HOLD, -1.25), Vector3(0.3, 16.0, -0.65))  # Mast
	# Koje
	ramp.call(0.0, 6.0, Vector2(-3.95, MAIN), Vector2(-4.7, 4.07))
	ramp.call(0.0, 6.0, Vector2(-4.1, 3.99), Vector2(-9.9, 5.08))
	box.call(Vector3(-3, 4, -9.7), Vector3(3, 7, -9.45))
	for e in FURNITURE:
		out.append([e[0] + Vector3.UP * e[1].y / 2.0, e[1], 0.0])
	# Laderaum mit steiler Treppe
	box.call(Vector3(-3, HOLD - 0.3, -4.0), Vector3(3, HOLD, 7.2))
	box.call(Vector3(-3, HOLD, -4.0), Vector3(3, 3.95, -3.85))
	box.call(Vector3(-3, HOLD, 6.95), Vector3(3, 3.95, 7.1))
	ramp.call(0.0, 1.1, Vector2(h.position.y, MAIN), Vector2(h.end.y - 0.1, HOLD))
	for g in GUNS:
		box.call(g + Vector3(-0.95, 0, -0.4), g + Vector3(0.95, 1.0, 0.4))
	box.call(STORE + Vector3(-0.5, 0, -0.45), STORE + Vector3(0.5, 0.8, 0.35))
	box.call(BENCH + Vector3(-0.65, 0, -0.45), BENCH + Vector3(0.65, 0.8, 0.35))
	# Ausguck
	box.call(Vector3(-1.3, 12.8, -2.0), Vector3(1.3, 13.0, 0.05))
	for k in 8:
		var a := k * TAU / 8
		out.append([Vector3(sin(a) * 1.15, 13.6, -0.97 + cos(a) * 1.05), Vector3(1.0, 1.2, 0.1), 0.0, a])
	# Bordwand oben und unten
	for w in [[SIDE, 3.9, 9.0], [BILGE, HOLD - 0.2, 3.95]]:
		for i in w[0].size() - 1:
			for s in [-1.0, 1.0]:
				var a := Vector3(w[0][i][1] * s, 0, w[0][i][0])
				var b := Vector3(w[0][i + 1][1] * s, 0, w[0][i + 1][0])
				var n: Vector3 = (b - a).cross(Vector3.UP).normalized() * -s
				out.append([(a + b) / 2.0 + Vector3.UP * (w[1] + w[2]) / 2.0 - n * 0.15, Vector3(0.3, w[2] - w[1], a.distance_to(b) + 0.1), 0.0, atan2(b.x - a.x, b.z - a.z)])
	box.call(Vector3(-0.7, 4.9, 9.6), Vector3(0.7, 9.0, 9.8))
	return out

## Einrichtung der Koje: [Fuß der Kiste, Größe]
const FURNITURE := [
	[Vector3(-2.15, 4.35, -7.3), Vector3(0.95, 0.75, 2.1)],    # Bett
	[Vector3(1.75, 4.45, -7.6), Vector3(0.9, 0.8, 1.7)],       # Kartentisch
]

## Die unsichtbare Kopie zum Laufen
static func replica() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = LAYER
	body.collision_mask = 0
	body.position = AWAY
	for e in solids():
		var c := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = e[1]
		c.shape = b
		c.position = e[0]
		c.rotation = Vector3(e[2], e[3] if e.size() > 3 else 0.0, 0)
		body.add_child(c)
	return body

static var _breadth: ImageTexture

## Halbe Breite des Rumpfs nach Länge (22 m) und Höhe (7 m), aus dem Modell gemessen. Damit schneidet Sea das Wasser im Schiff aus,
## auch wenn eine Welle weit an der Bordwand hinaufsteigt
static func breadth() -> ImageTexture:
	if _breadth:
		return _breadth
	const W := 88
	const H := 35
	var img := Image.create(W, H, false, Image.FORMAT_RF)
	var model := Catalog.scene("ship")
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		if not mi.name in ["hull", "deck"]:
			continue
		var f: PackedVector3Array = mi.mesh.get_faces()
		for i in range(0, f.size(), 3):
			var a := f[i] * SIZE
			var u := f[i + 1] * SIZE - a
			var v := f[i + 2] * SIZE - a
			var n := clampi(ceili(maxf(maxf(u.length(), v.length()), (u - v).length()) / 0.12), 1, 200)
			for j in n + 1:
				for k in n + 1 - j:
					var p := a + u * (float(j) / n) + v * (float(k) / n)
					var x := int((p.z / 22.0 + 0.5) * W)
					var y := int(p.y / 7.0 * H)
					if x >= 0 and x < W and y >= 0 and y < H and absf(p.x) - 0.06 > img.get_pixel(x, y).r:
						img.set_pixel(x, y, Color(absf(p.x) - 0.06, 0, 0))
	model.free()
	for x in W:   # über der Reling gilt ihre Breite weiter
		var last := 0.0
		for y in H:
			var r := img.get_pixel(x, y).r
			if r < last * 0.8:
				img.set_pixel(x, y, Color(last, 0, 0))
			else:
				last = r
	_breadth = ImageTexture.create_from_image(img)
	return _breadth

## Liegt ein Ort innerhalb eines Schiffs? Abstand zur Bordwand, 0 im Schiff
static func gap(at: Vector3, yaw: float, p: Vector3) -> float:
	var d := (p - at).rotated(Vector3.UP, -yaw)
	return Vector2(maxf(absf(d.x) - HALF_WIDE, 0.0), maxf(absf(d.z) - HALF_LONG, 0.0)).length()

## Was man an einem Ort an Bord mit E tun kann
static func spot(p: Vector3) -> String:
	if p.distance_to(HELM) < 1.5:
		return "helm"
	if p.distance_to(ANCHOR) < 1.4:
		return "anchor"
	if p.y > 12.0:
		return "nest"
	if p.y < 3.0:
		if p.distance_to(STORE) < 1.35 and p.x > 0.0:
			return "store"
		if p.distance_to(BENCH) < 1.35:
			return "bench"
		var g := gun_at(p)
		return "gun" if g >= 0 else ""
	if Vector3(absf(p.x), p.y, p.z).distance_to(FOOT) < 1.1:
		return "climb"
	if absf(p.y - MAIN) < 0.5 and absf(p.x) > 2.1 and p.z > -0.6 and p.z < 5.5:
		return "rail"
	return ""

## Kanonenplatz in Reichweite, sonst -1
static func gun_at(p: Vector3) -> int:
	var best := -1
	var near := 1.75
	for i in GUNS.size():
		var d: float = p.distance_to(GUNS[i])
		if d < near:
			near = d
			best = i
	return best

const BILGE_WATER := """
shader_type spatial;
render_mode cull_disabled, shadows_disabled;
varying vec3 at;
void vertex() {
	at = VERTEX;
	VERTEX.y += sin(VERTEX.x * 2.3 + TIME * 1.9) * 0.018 + sin(VERTEX.z * 1.7 - TIME * 1.4) * 0.022;
}
void fragment() {
	vec2 g = vec2(cos(at.x * 2.3 + TIME * 1.9) + cos(at.z * 7.0 + TIME * 2.6) * 0.5, cos(at.z * 1.7 - TIME * 1.4) + cos(at.x * 6.0 - TIME * 2.2) * 0.5) * 0.05;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(g.x, 0.0, g.y, 0.0)).xyz);
	ALBEDO = vec3(0.05, 0.2, 0.24);
	ROUGHNESS = 0.08;
	SPECULAR = 0.6;
	ALPHA = 0.72;
}
"""

# --- Aussehen ---------------------------------------------------------------------

static func _box(st: SurfaceTool, at: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	for f in [[Vector3.RIGHT, Vector3.UP], [Vector3.LEFT, Vector3.UP], [Vector3.UP, Vector3.BACK], [Vector3.DOWN, Vector3.BACK], [Vector3.BACK, Vector3.UP], [Vector3.FORWARD, Vector3.UP]]:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var r := u.cross(n)
		var h := size / 2.0
		var c := []
		for e in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
			c.append(at + basis * ((n + r * e[0] + u * e[1]) * h))
		for i in [0, 2, 1, 0, 3, 2]:
			st.set_normal(basis * n)
			st.add_vertex(c[i])

static func _mesh(parent: Node3D, st: SurfaceTool, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _tool() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

## Alles, was dem Modell innen fehlt, dazu Glas in den Fenstern
static func furnish(model: Node3D, wood: Material, legacy_windows:=true) -> Node3D:
	var root := Node3D.new()
	root.name = "Inside"
	model.add_child(root)
	var st := _tool()
	# Boden unter Deck, in Streifen so breit wie der Rumpf dort
	for e in [[-3.95, -2.5, 2.2], [-2.5, -1.0, 2.45], [-1.0, 5.5, 2.62], [5.5, 6.4, 2.4], [6.4, 7.05, 2.1]]:
		_box(st, Vector3(0, HOLD - 0.06, (e[0] + e[1]) / 2.0), Vector3(e[2] * 2.0, 0.12, e[1] - e[0]))
	_box(st, Vector3(0, 2.75, -3.98), Vector3(5.9, 2.5, 0.1))
	_box(st, Vector3(0, 2.75, 7.05), Vector3(5.2, 2.5, 0.1))
	for z in [-2.2, 0.4, 5.6]:   # Balken unter dem Deck
		_box(st, Vector3(0, 3.86, z), Vector3(6.3, 0.16, 0.18))
	for z in [-3.6, -0.9, 1.9, 4.7]:   # Spanten
		for s in [-1.0, 1.0]:
			_box(st, Vector3(s * 3.12, 3.2, z), Vector3(0.14, 1.5, 0.16))
			_box(st, Vector3(s * 2.78, 2.0, z), Vector3(0.14, 1.25, 0.16), Basis(Vector3.BACK, -s * 0.62))
	for g in GUNS:   # Rahmen der Schussluken, außen hängt die Klappe hochgezogen
		var s := signf(g.x)
		var out: float = 3.68 if g.z < 5.0 else 3.56
		var wide := out - 2.95
		for e in [[Vector3(0, PORT.x - 0.03, 0), Vector3(wide, 0.08, 0.84)], [Vector3(0, PORT.y + 0.03, 0), Vector3(wide, 0.08, 0.84)],
				[Vector3(0, (PORT.x + PORT.y) / 2.0, 0.39), Vector3(wide, 0.8, 0.08)], [Vector3(0, (PORT.x + PORT.y) / 2.0, -0.39), Vector3(wide, 0.8, 0.08)]]:
			_box(st, e[0] + Vector3(s * (out - wide / 2.0), 0, g.z), e[1])
		_box(st, Vector3(s * (out + 0.3), PORT.y + 0.22, g.z), Vector3(0.74, 0.06, 0.78), Basis(Vector3.BACK, s * 0.55))
	# Werkbank für Kanonenkugeln: Tisch, Kiste und Mulden
	_box(st, BENCH + Vector3(0, 0.72, 0), Vector3(1.3, 0.08, 0.7))
	for x in [-0.56, 0.56]:
		for z in [-0.26, 0.26]:
			_box(st, BENCH + Vector3(x, 0.35, z), Vector3(0.1, 0.7, 0.1))
	_box(st, BENCH + Vector3(0, 0.2, 0), Vector3(1.15, 0.06, 0.55))
	for z in [-0.3, 0.3]:
		_box(st, BENCH + Vector3(0.32, 0.8, z), Vector3(0.6, 0.1, 0.05))
	for x in [0.02, 0.62]:
		_box(st, BENCH + Vector3(x, 0.8, 0), Vector3(0.05, 0.1, 0.6))
	# Treppe in den Laderaum
	var from := Vector2(HATCH.position.y, MAIN)
	var to := Vector2(HATCH.end.y - 0.1, HOLD)
	for i in 11:
		var p := from.lerp(to, (i + 0.5) / 11.0)
		_box(st, Vector3(0, p.y - 0.03, p.x), Vector3(1.0, 0.05, 0.3))
	var run := to - from
	for s in [-1.0, 1.0]:
		_box(st, Vector3(s * 0.53, (from.y + to.y) / 2.0 - 0.06, (from.x + to.x) / 2.0), Vector3(0.06, 0.24, run.length()), Basis(Vector3.RIGHT, -atan2(run.y, run.x)))
		_box(st, Vector3(s * 0.66, MAIN + 0.05, HATCH.get_center().y), Vector3(0.1, 0.14, HATCH.size.y + 0.2))   # Süll
		_box(st, Vector3(s * 0.66, 4.1, HATCH.get_center().y), Vector3(0.06, 0.4, HATCH.size.y))
		_box(st, Vector3(s * (DOOR + 0.06), 4.95, -4.13), Vector3(0.12, 1.95, 0.2))   # Türrahmen
	_box(st, Vector3(0, MAIN + 0.05, HATCH.end.y + 0.05), Vector3(1.4, 0.14, 0.1))
	_box(st, Vector3(0, 4.1, HATCH.end.y + 0.02), Vector3(1.3, 0.4, 0.06))
	_box(st, Vector3(0, 4.1, HATCH.position.y - 0.02), Vector3(1.3, 0.4, 0.06))
	_box(st, Vector3(0, 5.96, -4.13), Vector3(DOOR * 2.0 + 0.24, 0.12, 0.2))
	_box(st, Vector3(0, (HOLD + 2.5) / 2.0, -0.95), Vector3(0.66, 2.5 - HOLD, 0.66))   # Mastfuß
	# Tür der Koje, steht offen
	_box(st, Vector3(-DOOR - 0.02, 4.95, -4.68), Vector3(0.06, 1.84, 0.96))
	# Bett und Kartentisch
	var bed: Vector3 = FURNITURE[0][0]
	_box(st, bed + Vector3(0, 0.25, 0), Vector3(0.95, 0.5, 2.1))
	_box(st, bed + Vector3(0.45, 0.45, 0), Vector3(0.06, 0.35, 2.1))
	_box(st, bed + Vector3(0, 0.55, -1.03), Vector3(0.95, 0.75, 0.06))
	_box(st, bed + Vector3(0, 0.5, 1.03), Vector3(0.95, 0.55, 0.06))
	var desk: Vector3 = FURNITURE[1][0]
	_box(st, desk + Vector3(0, 0.77, 0), Vector3(0.95, 0.06, 1.75))
	for x in [-0.4, 0.4]:
		for z in [-0.78, 0.78]:
			_box(st, desk + Vector3(x, 0.32, z), Vector3(0.08, 0.95, 0.08))
	# Brüstung im Ausguck
	for k in 8:
		var a := k * TAU / 8
		var dir := Vector3(sin(a), 0, cos(a))
		var turn := Basis(Vector3.UP, a)
		_box(st, Vector3(0, 13.95, -0.97) + dir * 1.12, Vector3(0.98, 0.07, 0.07), turn)
		_box(st, Vector3(0, 13.5, -0.97) + dir * 1.12, Vector3(0.98, 0.05, 0.05), turn)
		_box(st, Vector3(0, 13.45, -0.97) + Vector3(sin(a + PI / 8), 0, cos(a + PI / 8)) * 1.2, Vector3(0.07, 1.05, 0.07), turn)
	# Ankerwinde
	_box(st, ANCHOR + Vector3(0.35, 0.3, 0.55), Vector3(0.12, 0.6, 0.12))
	_box(st, ANCHOR + Vector3(-0.35, 0.3, 0.55), Vector3(0.12, 0.6, 0.12))
	_box(st, ANCHOR + Vector3(0, 0.45, 0.55), Vector3(0.8, 0.2, 0.2))
	_mesh(root, st, wood)
	# Bettzeug
	var cloth := _tool()
	_box(cloth, bed + Vector3(-0.03, 0.58, 0.05), Vector3(0.84, 0.18, 1.95))
	var linen := StandardMaterial3D.new()
	linen.albedo_texture = load("res://textures/ship_sail.jpg")
	linen.albedo_color = Color(0.6, 0.17, 0.13)
	linen.uv1_triplanar = true
	linen.uv1_scale = Vector3.ONE * 1.5
	linen.roughness = 0.95
	_mesh(root, cloth, linen)
	var pillow := _tool()
	_box(pillow, bed + Vector3(-0.03, 0.72, -0.75), Vector3(0.7, 0.16, 0.4), Basis(Vector3.RIGHT, 0.15))
	var white := linen.duplicate()
	white.albedo_color = Color(0.85, 0.8, 0.7)
	_mesh(root, pillow, white)
	var plan := Catalog.item_model("blueprint")
	plan.rotation_degrees = Vector3(0, 70, 0)
	plan.position = desk + Vector3(0, 0.85, 0.1)
	root.add_child(plan)
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.09, 0.09, 0.1)
	iron.metallic = 0.6
	iron.roughness = 0.5
	var ball := SphereMesh.new()
	ball.radius = 0.085
	ball.height = 0.17
	ball.radial_segments = 16
	ball.rings = 8
	ball.material = iron
	for at in [Vector3(0.14, 0.85, -0.17), Vector3(0.32, 0.85, -0.17), Vector3(0.5, 0.85, -0.17), Vector3(0.14, 0.85, 0.02), Vector3(0.32, 0.85, 0.02), Vector3(0.5, 0.85, 0.02), Vector3(0.23, 0.99, -0.08), Vector3(0.41, 0.99, -0.08)]:
		var mi := MeshInstance3D.new()
		mi.mesh = ball
		mi.position = BENCH + at
		root.add_child(mi)
	for e in [["flint", Vector3(-0.42, 0.78, 0.1), 0.8], ["stone", Vector3(-0.2, 0.78, -0.12), 0.8], ["rope", Vector3(-0.3, 0.25, 0.0), 1.0]]:
		var m := Catalog.item_model(e[0])
		m.scale *= e[2]
		m.position = BENCH + e[1]
		root.add_child(m)
	var keg := Catalog.scene(Catalog.THINGS.barrel.model)   # Pulverfass
	keg.scale = Vector3.ONE * 0.55
	keg.position = BENCH + Vector3(-0.95, 0, -0.1)
	root.add_child(keg)
	var chest := Catalog.scene("chest")
	chest.position = STORE
	root.add_child(chest)
	for i in GUNS.size():
		var gun := Node3D.new()
		gun.name = "Gun%d" % i
		gun.position = GUNS[i]
		gun.rotation.y = -signf(GUNS[i].x) * PI / 2
		var m := Catalog.scene("cannon")
		m.scale = Vector3.ONE * GUN_SIZE
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			var metal: BaseMaterial3D = mi.mesh.surface_get_material(0)
			metal.metallic = 0.35   # sonst spiegelt der blaue Himmel im Laderaum
			metal.metallic_specular = 0.3
		gun.add_child(m)
		root.add_child(gun)
	# Identically styled construction previews for the two cabin barrel sockets.
	for i in Crate.CABIN_BRINE.size():
		var marker:=Crate.brine_model()
		marker.name="BrineSlot%d"%i
		marker.position=Crate.CABIN_BRINE[i]
		var label:=Label3D.new()
		label.text="Salzlakefass"
		label.font_size=40
		label.pixel_size=.004
		label.position.y=1.16
		label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate=Color(.65,.9,1.0,.9)
		label.outline_size=5
		marker.add_child(label)
		root.add_child(marker)
	var stove:=Crate.stove_model()
	stove.name="StoveSlot"
	stove.position=Crate.CABIN_STOVE
	var stove_label:=Label3D.new()
	stove_label.text="Kajütenofen"
	stove_label.font_size=40
	stove_label.pixel_size=.004
	stove_label.position.y=1.45
	stove_label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	stove_label.modulate=Color(.65,.9,1.0,.9)
	stove.add_child(stove_label)
	root.add_child(stove)
	# Wasser im Laderaum, siehe Thing._leaks
	var bilge := MeshInstance3D.new()
	bilge.name = "Bilge"
	var pool := PlaneMesh.new()
	pool.size = Vector2(5.6, 10.9)
	pool.subdivide_width = 12
	pool.subdivide_depth = 24
	bilge.mesh = pool
	var wet := ShaderMaterial.new()
	wet.shader = Shader.new()
	wet.shader.code = BILGE_WATER
	pool.material = wet
	bilge.visible = false
	root.add_child(bilge)
	# Glas: vier Bogenfenster am Heck, drei auf jeder Seite
	if legacy_windows:
		for x in ShipLook.STERN:
			_pane(root, Vector3(x, 6.78, -10.24), Vector2(1.1, 1.22), PI, -0.17)
		for z in ShipLook.FLANK:
			for s in [-1.0, 1.0]:
				_pane(root, Vector3(s * 3.12, z[1], z[0]), Vector2(0.72, 1.3), s * PI / 2, 0.0)
	# Laternen unter Deck
	for at in [Vector3(1.3, 3.5, -0.9), Vector3(0.9, 3.5, 5.3), Vector3(0, 5.75, -6.6)]:
		var l := OmniLight3D.new()
		l.position = at
		l.light_color = Color(1, 0.72, 0.42)
		l.omni_range = 7.5
		l.light_energy = 1.5
		root.add_child(l)
		var lamp := Node3D.new()
		lamp.position = at
		var body := _tool()
		_box(body, Vector3.ZERO, Vector3(0.14, 0.2, 0.14))
		var glow := StandardMaterial3D.new()
		glow.albedo_color = Color(1, 0.75, 0.4)
		glow.emission_enabled = true
		glow.emission = Color(1, 0.62, 0.25)
		glow.emission_energy_multiplier = 2.0
		_mesh(lamp, body, glow)
		var frame := _tool()
		_box(frame, Vector3(0, 0.13, 0), Vector3(0.2, 0.05, 0.2))
		_box(frame, Vector3(0, -0.13, 0), Vector3(0.2, 0.05, 0.2))
		_box(frame, Vector3(0, 0.24, 0), Vector3(0.03, 0.2, 0.03))
		_mesh(lamp, frame, wood)
		root.add_child(lamp)
	return root

static func _pane(root: Node3D, at: Vector3, size: Vector2, yaw: float, tilt: float) -> void:
	var holder := Node3D.new()
	holder.position = at
	holder.rotation = Vector3(tilt, yaw, 0)
	root.add_child(holder)
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.material_override = Catalog.glass()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)
	var st := _tool()   # Sprossen
	_box(st, Vector3.ZERO, Vector3(0.045, size.y, 0.05))
	for y in [-0.17, 0.17]:
		_box(st, Vector3(0, y * size.y, 0), Vector3(size.x, 0.045, 0.05))
	_mesh(holder, st, ShipLook.plain())
