class_name Building
## Hausbau im Raster von 3 m. Ein Boden steht frei im Gelände, alles andere rastet an vorhandenen Teilen ein.

## Alle Plätze, an die ein Bauteil passt: [Ort, Drehung, Nummer des Teils, an dem es hängt]
static func places(things: Dictionary, type: String, near: Vector3) -> Array:
	var slot: String = Catalog.THINGS[type].slot
	var out := []
	for t in things.values():
		if t.def.kind != "build" or t.position.distance_to(near) > 12.0:
			continue
		var xf := Transform3D(Basis(Vector3.UP, t.rotation.y), t.position)
		var put := func(p: Vector3, turn: float) -> void: out.append([xf * p, wrapf(t.rotation.y + turn, -PI, PI), t.id])
		match [t.def.slot, slot]:
			["floor", "floor"]:
				for k in 4:
					put.call(Vector3(0, 0, Catalog.CELL).rotated(Vector3.UP, k * PI / 2), 0.0)
			["floor", "wall"]:
				for k in 4:
					put.call(Vector3(0, 0.1, Catalog.CELL / 2).rotated(Vector3.UP, k * PI / 2), k * PI / 2)
			["floor", "stairs"]:
				for k in 4:
					put.call(Vector3(0, 0.1, 0), k * PI / 2)
			["wall", "wall"]:
				put.call(Vector3(0, Catalog.WALL_H, 0), 0.0)
			["wall", "gable"]:
				for k in 2:
					put.call(Vector3(0, Catalog.WALL_H - 0.1, 0), k * PI)
			["wall", "floor"]:   # Decke oder oberes Stockwerk, auf beiden Seiten der Wand
				for s in [-1.5, 1.5]:
					put.call(Vector3(0, Catalog.WALL_H - 0.1, s), 0.0)
			["wall", "roof"]:
				for s in [-1.5, 1.5]:
					for k in 4:
						put.call(Vector3(0, Catalog.WALL_H - 0.1, s), k * PI / 2)
			["roof", "roof"]:
				put.call(Vector3(Catalog.CELL, 0, 0), 0.0)
				put.call(Vector3(-Catalog.CELL, 0, 0), 0.0)
				put.call(Vector3(0, 0, -Catalog.CELL), PI)
				put.call(Vector3(0, Catalog.ROOF_H, -Catalog.CELL), 0.0)
	return out

static func taken(things: Dictionary, type: String, pos: Vector3) -> bool:
	var slot: String = Catalog.THINGS[type].slot
	for t in things.values():
		if t.def.kind == "build" and t.def.slot == slot and t.position.distance_to(pos) < 0.5:
			return true
	return false

## Platz zum Blick: der eingerastete Platz, der dem Sehstrahl am nächsten liegt, sonst freier Boden.
static func aim(game: Game, type: String, from: Vector3, dir: Vector3, hit: Vector3, yaw: float) -> Dictionary:
	var mid := Vector3.UP * float(Catalog.THINGS[type].mid)
	var best := 1.7
	var out := {}
	for c in places(game.things, type, from):
		var m: Vector3 = c[0] + mid
		var along := (m - from).dot(dir)
		if along < 0.4 or along > 8.5:
			continue
		var s := (from + dir * along).distance_to(m) + along * 0.06 + absf(angle_difference(c[1], yaw)) * 0.12
		if s < best and not taken(game.things, type, c[0]):
			best = s
			out = {"pos": c[0], "yaw": c[1], "parent": c[2]}
	if out.is_empty():
		var p := hit
		if type == "h_floor":
			p.y = _ground(game, hit, yaw)[1] + 0.02
		out = {"pos": p, "yaw": yaw, "parent": 0}
	return out

