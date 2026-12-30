class_name Building
## Hausbau im Raster von 3 m. Ein Boden steht frei im Gelände, alles andere rastet an vorhandenen Teilen ein.
## Wo das Raster nicht aufgeht, passen sich Wand, Boden und Dach in der Größe an, siehe Fit.

## Alle Plätze, an die ein Bauteil passt: [Ort, Drehung, Nummer des Teils, an dem es hängt]
static func places(things: Dictionary, type: String, near: Vector3) -> Array:
	var slot: String = Catalog.THINGS[type].slot
	var out := []
	for t in things.values():
		if t.def.kind != "build" or t.position.distance_to(near) > 12.0 or (slot != "stone" and Fit.fitted(t)):
			continue
		var xf := Transform3D(Basis(Vector3.UP, t.rotation.y), t.position)
		var put := func(p: Vector3, turn: float) -> void: out.append([xf * p, wrapf(t.rotation.y + turn, -PI, PI), t.id])
		match [t.def.slot, slot]:
			["pier","pier"]:
				for k in 4:
					put.call(Vector3(0,0,Catalog.CELL).rotated(Vector3.UP,k*PI/2),0.0)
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
			["wall", "stone"]:   # auf der Seite, von der man schaut
				if t.type == Catalog.THINGS[type].on:
					for k in 2:
						put.call(Vector3.ZERO, k * PI)
			["gable", "stone"]:
				if t.type == Catalog.THINGS[type].get("on", ""):
					put.call(Vector3.ZERO, 0.0)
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
			["roof", "floor"]:   # flacher First zwischen zwei Dächern
				put.call(Vector3(0, 2.17, -Catalog.CELL), 0.0)
			["roof", "roof"]:
				put.call(Vector3(Catalog.CELL, 0, 0), 0.0)
				put.call(Vector3(-Catalog.CELL, 0, 0), 0.0)
				put.call(Vector3(0, 0, -Catalog.CELL), PI)
				put.call(Vector3(0, Catalog.ROOF_H, -Catalog.CELL), 0.0)
	return out

## near: so nah am selben Platz gilt er als besetzt
static func taken(things: Dictionary, type: String, pos: Vector3, yaw: float, near := 0.5) -> bool:
	var slot: String = Catalog.THINGS[type].slot
	for t in things.values():
		if t.def.kind == "build" and t.def.slot == slot and t.position.distance_to(pos) < near and (slot != "stone" or _covers(t, type, yaw)):
			return true
	return false

## Verträgt sich eine neue Schicht nicht mit der vorhandenen? Jede Seite der Wand zählt für sich.
## Über einer halbhohen Steinwand darf das Holz verputzt sein.
static func _covers(t: Thing, type: String, yaw: float) -> bool:
	if absf(angle_difference(t.rotation.y, yaw)) > 1.0 and not t.def.has("solid"):
		return false
	var other := t.type if type in Catalog.CLAYS else type
	return (t.type in Catalog.CLAYS) == (type in Catalog.CLAYS) or not other.ends_with("_low")

## Platz zum Blick: eine Lücke, in die sich das Teil einpasst, sonst der eingerastete Platz, der dem Sehstrahl am
## nächsten liegt, sonst freier Boden. seen: Entfernung bis zum ersten Hindernis
static func aim(game: Game, type: String, from: Vector3, dir: Vector3, hit: Vector3, yaw: float, seen := 7.0) -> Dictionary:
	if type in Palisade.TYPES:return Palisade.aim(game,type,from,dir,hit,yaw)
	if type=="h_pier":
		var dock := snap(game,type,from,dir,yaw)
		if not dock.is_empty():
			return dock
		var far := clampf((PIER_Y-from.y)/dir.y,1.0,7.0) if dir.y<-.02 else 4.5
		var p := from+dir*far
		p.y=PIER_Y
		return {"pos":p,"yaw":yaw,"parent":0}
	var fits := Fit.bends(type)
	if fits != "":
		var gap := Fit.find(game.things, fits, from, dir, seen)
		if not gap.is_empty():
			return _gable(game.things, fits, gap)
	var out := snap(game, type, from, dir, yaw)
	if out.is_empty():
		var p := hit
		if type == "h_floor":
			p.y = _ground(game, hit, yaw)[1] + 0.02
		return {"pos": p, "yaw": yaw, "parent": 0}
	if fits == type or type in ["h_doorway", "h_window"]:
		var rest := Fit.trim(game.things, type, out)
		if not rest.is_empty() and fits == type:
			rest["type"] = type
			return rest
		if not rest.is_empty() and Fit.area(rest.fit) < 6.6:
			out["why"] = "Für %s ist hier zu wenig Platz. Nimm eine Wand, sie passt sich an." % ("eine Tür" if type == "h_doorway" else "ein Fenster")
	return out

