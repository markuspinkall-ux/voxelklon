class_name Catalog
## Alle Spielwerte an einer Stelle: Bauteile, Fundsachen, Waffen, Gegner.
## "model" ist eine Datei in models/, wahlweise mit "#Knoten" für ein Teil daraus.
## Modelle werden auf "size" skaliert, ein Tausch der GLB-Datei genügt also.

const L_PROP := 1
const L_STRUCT := 2
const L_PLAYER := 4
const L_ALIEN := 8
const L_PICKUP := 16
const L_TERRAIN := 32
const SOLID := L_PROP | L_STRUCT | L_TERRAIN

const RES := {"stone": "Stein", "wood": "Holz", "scrap": "Schrott",
	"wall_a": "Wandteil schmal", "wall_b": "Wandteil breit", "wall_c": "Wandteil hoch", "wall_d": "Wandteil mittel", "rocket": "Raketenturm"}

const FULL_WALL := [[Vector3(0, 1.3, 0), Vector3(3, 2.6, 0.5)]]

const THINGS := {
	# Rohstoffquellen, mit der Spitzhacke abbauen
	"tree_a": {"kind": "node", "name": "Baum", "model": "trees#tree_a", "hp": 7, "gives": "wood", "amount": 2, "col": [[Vector3(0, 1.5, 0), Vector3(0.7, 3, 0.7)]]},
	"tree_b": {"kind": "node", "name": "Baum", "model": "trees#tree_b", "hp": 5, "gives": "wood", "amount": 2, "col": [[Vector3(0, 1.5, 0), Vector3(0.45, 3, 0.45)]]},
	"tree_c": {"kind": "node", "name": "Baum", "model": "trees#tree_c", "hp": 4, "gives": "wood", "amount": 2, "col": [[Vector3(0, 1.5, 0), Vector3(0.4, 3, 0.4)]]},
	"rock": {"kind": "node", "name": "Steinhaufen", "model": "rock", "hp": 7, "gives": "stone", "amount": 3, "col": [[Vector3(0, 0.42, 0), Vector3(2.1, 0.85, 1.9)]]},
	# Autowracks: Deckung und Schrott. "area" ist die belegte Fläche
	"car_a": {"kind": "node", "name": "Autowrack", "model": "wrecks#car_a", "hp": 10, "gives": "scrap", "amount": 2, "area": Vector3(1.9, 1.4, 4.3), "col": [[Vector3(0, 0.5, 0), Vector3(1.8, 0.9, 4.2)], [Vector3(0, 1.1, 0.2), Vector3(1.5, 0.5, 2.1)]]},
	"car_b": {"kind": "node", "name": "Autowrack", "model": "wrecks#car_b", "hp": 10, "gives": "scrap", "amount": 2, "area": Vector3(1.8, 1.4, 3.9), "col": [[Vector3(0, 0.5, 0), Vector3(1.7, 0.9, 3.8)], [Vector3(0, 1.1, 0.4), Vector3(1.4, 0.5, 2.4)]]},
	"car_c": {"kind": "node", "name": "Autowrack", "model": "wrecks#car_c", "hp": 10, "gives": "scrap", "amount": 2, "area": Vector3(1.9, 1.8, 4.6), "col": [[Vector3(0, 0.55, 0), Vector3(1.8, 1.0, 4.5)], [Vector3(0, 1.4, 0.45), Vector3(1.6, 0.75, 3.2)]]},
	"car_d": {"kind": "node", "name": "Autowrack", "model": "wrecks#car_d", "hp": 10, "gives": "scrap", "amount": 2, "area": Vector3(2.0, 1.7, 5.1), "col": [[Vector3(0, 0.55, 0), Vector3(1.9, 1.0, 5.0)], [Vector3(0, 1.35, -0.3), Vector3(1.6, 0.6, 1.8)]]},
	"car_e": {"kind": "node", "name": "Autowrack", "model": "wrecks#car_e", "hp": 10, "gives": "scrap", "amount": 2, "area": Vector3(1.9, 1.6, 3.9), "col": [[Vector3(0, 0.55, 0), Vector3(1.8, 0.9, 3.8)], [Vector3(0, 1.25, 0.4), Vector3(1.5, 0.65, 2.0)]]},
	"car_f": {"kind": "node", "name": "Autowrack", "model": "wrecks#car_f", "hp": 10, "gives": "scrap", "amount": 2, "area": Vector3(1.9, 1.4, 4.4), "col": [[Vector3(0, 0.5, 0), Vector3(1.8, 0.9, 4.3)], [Vector3(0, 1.1, 0.5), Vector3(1.5, 0.5, 2.9)]]},
	# Fundsachen
	"p_stone": {"kind": "pickup", "name": "Stein", "model": "stone", "size": Vector3(0.42, 0.28, 0.4), "gives": "stone", "amount": 2},
	"p_wood": {"kind": "pickup", "name": "Holz", "model": "log", "gives": "wood", "amount": 3},
	"p_scrap": {"kind": "pickup", "name": "Schrott", "model": "scrap", "gives": "scrap", "amount": 3},
	"p_ammo": {"kind": "pickup", "name": "Munition", "model": "ammo", "gives": "ammo", "amount": 1},
	"p_medkit": {"kind": "pickup", "name": "Verbandskasten", "model": "medkit", "gives": "heal", "amount": 60},
	"p_pistol": {"kind": "pickup", "name": "Pistole", "model": "pistol", "gives": "pistol", "amount": 1, "lift": 0.25, "zoom": 1.5},
	"p_shotgun": {"kind": "pickup", "name": "Schrotflinte", "model": "shotgun", "gives": "shotgun", "amount": 1, "lift": 0.25, "zoom": 1.3},
	"p_rifle": {"kind": "pickup", "name": "Sturmgewehr", "model": "rifle", "gives": "rifle", "amount": 1, "lift": 0.25, "zoom": 1.3},
	"p_industrial": {"kind": "pickup", "name": "Industriepistole", "model": "industrial", "gives": "industrial", "amount": 1, "lift": 0.3, "zoom": 1.5},
	"p_cyborg": {"kind": "pickup", "name": "Cyborg-Gewehr", "model": "cyborg", "gives": "cyborg", "amount": 1, "lift": 0.35, "zoom": 1.2},
	"p_scifi": {"kind": "pickup", "name": "Strahlengewehr", "model": "scifi", "gives": "scifi", "amount": 1, "lift": 0.3, "zoom": 1.2},
	"p_missile_turret": {"kind": "pickup", "name": "Raketenturm", "model": "missile_turret", "size": Vector3(0.92, 0.755, 0.95), "gives": "rocket", "amount": 1},
	"p_wall_a": {"kind": "pickup", "name": "Wandteil schmal", "model": "found_walls#wall_a", "gives": "wall_a", "amount": 1, "lean": true},
	"p_wall_b": {"kind": "pickup", "name": "Wandteil breit", "model": "found_walls#wall_b", "gives": "wall_b", "amount": 1, "lean": true},
	"p_wall_c": {"kind": "pickup", "name": "Wandteil hoch", "model": "found_walls#wall_c", "gives": "wall_c", "amount": 1, "lean": true},
	"p_wall_d": {"kind": "pickup", "name": "Wandteil mittel", "model": "found_walls#wall_d", "gives": "wall_d", "amount": 1, "lean": true},
	# Bauteile. "wall": Enden rasten aneinander ein, Stapeln und Anbringen möglich
	"stone_wall": {"kind": "build", "name": "Steinwand", "model": "stone_wall", "size": Vector3(3, 2.6, 0.5), "hp": 500, "cost": {"stone": 6}, "wall": true, "textured": true, "col": FULL_WALL},
	"slit_wall": {"kind": "build", "name": "Schießscharte", "model": "slit_wall", "size": Vector3(3, 2.6, 0.5), "hp": 420, "cost": {"stone": 5}, "wall": true, "textured": true, "col": [
		[Vector3(0, 0.6, 0), Vector3(3, 1.2, 0.5)], [Vector3(0, 2.3, 0), Vector3(3, 0.6, 0.5)],
		[Vector3(-1.05, 1.6, 0), Vector3(0.9, 0.8, 0.5)], [Vector3(1.05, 1.6, 0), Vector3(0.9, 0.8, 0.5)]]},
	"wood_wall": {"kind": "build", "name": "Holzwand", "model": "wood_wall", "size": Vector3(3, 2.6, 0.2), "hp": 220, "cost": {"wood": 4}, "wall": true, "col": [[Vector3(0, 1.3, 0), Vector3(3, 2.6, 0.2)]]},
	"gate": {"kind": "build", "name": "Tor", "model": "gate", "size": Vector3(3, 2.6, 0.3), "hp": 320, "cost": {"wood": 6, "scrap": 2}, "wall": true, "door": true, "col": [
		[Vector3(-1.4, 1.3, 0), Vector3(0.2, 2.6, 0.3)], [Vector3(1.4, 1.3, 0), Vector3(0.2, 2.6, 0.3)],
		[Vector3(0, 2.5, 0), Vector3(3, 0.2, 0.3)], [Vector3(0, 1.2, 0), Vector3(2.6, 2.4, 0.16)]]},
	"ramp": {"kind": "build", "name": "Schützenpodest", "model": "ramp", "size": Vector3(1.8, 1.4, 3.4), "hp": 200, "cost": {"wood": 6}, "ramp": true},
	"spikes": {"kind": "build", "name": "Stachelfalle", "model": "spikes", "size": Vector3(2, 0.6, 2), "hp": 200, "cost": {"wood": 3, "scrap": 2}, "trap": true},
	"turret": {"kind": "build", "name": "Geschützturm", "model": "turret", "size": Vector3(1, 1.7, 1), "hp": 260, "cost": {"scrap": 12, "stone": 4}, "shot": {"range": 24.0, "cool": 0.4, "dmg": 13.0, "eye": 1.4}, "col": [[Vector3(0, 0.25, 0), Vector3(1, 0.5, 1)], [Vector3(0, 1.0, 0), Vector3(0.5, 1.2, 0.6)]]},
	"missile_turret": {"kind": "build", "name": "Raketenturm", "model": "missile_turret", "size": Vector3(1.83, 1.51, 1.9), "hp": 420, "cost": {"rocket": 1}, "found": true, "shot": {"range": 50.0, "cool": 2.6, "dmg": 85.0, "eye": 1.2, "radius": 3.5}, "col": [[Vector3(0, 0.3, 0), Vector3(1.5, 0.6, 1.5)], [Vector3(0, 1.0, 0), Vector3(1.5, 0.9, 1.2)]]},
	"wall_a": {"kind": "build", "name": "Wandteil schmal", "model": "found_walls#wall_a", "size": Vector3(1.59, 2.1, 0.2), "hp": 260, "cost": {"wall_a": 1}, "wall": true, "found": true, "col": [[Vector3(0, 1.05, 0), Vector3(1.59, 2.1, 0.2)]]},
	"wall_b": {"kind": "build", "name": "Wandteil breit", "model": "found_walls#wall_b", "size": Vector3(4.18, 2.58, 0.22), "hp": 480, "cost": {"wall_b": 1}, "wall": true, "found": true, "col": [[Vector3(0, 1.05, 0), Vector3(4.18, 2.1, 0.22)]]},
	"wall_c": {"kind": "build", "name": "Wandteil hoch", "model": "found_walls#wall_c", "size": Vector3(2.13, 2.86, 0.2), "hp": 360, "cost": {"wall_c": 1}, "wall": true, "found": true, "col": [[Vector3(0, 1.25, 0), Vector3(2.13, 2.5, 0.2)]]},
	"wall_d": {"kind": "build", "name": "Wandteil mittel", "model": "found_walls#wall_d", "size": Vector3(3.02, 2.2, 0.2), "hp": 360, "cost": {"wall_d": 1}, "wall": true, "found": true, "col": [[Vector3(0, 0.95, 0), Vector3(3.02, 1.9, 0.2)]]},
}