## Platz für eine Hängematte: zwischen zwei parallelen Wänden, die sich gegenüberstehen. Nimmt das Paar, dessen Mitte near am nächsten ist.
static func hang(game: Game, near: Vector3, yaw: float) -> Dictionary:
	var walls := []
	for t in game.things.values():
		if t.type == "h_wall" and t.position.distance_to(near) < 9.0:
			walls.append(t)
	var best := 3.0
	var out := {"pos": near, "yaw": yaw, "parent": 0, "why": "Eine Hängematte braucht zwei Wände, die sich gegenüberstehen."}
	for i in walls.size():
		for k in range(i + 1, walls.size()):
			var a: Vector3 = walls[i].position
			var d: Vector3 = walls[k].position - a
			var n := Vector3(sin(walls[i].rotation.y), 0, cos(walls[i].rotation.y))
			var gap := absf(d.dot(n))
			if absf(d.y) > 0.1 or (d - n * d.dot(n)).length() > 0.4 or gap < Catalog.HANG_MIN \
					or absf(sin(walls[i].rotation.y - walls[k].rotation.y)) > 0.05:
				continue
			var mid := a + d / 2.0
			var far := Vector2(mid.x - near.x, mid.z - near.z).length() + absf(mid.y + 0.9 - near.y) * 0.4
			if far > best:
				continue
			if gap > Catalog.HANG_MAX:
				if out.parent == 0:
					out.why = "Die Wände stehen zu weit auseinander."
				continue
			best = far
			out = {"pos": mid + Vector3.UP * Catalog.HANG_H, "yaw": atan2(-d.z, d.x), "parent": walls[i].id, "why": "",
				"data": {"len": gap - 0.16, "walls": [walls[i].id, walls[k].id]}}
	if out.why == "":
		for t in game.things.values():
			var q: Vector3 = t.position - out.pos
			if Vector2(q.x, q.z).length() < 1.3 and absf(q.y + 0.6) < 1.0 and (t.def.kind in ["fire", "desk", "hammock"] or t.type == "h_stairs"):
				out.why = "%s ist im Weg." % t.def.name
	return out

static func _ground(game: Game, p: Vector3, yaw: float) -> Array:
	var lo := 1e9
	var hi := -1e9
	for c in [Vector3(-1.5, 0, -1.5), Vector3(1.5, 0, -1.5), Vector3(1.5, 0, 1.5), Vector3(-1.5, 0, 1.5), Vector3.ZERO]:
		var q: Vector3 = p + c.rotated(Vector3.UP, yaw)
		var h := game.terrain.height(q.x, q.z)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	return [lo, hi]

## Leer, wenn hier gebaut werden darf, sonst der Grund. Prüft der Server noch einmal.
static func check(game: Game, type: String, pos: Vector3, yaw: float, parent: int, who: Vector3) -> String:
	if pos.distance_to(who) > 9.0:
		return "Zu weit weg."
	if taken(game.things, type, pos):
		return "Hier steht schon ein Teil."
	if parent != 0:
		var fits := false
		for c in places(game.things, type, pos):
			if c[2] == parent and c[0].distance_to(pos) < 0.05 and absf(angle_difference(c[1], yaw)) < 0.02:
				fits = true
		if not fits:
			return "Das Teil passt hier nicht."
	elif type != "h_floor":
		return {"stairs": "Eine Treppe braucht einen Boden.", "wall": "Eine Wand braucht einen Boden."}.get(Catalog.THINGS[type].slot, "Das braucht eine Wand darunter.")
	if type == "h_floor":
		var g := _ground(game, pos, yaw)
		if parent == 0 and (g[1] - g[0] > 1.7 or absf(pos.y - g[1]) > 0.3):
			return "Hier ist es zu steil."
		if g[1] > pos.y + 0.35:
			return "Der Hang ist im Weg."
		if parent == 0 and g[0] < Terrain.WATER + 0.25:
			return "Zu nah am Wasser."
		if pos.y - g[0] < 2.0:
			for t in game.things.values():
				if t.def.kind in ["node", "spring", "fire", "ship", "chest"] and not t.def.has("soft"):
					var d: Vector3 = (t.position - pos).rotated(Vector3.UP, -yaw)
					var r := 6.0 if t.def.kind == "ship" else (1.2 if t.def.kind == "spring" else 0.35)
					if absf(d.x) < 1.5 + r and absf(d.z) < 1.5 + r and absf(d.y) < 4.0:
						return "%s steht im Weg." % t.def.name
	return ""