static func snap(game: Game, type: String, from: Vector3, dir: Vector3, yaw: float, best := 1.7) -> Dictionary:
	var mid := Vector3.UP * float(Catalog.THINGS[type].mid)
	var out := {}
	for c in places(game.things, type, from):
		var m: Vector3 = c[0] + mid
		var along := (m - from).dot(dir)
		if along < 0.4 or along > 8.5:
			continue
		var s := (from + dir * along).distance_to(m) + along * 0.06 + absf(angle_difference(c[1], yaw)) * 0.12
		if s < best and not taken(game.things, type, c[0], c[1], 0.06 if Fit.bends(type) == type else 0.5):
			best = s
			out = {"pos": c[0], "yaw": c[1], "parent": c[2]}
	return out

## Hat die Lücke genau die Form eines Giebels, kommt ein richtiger Giebel hinein
static func _gable(things: Dictionary, type: String, gap: Dictionary) -> Dictionary:
	gap["type"] = type
	if Fit.kind(type) == "wall" and absf(Fit.area(gap.fit) - 3.15) < 0.45:
		var whole := {"h_wall": "h_gable", "h_clay_fill": "h_clay_gable"}
		for c in places(things, whole[type], gap.pos):
			if c[0].distance_to(gap.pos + Vector3.DOWN * 0.1) > 0.06 or absf(sin(c[1] - gap.yaw)) > 0.02:
				continue
			var side := signf(cos(c[1] - gap.yaw))
			var line := PackedVector2Array([Vector2(-1.5 * side, -0.1), Vector2(1.5 * side, -0.1), Vector2(-1.5 * side, 2.0)])
			if Fit.area(Fit.common(gap.fit, line)) > 2.75 and not taken(things, whole[type], c[0], c[1]):
				return {"pos": c[0], "yaw": c[1], "parent": c[2], "type": whole[type]}
	return gap

## Stein oder Lehm für die Wand, die man anschaut, auf der Seite, auf der man steht. Leer, wenn der Blick keine Wand trifft
static func cover(game: Game, kinds: Array, from: Vector3, look: Node) -> Dictionary:
	if not is_instance_valid(look) or not look is Thing or look.def.kind != "build":
		return {}
	var wall: Thing = game.things.get(look.parent_id) if look.def.slot == "stone" else look
	if wall == null:
		return {}
	var out := {}
	for t in kinds:
		if Catalog.THINGS[t].get("on", "") == wall.type:
			var front: bool = wall.to_local(from).z >= 0.0 or t == "h_clay_cover"
			out = {"type": t, "pos": wall.position, "yaw": wrapf(wall.rotation.y + (0.0 if front else PI), -PI, PI), "parent": wall.id}
			if Fit.fitted(wall):
				out["fit"] = layer(wall, out.yaw)
				if Catalog.THINGS[t].has("top") and Fit.area(Fit.cut(out.fit, Vector2(0, -1), -Catalog.THINGS[t].top)) < 0.05:
					out["why"] = "Dieses Stück sitzt zu weit oben für eine halbhohe Steinwand."
	if out.is_empty():
		if wall.type in Catalog.CLAYS:
			return {"type": kinds[0], "pos": wall.position, "yaw": wall.rotation.y, "parent": wall.id, "why": "Hier ist schon Lehm."}
		return {}
	for t in game.things.values():
		if t.parent_id == wall.id and t.def.slot == "stone" and _covers(t, out.type, out.yaw):
			out["why"] = "Hier ist schon Lehm." if t.type in Catalog.CLAYS else ("Hier steht schon eine Steinwand." if out.type in Catalog.STONES else "Auf einer hohen Steinwand hält kein Lehm.")
	return out