const BUILD_BAR := ["stone_wall", "slit_wall", "wood_wall", "gate", "ramp", "spikes", "turret", "missile_turret", "wall_a", "wall_b", "wall_c", "wall_d"]

const WEAPON_ORDER := ["pick", "pistol", "shotgun", "rifle", "industrial", "cyborg", "scifi"]
const WEAPONS := {
	"pick": {"name": "Spitzhacke", "dmg": 34.0, "rate": 0.5, "range": 3.4},
	"pistol": {"name": "Pistole", "dmg": 32.0, "rate": 0.2, "range": 90.0, "mag": 12, "reload": 1.2, "pellets": 1, "spread": 0.006, "kick": 0.02, "pack": 24, "pos": Vector3(0.2, -0.19, -0.5), "muzzle": Vector3(0, 0.05, -0.2)},
	"shotgun": {"name": "Schrotflinte", "dmg": 14.0, "rate": 0.8, "range": 40.0, "mag": 6, "reload": 2.2, "pellets": 9, "spread": 0.05, "kick": 0.06, "pack": 12, "pos": Vector3(0.2, -0.22, -0.56), "muzzle": Vector3(0, 0.05, -0.68)},
	"rifle": {"name": "Sturmgewehr", "dmg": 24.0, "rate": 0.1, "range": 110.0, "mag": 30, "reload": 1.9, "pellets": 1, "spread": 0.014, "kick": 0.012, "pack": 60, "auto": true, "pos": Vector3(0.2, -0.22, -0.56), "muzzle": Vector3(0, 0.045, -0.6)},
	"industrial": {"name": "Industriepistole", "dmg": 62.0, "rate": 0.38, "range": 90.0, "mag": 8, "reload": 1.5, "pellets": 1, "spread": 0.005, "kick": 0.045, "pack": 16, "pos": Vector3(0.21, -0.18, -0.58), "muzzle": Vector3(0, 0.06, -0.22)},
	"cyborg": {"name": "Cyborg-Gewehr", "dmg": 15.0, "rate": 0.24, "range": 55.0, "mag": 18, "reload": 2.3, "pellets": 3, "spread": 0.022, "kick": 0.02, "pack": 36, "auto": true, "trace": Color(1, 0.55, 0.15), "pos": Vector3(0.27, -0.27, -0.85), "muzzle": Vector3(0, 0.06, -0.6)},
	"scifi": {"name": "Strahlengewehr", "dmg": 130.0, "rate": 1.0, "range": 160.0, "mag": 5, "reload": 2.4, "pellets": 1, "spread": 0.001, "kick": 0.05, "pack": 10, "trace": Color(0.35, 0.95, 1), "pos": Vector3(0.24, -0.25, -0.82), "muzzle": Vector3(0, 0.08, -0.62)},
}