## Umriss der Schicht vor einem Passstück, von der Rückseite gespiegelt
static func layer(wall: Thing, yaw: float) -> PackedVector2Array:
	var line := Fit.shape(wall)
	if cos(yaw - wall.rotation.y) < 0.0:
		for i in line.size():
			line[i].x = -line[i].x
	return line

## Die Steinwand zum Blick: hoch oder halbhoch, um Tür und Fenster herum
static func stone(game: Game, from: Vector3, dir: Vector3, look: Node, low: bool, yaw: float) -> Dictionary:
	var end := "_low" if low else ""
	var kinds := ["h_stone" + end, "h_stone_door" + end, "h_stone_window" + end]
	var out := cover(game, kinds, from, look)
	if not out.is_empty():
		return out
	var best := 1.7
	for t in kinds:
		var a := snap(game, t, from, dir, yaw)
		if not a.is_empty():
			var m: Vector3 = a.pos + Vector3.UP * 1.3
			var d := (from + dir * (m - from).dot(dir)).distance_to(m)
			if d < best:
				best = d
				out = cover(game, kinds, from, game.things[a.parent])
	return out if not out.is_empty() else {"type": kinds[0], "pos": from + dir * 3.0 - Vector3.UP * 1.3, "yaw": yaw, "parent": 0}

## Lehm in der Hand: Putz für die angeschaute Holzwand, sonst Lehmwand oder Giebel für die offene Stelle. Leer: nichts davon
static func clay(game: Game, from: Vector3, dir: Vector3, look: Node, yaw: float, seen: float) -> Dictionary:
	if is_instance_valid(look):
		if not look is Thing or look.def.kind != "build" or game.foreign(look):
			return {}
	var gap := Fit.find(game.things, "h_clay_fill", from, dir, seen)
	if not gap.is_empty():
		return _gable(game.things, "h_clay_fill", gap)
	if is_instance_valid(look):
		return cover(game, Catalog.CLAYS, from, look)
	for t in ["h_clay_fill", "h_clay_gable"]:
		var a := snap(game, t, from, dir, yaw, 1.2)
		if not a.is_empty() and game.things[a.parent].position.distance_to(from) < 4.5:
			var rest := Fit.trim(game.things, t, a) if t == "h_clay_fill" else {}
			a = a if rest.is_empty() else rest
			a["type"] = t
			return a
	return {}

## Was fällt, wenn man ein Teil abreisst: [Nummern der Teile, neuer Halt der übrigen Teile].
## Was noch an einem anderen Teil Halt findet, bleibt stehen und hängt sich dort an.
static func fall(game: Game, tid: int) -> Array:
	var rest := {}
	var on := {}
	for t in game.things.values():
		if t.def.kind == "build" and t.id != tid:
			rest[t.id] = t
			on[t.id] = t.parent_id
	var out := [tid]
	var i := 0
	while i < out.size():
		for k in rest.values():
			if on[k.id] != out[i]:
				continue
			var hold := 0
			for id in (Fit.touching(rest, k) if Fit.fitted(k) and k.def.slot != "stone" else []):
				if not _hangs_on(on, id, k.id):
					hold = id
			for c in places(rest, k.type, k.position):
				if c[2] != k.id and c[0].distance_to(k.position) < 0.05 and not _hangs_on(on, c[2], k.id):
					hold = c[2]
			if hold != 0 or (k.type == "h_floor" and k.position.y - game.height(k.position.x, k.position.z) < 1.8) or (k.type == "h_pier" and _pier_ground(game,k.position,k.rotation.y,true) == ""):
				on[k.id] = hold
			else:
				rest.erase(k.id)
				out.append(k.id)
		i += 1
	return [out, on]