const ALIEN_ORDER := ["runner", "shooter", "brute"]
const ALIENS := {
	"runner": {"model": "monster", "hp": 95.0, "speed": 4.7, "dmg": 11.0, "wall_dmg": 15.0, "rate": 0.9, "reach": 1.3, "radius": 0.4, "height": 1.7, "tint": Color(1, 1, 1)},
	"shooter": {"model": "alien_shooter", "hp": 75.0, "speed": 3.1, "dmg": 11.0, "wall_dmg": 16.0, "rate": 1.9, "reach": 20.0, "radius": 0.4, "height": 1.8, "ranged": true, "tint": Color(1, 1, 1)},
	"brute": {"model": "monster", "hp": 560.0, "speed": 2.5, "dmg": 34.0, "wall_dmg": 75.0, "rate": 1.4, "reach": 1.9, "radius": 0.75, "height": 2.9, "tint": Color(1.0, 0.45, 0.38)},
}

const CORE_HP := 2500.0
const PLAYER_HP := 100.0
## Steht in der Basis und muss überleben
const CORE_SIZE := Vector3(2.0, 1.5, 1.2)

## Kleine Ruinen aus Mauerstücken: [von, bis, Höhe am Anfang, Höhe am Ende].
## Dieselben Daten bauen Modell und Kollision.
const RUIN_THICK := 0.5
const RUINS := {
	"ruin_s": [
		[Vector2(-3, -2.5), Vector2(3, -2.5), 2.6, 1.6], [Vector2(-3, -2.5), Vector2(-3, 2.5), 2.6, 1.0],
		[Vector2(3, -2.5), Vector2(3, 0), 1.6, 0.8]],
}
## Gebäude, in denen eine Partie starten kann. Kollision kommt aus dem Knoten
## "col-colonly" der GLB, siehe tools/prepare_models.mjs.
## Eingang: [aussen, innen] vor der Drehung. Entlang dieser Linie bleibt der Weg frei.
const BASES := {
	"ruin_church": [Vector2(11.5, 0.5), Vector2(4.5, 0.5)],
	"ruin_kiltenanlea": [Vector2(0.5, 8.5), Vector2(0.5, 2.5)],
}