static func _hangs_on(on: Dictionary, a: int, b: int) -> bool:
	for i in 200:
		if a == b:
			return true
		if not on.has(a):
			return false
		a = on[a]
	return true

## Was beim Abreissen zurückkommt
static func refund(game: Game, list: Array) -> Dictionary:
	var out := {}
	for id in list:
		var cost := Fit.cost(game.things[id].type, Fit.shape(game.things[id]))
		for k in cost:
			out[k] = out.get(k, 0) + cost[k]
	return out

## Eine verstärkte Holzwand ist geschützt: Zuerst fällt der Stein oder Lehm davor.
static func target(game: Game, t: Thing) -> Thing:
	if t.def.get("slot", "") in ["wall", "gable"]:
		var out := t
		for k in game.things.values():
			if k.parent_id == t.id and k.def.slot == "stone" and not out.type in Catalog.STONES:
				out = k
		return out
	return t

## Platz für eine Hängematte: zwischen zwei parallelen Wänden, die sich gegenüberstehen. Nimmt das Paar, dessen Mitte near am nächsten ist.
static func hang(game: Game, near: Vector3, yaw: float) -> Dictionary:
	var walls := []
	for t in game.things.values():
		if t.type == "h_wall" and not Fit.fitted(t) and t.position.distance_to(near) < 9.0:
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
			if Vector2(q.x, q.z).length() < 1.3 and absf(q.y + 0.6) < 1.0 and (t.def.kind in ["fire", "desk", "furnace", "hammock"] or t.type == "h_stairs"):
				out.why = "%s ist im Weg." % t.def.name
	return out

static func _ground(game: Game, p: Vector3, yaw: float) -> Array:
	var lo := 1e9
	var hi := -1e9
	for c in [Vector3(-1.5, 0, -1.5), Vector3(1.5, 0, -1.5), Vector3(1.5, 0, 1.5), Vector3(-1.5, 0, 1.5), Vector3.ZERO]:
		var q: Vector3 = p + c.rotated(Vector3.UP, yaw)
		var h := game.height(q.x, q.z)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	return [lo, hi]

## Leer, wenn hier gebaut werden darf, sonst der Grund. Prüft der Server noch einmal.
## fit: Umriss eines Passstücks, das in seine Lücke schon eingepasst ist
static func check(game: Game, type: String, pos: Vector3, yaw: float, parent: int, who: Vector3, fit := PackedVector2Array()) -> String:
	if pos.distance_to(who) > 9.0:
		return "Zu weit weg."
	if type in Palisade.TYPES:
		return Palisade.check(game,pos,yaw) if parent==0 and fit.is_empty() else "Palisaden stehen frei im Gelände."
	if type=="h_pier":
		return _pier_check(game,pos,yaw,parent)
	if type=="h_floor":
		for t in game.things.values():
			if t.type=="h_pier" and absf(pos.y-t.position.y)<.3 and _pier_overlap(pos,yaw,t):
				return "Hier steht schon ein Bootssteg."
	if not fit.is_empty() and Catalog.THINGS[type].slot != "stone":
		return _floor_fits(game, pos, yaw, fit) if type == "h_floor" else ""
	if taken(game.things, type, pos, yaw):
		return "Hier steht schon ein Teil."
	if parent != 0:
		var fits := false
		for c in places(game.things, type, pos):
			if c[2] == parent and c[0].distance_to(pos) < 0.05 and absf(angle_difference(c[1], yaw)) < 0.02:
				fits = true
		if not fits:
			return "Das Teil passt hier nicht."
	elif Catalog.THINGS[type].has("clay"):
		return "Lehm hält an Holzwänden oder schließt eine offene Stelle im Haus."
	elif type != "h_floor":
		return {"stairs": "Eine Treppe braucht einen Boden.", "wall": "Eine Wand braucht einen Boden.", "stone": "Eine Steinwand braucht eine Holzwand, an der sie lehnt."}.get(Catalog.THINGS[type].slot, "Das braucht eine Wand darunter.")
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
				if t.def.kind in ["node", "spring", "fire", "furnace", "ship", "chest"] and not t.def.has("soft"):
					var d: Vector3 = (t.position - pos).rotated(Vector3.UP, -yaw)
					if t.def.kind == "ship":
						if ShipDeck.gap(t.position, t.rotation.y, pos) < 2.2:
							return "%s steht im Weg." % t.def.name
						continue
					var r := (1.2 if t.def.kind == "spring" else 0.35)
					if absf(d.x) < 1.5 + r and absf(d.z) < 1.5 + r and absf(d.y) < 4.0:
						return "%s steht im Weg." % t.def.name
	return ""