## Kollisionskästen [Mitte, Grösse] fester Gebäude
static func prop_boxes(kind: String) -> Array:
	match kind:
		"hut":
			return [[Vector3(0, 1.25, -1.9), Vector3(4.2, 2.6, 0.2)], [Vector3(-2.05, 1.25, 0), Vector3(0.2, 2.6, 4)],
				[Vector3(2.05, 1.25, -0.8), Vector3(0.2, 2.6, 2.4)], [Vector3(0, 2.65, 0), Vector3(4.8, 0.2, 4.6)]]
		"generator":
			return [[Vector3(0, 0.75, 0), CORE_SIZE]]
		"well":
			return [[Vector3(0, 0.45, 0), Vector3(2, 0.9, 2)]]
		"tractor":
			return [[Vector3(0, 0.9, -0.3), Vector3(1.8, 1.8, 3)]]
	var out := []
	for w in RUINS[kind]:
		# In Stücken von rund einem Meter, damit die schräge Mauerkrone passt
		var a: Vector2 = w[0]
		var b: Vector2 = w[1]
		var n := maxi(1, roundi(a.distance_to(b)))
		for i in n:
			var c := a.lerp(b, (i + 0.5) / n)
			var h := lerpf(w[2], w[3], (i + 0.5) / n)
			var l := a.distance_to(b) / n
			out.append([Vector3(c.x, h / 2, c.y), Vector3(l, h, RUIN_THICK) if absf(b.x - a.x) > 0.01 else Vector3(RUIN_THICK, h, l)])
	return out