static func _floor_fits(game: Game, pos: Vector3, yaw: float, fit: PackedVector2Array) -> String:
	var f := Fit.frame("floor", pos, yaw)
	for p in fit:
		var q := Fit.deep(f, p)
		if game.height(q.x, q.z) > pos.y + 0.35:
			return "Der Hang ist im Weg."
	for t in game.things.values():
		if t.def.kind in ["node", "spring", "fire", "furnace", "chest"] and not t.def.has("soft") and absf(t.position.y - pos.y) < 2.0 and Fit.holds(fit, Fit.flat(f, t.position), 1.2 if t.def.kind == "spring" else 0.35):
			return "%s steht im Weg." % t.def.name
	return ""


const PIER_Y := .65

static func _pier_ground(game: Game,pos: Vector3,yaw: float,root: bool) -> String:
	var g := _ground(game,pos,yaw)
	if absf(pos.y-PIER_Y)>.045:
		return "Der Steg muss über dem Wasser liegen."
	if g[0]<PIER_Y-4.7:
		return "Hier ist das Wasser zu tief für die Holzpfähle."
	if g[1]>PIER_Y+.07:
		return "Der Hang ist im Weg."
	if root and g[1]<.28:
		return "Beginne am Ufer oder verlängere einen Steg."
	return ""

static func _pier_poly(pos: Vector3,yaw: float) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for c in [Vector3(-1.5,0,-1.5),Vector3(1.5,0,-1.5),Vector3(1.5,0,1.5),Vector3(-1.5,0,1.5)]:
		var q:Vector3=pos+c.rotated(Vector3.UP,yaw)
		poly.append(Vector2(q.x,q.z))
	return poly

static func _pier_overlap(pos: Vector3,yaw: float,t: Thing) -> bool:
	for p in Geometry2D.intersect_polygons(_pier_poly(pos,yaw),_pier_poly(t.position,t.rotation.y)):
		if absf(Fit.area(p))>.06:
			return true
	return false

static func _pier_check(game: Game,pos:Vector3,yaw:float,parent:int) -> String:
	var why := _pier_ground(game,pos,yaw,parent==0)
	if why!="":
		return why
	if parent!=0:
		var connected:=false
		for c in places(game.things,"h_pier",pos):
			if c[2]==parent and c[0].distance_to(pos)<.05 and absf(angle_difference(c[1],yaw))<.02:
				connected=true
		if not connected:
			return "Der Steg muss an einem vorhandenen Steg einrasten."
	for t in game.things.values():
		if t.type in ["h_floor","h_pier"] and absf(t.position.y-pos.y)<.4 and _pier_overlap(pos,yaw,t):
			return "Hier steht schon ein Bauteil."
		if t.def.kind=="ship" and ShipDeck.gap(t.position,t.rotation.y,pos)<2.2:
			return "Das Schiff steht im Weg."
		if t.def.kind in ["node","spring","fire","furnace","chest","boat","box"] and not t.def.has("soft"):
			var d:Vector3=(t.position-pos).rotated(Vector3.UP,-yaw)
			if absf(d.x)<1.9 and absf(d.z)<1.9 and absf(d.y)<3.0:
				return "%s steht im Weg."%t.def.name
	return ""