static func scene(model: String) -> Node3D:
	var parts := model.split("#")
	var path := "res://models/%s.glb" % parts[0]
	var root: Node3D = load(path).instantiate()
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i) as BaseMaterial3D
			# Selbst gebaute Modelle tragen ihre Farben in den Eckpunkten
			if mat and mat.albedo_texture == null and mi.mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR:
				mat.vertex_color_use_as_albedo = true
	if parts.size() == 1:
		return root
	var part: Node3D = root.find_child(parts[1], true, false)
	if part == null:
		push_error("Teil %s fehlt in %s" % [parts[1], path])
		return root
	part.owner = null
	for c in part.find_children("*", "", true, false):
		c.owner = null
	part.get_parent().remove_child(part)
	root.free()
	var holder := Node3D.new()
	holder.add_child(part)
	return holder

static func bounds(n: Node, xf := Transform3D.IDENTITY) -> AABB:
	var out := AABB()
	var first := true
	if n is MeshInstance3D:
		out = xf * n.get_aabb()
		first = false
	for c in n.get_children():
		if c is Node3D:
			var b := bounds(c, xf * c.transform)
			if b.size != Vector3.ZERO:
				out = b if first else out.merge(b)
				first = false
	return out

## Modell auf Zielgrösse bringen, Unterkante auf 0, mittig.
static func fitted(model: String, size: Vector3) -> Node3D:
	var n := scene(model)
	var b := bounds(n)
	var s := size / b.size
	# Kleine Abweichungen nicht verzerren
	for i in 3:
		if absf(s[i] - 1.0) < 0.35 and size.length() > 1.0:
			s[i] = 1.0
	var c := b.get_center()
	var holder := Node3D.new()
	holder.add_child(n)
	n.scale = s
	if not s.is_equal_approx(Vector3.ONE):
		n.position = -Vector3(c.x, b.position.y, c.z) * s
	return holder

static func cost_text(cost: Dictionary) -> String:
	var p := []
	for k in cost:
		p.append("%d %s" % [cost[k], RES[k]])
	return ", ".join(p)
