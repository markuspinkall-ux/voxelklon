class_name Game
extends Node3D
## Spielablauf. Der Server entscheidet über Welt, Gegner, Leben und Lager,
## die Clients zeigen an und melden Bewegung, Treffer und Wünsche.

enum { LOBBY, BUILD, WAVE, PAUSE, WON, LOST }
const PHASE_NAME := ["Warteraum", "Vorbereitung", "Angriff", "Atempause", "Gewonnen", "Verloren"]

signal message(text: String, color: Color)
signal stash_changed
signal phase_changed
signal ended(reason: String)

var is_server := true
var visual := true
var me := 1
var terrain: Terrain
var world := Node3D.new()
var base := "ruin_church"
var base_yaw := 0.0
var env: DayNight
var things := {}
var aliens := {}
var players := {}   # Peer-Nummer → Player
var roster := {}    # Peer-Nummer → {name, kills, ready}
var stash := {}
var phase := LOBBY
var time_left := 0.0
var phase_len := 1.0
var wave := 0
var waves := 5
var core_hp := Catalog.CORE_HP
var landing: Array = []
var bolts: Array = []
var ready_to_play := false

# Nur auf dem Server
var nav := AStarGrid2D.new()
var next_id := 1
var next_alien := 1
var queue: Array = []
var spawn_t := 0.0
var stats := {}     # Peer-Nummer → {hp, alive, respawn, last_hit, hurt_t}
var sync_t := 0.0
var turret_t := 0.0
var missiles: Array = []
var second_t := 0.0
var dead_ids := {}
var rng := RandomNumberGenerator.new()
var fx: Fx
var structure_cells := {}
var reachable := {}
var base_faces := PackedVector3Array()
var quiet := false
var paths_left := 2

func _ready() -> void:
	is_server = multiplayer.is_server()
	visual = not Net.dedicated
	me = multiplayer.get_unique_id()
	add_child(world)
	fx = Fx.new()
	fx.visual = visual
	add_child(fx)
	if visual:
		env = DayNight.new()
		add_child(env)
	if is_server:
		rng.randomize()
		waves = int(Net.settings.waves)
		multiplayer.peer_disconnected.connect(_peer_left)
		multiplayer.peer_connected.connect(_peer_connected)
		_new_match()
		if Net.dedicated:
			ready_to_play = true
			print("Server bereit: UDP-Port %d, Version %s, Vorbereitung %d s, %d Wellen" % [Net.port, Net.version, Net.settings.prep, waves])
		else:
			_add_player(1, Cfg.player_name)
			ready_to_play = true
	else:
		srv_hello.rpc_id(1, Cfg.player_name, Net.version, Net.password)

# --- Welt ---------------------------------------------------------------------

## Alles Feste: [Art, Ort, Drehung]
func props() -> Array:
	var out := [["generator", Vector3.ZERO, 0.0], [base, Vector3.ZERO, base_yaw],
		["well", terrain.at(15, 7), 0.4], ["tractor", terrain.at(-14, -9), 0.8]]
	out.append_array(terrain.sites)
	return out

## Gelände und feste Gebäude aufbauen, auf Server und Client gleich.
func _build_world(map: Dictionary) -> void:
	for n in world.get_children():
		world.remove_child(n)
		n.queue_free()
	terrain = Terrain.new()
	terrain.unpack(map)
	base = map.base
	base_yaw = map.yaw
	world.add_child(terrain)
	terrain.build(visual)
	for p in props():
		var body := StaticBody3D.new()
		body.collision_layer = Catalog.L_PROP
		body.collision_mask = 0
		body.position = p[1]
		body.rotation.y = p[2]
		if p[0] in Catalog.BASES:
			_mesh_building(p[0], body)
			world.add_child(body)
			continue
		for c in Catalog.prop_boxes(p[0]):
			var cs := CollisionShape3D.new()
			var b := BoxShape3D.new()
			b.size = c[1]
			cs.shape = b
			cs.position = c[0]
			body.add_child(cs)
		if visual:
			var m := Catalog.scene(p[0])
			if p[0].begins_with("ruin"):
				Thing.stone_look(m)
			body.add_child(m)
		world.add_child(body)
	if visual:
		var l := OmniLight3D.new()
		l.position = Vector3(0, 2.9, 0)
		l.light_color = Color(1, 0.75, 0.42)
		l.omni_range = 15
		env.lamps = [l]
		world.add_child(l)

func _mesh_building(kind: String, body: StaticBody3D) -> void:
	var m := Catalog.scene(kind)
	base_faces = PackedVector3Array()
	for sb in m.find_children("*", "StaticBody3D", true, false):
		var xf := Transform3D.IDENTITY
		var n: Node = sb
		while n != m:
			xf = n.transform * xf
			n = n.get_parent()
		for c in sb.get_children():
			if c is CollisionShape3D:
				var cs := CollisionShape3D.new()
				cs.shape = c.shape
				cs.transform = xf * c.transform
				body.add_child(cs)
				for v in c.shape.get_faces():
					base_faces.append(body.transform * cs.transform * v)
		sb.queue_free()
		sb.get_parent().remove_child(sb)
	if visual:
		body.add_child(m)
	else:
		m.free()

## Zellen sperren, in denen Mauern auf Körperhöhe stehen.
func _nav_faces() -> void:
	for i in range(0, base_faces.size() - 2, 3):
		var a := base_faces[i]
		var b := base_faces[i + 1]
		var c := base_faces[i + 2]
		if minf(a.y, minf(b.y, c.y)) > 1.7 or maxf(a.y, maxf(b.y, c.y)) < 0.35:
			continue
		var n := maxi(1, ceili(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / 0.35))
		for j in n + 1:
			for k in n + 1 - j:
				var p := a + (b - a) * (float(j) / n) + (c - a) * (float(k) / n)
				if p.y > 0.35 and p.y < 1.7:
					nav.set_point_solid(cell_of(p))

## Würfelt Karten, bis genug davon zu Fuss erreichbar ist.
func _new_map() -> void:
	var t := Terrain.new()
	for tries in 12:
		t.generate(int(Net.args.get("seed", rng.randi())))
		var map := t.pack()
		map["base"] = Catalog.BASES.keys()[rng.randi() % Catalog.BASES.size()]
		map["yaw"] = (rng.randi() % 4) * PI / 2   # Türen liegen so genau auf dem Wegeraster
		if Net.args.has("base"):
			map["base"] = Net.args["base"]
		_build_world(map)
		_setup_nav()
		_find_reachable()
		var ok := reachable.size() > nav.region.get_area() * 0.6 and terrain.sites.size() >= 6
		for s in terrain.sites:
			ok = ok and _is_reachable(s[1], 5)
		if ok:
			break
	t.free()

## Zufälliger freier Platz in der Ruine
func base_spot() -> Vector3:
	for tries in 60:
		var p := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(2.0, 5.5)
		var at := terrain.at(p.x, p.y)
		if not _is_reachable(at) or not _is_reachable(at * 0.6) or not sees(Vector3(0, 2.0, 0), at + Vector3.UP * 0.5):
			continue
		var free := true
		for t in things.values():
			if t.position.distance_to(at) < 0.9:
				free = false
		if free:
			return at
	return Vector3(0, 0, 2.0)

func _find_reachable() -> void:
	reachable = {}
	var list: Array[Vector2i] = []
	for id in 6:
		var c := cell_of(spawn_spot(id))
		if not nav.is_point_solid(c):
			list = [c]
			reachable[c] = true
			break
	var i := 0
	while i < list.size():
		var c := list[i]
		i += 1
		for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var q: Vector2i = c + d
			if not reachable.has(q) and nav.region.has_point(q) and not nav.is_point_solid(q):
				reachable[q] = true
				list.append(q)

func _is_reachable(p: Vector3, near := 0) -> bool:
	var c := cell_of(p)
	for x in range(-near, near + 1):
		for y in range(-near, near + 1):
			if reachable.has(c + Vector2i(x, y)):
				return true
	return false

func nearest_reachable(p: Vector3) -> Vector3:
	var c := cell_of(p)
	for r in range(1, 12):
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				if maxi(absi(x), absi(y)) == r and reachable.has(c + Vector2i(x, y)):
					return Vector3(c.x + x + 0.5, p.y, c.y + y + 0.5)
	return p

func world_state() -> Array:
	var list := []
	for t in things.values():
		list.append([t.id, t.type, t.position, t.rotation.y, t.hp, t.parent_id, t.open])
	var map := terrain.pack()
	map["base"] = base
	map["yaw"] = base_yaw
	return [map, list, stash, core_hp, [phase, time_left, phase_len, wave, waves, landing]]

func _new_match() -> void:
	for id in things.keys():
		_free_thing(id)
	for id in aliens.keys():
		aliens[id].queue_free()
	aliens.clear()
	bolts.clear()
	for m in missiles:
		if m.node:
			m.node.queue_free()
	missiles.clear()
	queue.clear()
	landing = []
	stash = {}
	for k in Catalog.RES:
		stash[k] = 0
	stash["stone"] = 6
	stash["wood"] = 6
	core_hp = Catalog.CORE_HP
	wave = 0
	quiet = true
	_new_map()
	_generate()
	quiet = false
	_set_phase(LOBBY, 0)

func _setup_nav() -> void:
	structure_cells.clear()
	nav = AStarGrid2D.new()
	nav.region = Rect2i(-94, -94, 188, 188)
	nav.cell_size = Vector2.ONE
	nav.offset = Vector2(0.5, 0.5)
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	nav.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	nav.update()
	for x in range(-94, 94):
		for z in range(-94, 94):
			var a := terrain.height(x, z)
			var b := terrain.height(x + 1, z)
			var c := terrain.height(x, z + 1)
			var steep := Vector2(b - a, c - a).length()
			if steep > 0.95:
				nav.set_point_solid(Vector2i(x, z))
			elif a < Terrain.WATER - 0.3:
				nav.set_point_weight_scale(Vector2i(x, z), 2.5)
	for p in props():
		var xf := Transform3D(Basis(Vector3.UP, p[2]), p[1])
		if p[0] in Catalog.BASES:
			_nav_faces()
			var door: Array = Catalog.BASES[base]
			for i in 41:
				var q: Vector2 = door[0].lerp(door[1], i / 40.0)
				nav.set_point_solid(cell_of(xf * Vector3(q.x, 0, q.y)), false)
			continue
		for c in Catalog.prop_boxes(p[0]):
			if c[0].y - c[1].y / 2 < 1.5:
				for cell in _box_cells(xf, c[0], c[1], 0.35):
					nav.set_point_solid(cell)

func _box_cells(xf: Transform3D, center: Vector3, size: Vector3, grow := 0.0) -> Array:
	var out := {}
	var hx := size.x / 2 + grow
	var hz := size.z / 2 + grow
	var nx := maxi(1, ceili(hx * 2 / 0.4))
	var nz := maxi(1, ceili(hz * 2 / 0.4))
	for i in nx + 1:
		for j in nz + 1:
			var w := xf * (center + Vector3(lerpf(-hx, hx, float(i) / nx), 0, lerpf(-hz, hz, float(j) / nz)))
			var c := cell_of(w)
			if nav.region.has_point(c):
				out[c] = true
	return out.keys()

func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x), floori(p.z))

func _clear_of_props(p: Vector2, margin: float) -> bool:
	for h in terrain.sites:
		if p.distance_to(Vector2(h[1].x, h[1].z)) < 5.0 + margin:
			return false
	return p.distance_to(Vector2(15, 7)) > 2.0 + margin and p.distance_to(Vector2(-14, -9)) > 2.5 + margin

func _flat(at: Vector3, yaw: float) -> bool:
	var a := Vector3(sin(yaw), 0, cos(yaw)) * 2.4
	var b := Vector3(cos(yaw), 0, -sin(yaw)) * 1.0
	for c in [a + b, a - b, -a + b, -a - b]:
		if absf(terrain.height(at.x + c.x, at.z + c.z) - at.y) > 0.22:
			return false
	return true

func _generate() -> void:
	var taken: Array[Vector2] = []
	var wrecks := []
	var finds := ["p_industrial", "p_cyborg", "p_scifi", "p_ammo", "p_industrial", "p_cyborg", "p_medkit", "p_ammo", "p_scrap"]
	var place := func(type: String, count: int, rmin: float, rmax: float, gap: float) -> void:
		var tries := 0
		while count > 0 and tries < 4000:
			tries += 1
			var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf_range(rmin * rmin, rmax * rmax))
			if absf(p.x) > 88 or absf(p.y) > 88 or not _clear_of_props(p, gap * 0.4):
				continue
			var at := terrain.at(p.x, p.y)
			if at.y < Terrain.WATER + 0.2 or not _is_reachable(at):
				continue
			var yaw := rng.randf() * TAU
			var car := type.begins_with("car_")
			if car and not _flat(at, yaw):
				continue
			var free := true
			for t in taken:
				if t.distance_squared_to(p) < gap * gap:
					free = false
					break
			if not free:
				continue
			taken.append(p)
			if car:
				# Ganze Länge freihalten und Schrott oder eine Waffe daneben legen
				var along := Vector2(sin(yaw), cos(yaw)) * 1.8
				taken.append_array([p + along, p - along])
				at.y -= 0.05
				var side := at + Vector3(cos(yaw), 0, -sin(yaw)) * 2.0
				_spawn(finds[wrecks.size() % finds.size()], terrain.at(side.x, side.z), yaw)
				wrecks.append(at)
				taken.append(Vector2(side.x, side.z))
			_spawn(type, at, yaw)
			count -= 1
	for t in ["car_a", "car_b", "car_c", "car_d", "car_e", "car_f", "car_a", "car_d", "car_f"]:
		place.call(t, 1, 24, 92, 9.0)
	place.call("tree_a", 26, 26, 100, 7.0)
	place.call("tree_b", 60, 24, 110, 4.5)
	place.call("tree_c", 55, 22, 110, 3.8)
	place.call("rock", 34, 20, 95, 4.0)
	place.call("p_stone", 130, 13, 90, 1.6)
	place.call("p_wood", 60, 16, 90, 1.8)
	place.call("p_scrap", 38, 22, 92, 2.0)
	place.call("p_ammo", 10, 40, 90, 3.0)
	place.call("p_medkit", 6, 35, 90, 3.0)
	for t in ["p_wall_a", "p_wall_a", "p_wall_b", "p_wall_c", "p_wall_c", "p_wall_d", "p_wall_d"]:
		place.call(t, 1, 28, 80, 4.0)
	place.call("p_missile_turret", 2, 32, 85, 5.0)
	# Hütten und kleine Ruinen: Waffen, Munition, Wandteile
	var guns := ["p_shotgun", "p_rifle", "p_scifi", "p_shotgun", "p_cyborg", "p_industrial", "p_rifle"]
	var parts := ["p_wall_b", "p_wall_d", "p_wall_a", "p_wall_c", "p_wall_b", "p_wall_d", "p_wall_a"]
	for i in terrain.sites.size():
		var h: Array = terrain.sites[i]
		var xf := Transform3D(Basis(Vector3.UP, h[2]), h[1])
		var gun := Vector3(-1.2, 0.5, -1.4) if h[0] == "hut" else Vector3(-1.4, 0, -1.2)
		for e in [[guns[i % 7], gun], ["p_ammo", Vector3(0.8, 0, -1.2)], ["p_scrap", Vector3(1.3, 0, 0.0)], [parts[i % 7], Vector3(0.6, 0, 3.4)]]:
			var w: Vector3 = xf * e[1]
			if not _is_reachable(w, 1):
				w = nearest_reachable(w)
			w.y = terrain.height(w.x, w.z) + e[1].y
			_spawn(e[0], w, h[2])
	# In der Basis: für jeden etwas zum Anfangen
	for t in ["p_pistol", "p_pistol", "p_ammo", "p_medkit", "p_wood", "p_stone"]:
		_spawn(t, base_spot(), rng.randf() * TAU)

# --- Dinge: anlegen, entfernen, treffen ----------------------------------------

func _spawn(type: String, pos: Vector3, yaw: float, parent := 0) -> int:
	var id := next_id
	next_id += 1
	var d := [id, type, pos, yaw, float(Catalog.THINGS[type].get("hp", 1)), parent, false]
	_all("cl_thing", [d])
	return id

func _all(method: String, args: Array) -> void:
	for id in roster:
		if id != 1 and not quiet:
			callv("rpc_id", [id, method] + args)
	callv(method, args)

@rpc("authority", "reliable")
func cl_thing(d: Array) -> void:
	if things.has(d[0]):
		return
	var t := Thing.new()
	t.setup(d, visual)
	add_child(t)
	things[d[0]] = t
	if is_server:
		_nav_thing(t, true)
	if ready_to_play and t.def.kind == "build":
		fx.sound("build", t.position)
		fx.puff(t.position + Vector3.UP * 0.6, Color(0.6, 0.55, 0.48), 10)

func _nav_thing(t: Thing, on: bool) -> void:
	if t.def.kind == "pickup" or t.def.has("trap") or t.parent_id != 0:
		return
	if t.def.kind == "node":
		if t.def.has("area"):
			for c in _box_cells(Transform3D(Basis(Vector3.UP, t.rotation.y), t.position), Vector3.ZERO, t.def.area, 0.3):
				nav.set_point_solid(c, on)
		else:
			nav.set_point_solid(cell_of(t.position), on)
		return
	var xf := Transform3D(Basis(Vector3.UP, t.rotation.y), t.position)
	var size: Vector3 = t.def.size
	for c in _box_cells(xf, Vector3(0, size.y / 2, 0), size):
		var set_: Dictionary = structure_cells.get(c, {})
		if on:
			set_[t.id] = true
		else:
			set_.erase(t.id)
		structure_cells[c] = set_
		_weigh(c)

## Wände sind für Gegner ein Umweg in Metern, kein Hindernis: je stabiler, desto weiter laufen sie aussen herum.
func _weigh(c: Vector2i) -> void:
	var w := 1.0
	for id in structure_cells.get(c, {}):
		var t: Thing = things.get(id)
		if t and not t.open:
			w = maxf(w, 1.0 + t.hp / 22.0)
	nav.set_point_weight_scale(c, w)

func _free_thing(id: int) -> void:
	var t: Thing = things.get(id)
	if t == null:
		return
	if is_server:
		_nav_thing(t, false)
	things.erase(id)
	t.queue_free()

func _remove(id: int, broken := false) -> void:
	for k in things.keys():
		var c: Thing = things.get(k)
		if c and c.parent_id == id:
			# Angebrachte Wandteile fallen ab und lassen sich wieder aufsammeln
			if c.def.has("found"):
				var side := c.global_basis.z * 0.9
				var p := c.position + side
				_remove(k, broken)
				_spawn("p_" + c.type, terrain.at(p.x, p.z), c.rotation.y)
			else:
				_remove(k, broken)
	_all("cl_gone", [id, broken])

@rpc("authority", "reliable")
func cl_gone(id: int, broken: bool) -> void:
	var t: Thing = things.get(id)
	if t and broken and ready_to_play:
		fx.sound("break", t.position)
		fx.puff(t.position + Vector3.UP, Color(0.5, 0.45, 0.4), 26)
	_free_thing(id)

@rpc("authority", "reliable")
func cl_hp(id: int, hp: float) -> void:
	var t: Thing = things.get(id)
	if t:
		if hp < t.hp:
			t.punch()
			fx.sound("chop", t.position)
			fx.puff(t.position + Vector3.UP * 0.9, Color(0.6, 0.55, 0.5), 5)
		t.hp = hp

@rpc("authority", "reliable")
func cl_open(id: int, v: bool) -> void:
	if things.has(id):
		things[id].set_open(v)
		fx.sound("build", things[id].position)

func damage_thing(t: Thing, dmg: float) -> void:
	if not things.has(t.id):
		return
	var hp := t.hp - dmg
	if hp <= 0.0:
		_remove(t.id, true)
	else:
		_all("cl_hp", [t.id, hp])

@rpc("authority", "reliable")
func cl_stash(s: Dictionary) -> void:
	stash = s
	stash_changed.emit()

func _give(res: String, n: int) -> void:
	stash[res] += n
	_all("cl_stash", [stash])

# --- Ein- und Aussteigen --------------------------------------------------------

func _peer_connected(id: int) -> void:
	# Wer weder mitspielt noch aus dem Menü nachfragt, fliegt raus
	while true:
		await get_tree().create_timer(10.0).timeout
		if roster.has(id) or not id in multiplayer.get_peers():
			break
		if Time.get_ticks_msec() - Net.asked.get(id, 0) > 12000:
			multiplayer.multiplayer_peer.disconnect_peer(id)
			break
	Net.asked.erase(id)

## Auskunft für das Menü
func about() -> Dictionary:
	var names := []
	for r in roster.values():
		names.append(r.name)
	return {"version": Net.version, "phase": PHASE_NAME[phase], "wave": wave, "waves": waves, "count": names.size(),
		"names": [] if Net.password != "" else names, "max": Net.max_players, "locked": Net.password != ""}

@rpc("any_peer", "reliable")
func srv_hello(pname: String, version: String, password: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if roster.has(id):
		return
	var why := ""
	if version != Net.version:
		why = "Andere Spielversion: Der Server hat %s, du hast %s. Bitte die passende Fassung laden." % [Net.version, version.left(20)]
	elif Net.password != "" and password != Net.password:
		why = "Falsches Passwort."
	elif roster.size() >= Net.max_players:
		why = "Der Server ist voll."
	if why != "":
		cl_denied.rpc_id(id, why)
		await get_tree().create_timer(1.0).timeout
		if id in multiplayer.get_peers():
			multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	callv("rpc_id", [id, "cl_world"] + world_state())
	_add_player(id, pname)

@rpc("authority", "reliable")
func cl_denied(why: String) -> void:
	ended.emit(why)

@rpc("authority", "reliable")
func cl_world(map: Dictionary, list: Array, s: Dictionary, core: float, ph: Array) -> void:
	ready_to_play = false
	_build_world(map)
	for id in things.keys():
		_free_thing(id)
	for id in aliens.keys():
		aliens[id].queue_free()
	aliens.clear()
	dead_ids.clear()
	for b in bolts:
		if b.node:
			b.node.queue_free()
	bolts.clear()
	for m in missiles:
		if m.node:
			m.node.queue_free()
	missiles.clear()
	for d in list:
		cl_thing(d)
	cl_stash(s)
	core_hp = core
	callv("cl_phase", ph)
	ready_to_play = true
	if players.has(me):
		players[me].reset_gear()

func _add_player(id: int, pname: String) -> void:
	pname = pname.strip_edges().left(16)
	if pname == "":
		pname = "Spieler"
	roster[id] = {"name": pname, "kills": 0, "ready": false}
	stats[id] = {"hp": Catalog.PLAYER_HP, "alive": true, "respawn": 0.0, "last_hit": 0, "hurt_t": 0.0}
	_all("cl_roster", [roster])
	_respawn(id)
	_say("%s ist dabei." % pname, Color(0.6, 1, 0.7))
	if Net.dedicated:
		print("Beigetreten: %d (%d Spieler)" % [id, roster.size()])

func _peer_left(id: int) -> void:
	if not roster.has(id):
		return
	var n: String = roster[id].name
	roster.erase(id)
	stats.erase(id)
	_all("cl_roster", [roster])
	_say("%s ist gegangen." % n, Color(1, 0.8, 0.5))
	if Net.dedicated:
		print("Gegangen: %d (%d Spieler)" % [id, roster.size()])
	if roster.is_empty():
		_new_match()

@rpc("authority", "reliable")
func cl_roster(r: Dictionary) -> void:
	roster = r
	for id in players.keys():
		if not roster.has(id):
			players[id].queue_free()
			players.erase(id)
	for id in roster:
		if not players.has(id):
			var p := Player.new()
			p.game = self
			p.peer = id
			p.local = id == me and visual
			p.position = spawn_point(id)
			p.name = "P%d" % id
			players[id] = p
			add_child(p)
		players[id].set_label(roster[id].name)
	phase_changed.emit()

func spawn_spot(i: int) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, 0.4 + i * TAU / 6) * (2.6 + 0.9 * (i / 6)) + Vector3.UP * 0.1

func spawn_point(id: int) -> Vector3:
	return spawn_spot(maxi(0, roster.keys().find(id)))

func _say(text: String, col := Color.WHITE) -> void:
	_all("cl_say", [text, col])

@rpc("authority", "reliable")
func cl_say(text: String, col: Color) -> void:
	message.emit(text, col)

# --- Phasen ---------------------------------------------------------------------

func _set_phase(p: int, t: float) -> void:
	for id in roster:
		roster[id].ready = false
	_all("cl_roster", [roster])
	_all("cl_phase", [p, t, maxf(t, 1.0), wave, waves, landing])

@rpc("authority", "reliable")
func cl_phase(p: int, t: float, length: float, w: int, total: int, land: Array) -> void:
	var changed := p != phase
	phase = p
	time_left = t
	phase_len = length
	wave = w
	waves = total
	landing = land
	fx.ufos(landing)
	if p == LOBBY:
		core_hp = Catalog.CORE_HP
	phase_changed.emit()
	if changed and visual:
		match p:
			BUILD: message.emit("Sammelt Rohstoffe und Waffen, baut die Ruine zur Festung aus!", Color(1, 0.9, 0.5))
			WAVE:
				Sfx.play("alarm")
				message.emit("Welle %d greift an!" % w, Color(1, 0.4, 0.3))
			PAUSE: message.emit("Welle %d überstanden. Repariert und ladet nach!" % w, Color(0.6, 1, 0.7))
			WON: Sfx.play("win")
			LOST: Sfx.play("lose")

@rpc("any_peer", "call_local", "reliable")
func srv_ready() -> void:
	var id := _sender()
	if not is_server or not roster.has(id) or phase not in [LOBBY, BUILD, PAUSE]:
		return
	roster[id].ready = not roster[id].ready
	_all("cl_roster", [roster])
	for r in roster.values():
		if not r.ready:
			return
	if phase == LOBBY:
		_set_phase(BUILD, Net.settings.prep)
	else:
		_start_wave()

func _start_wave() -> void:
	wave += 1
	landing = []
	var spots := 1 + (wave - 1) / 2
	spots = mini(spots, 4)
	for tries in 400:
		var c := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(62, 82)
		var at := terrain.at(c.x, c.y)
		if absf(c.x) > 84 or absf(c.y) > 84 or at.y < Terrain.WATER + 0.3 or not _is_reachable(at):
			continue
		var apart := true
		for l in landing:
			apart = apart and l.distance_to(at) > 45.0
		if apart:
			landing.append(at)
		if landing.size() >= spots:
			break
	queue = []
	var n := roundi((6 + 4 * wave) * (0.55 + 0.45 * roster.size()))
	for i in n:
		var r := rng.randf()
		if wave >= 2 and r < 0.22 + 0.03 * wave:
			queue.append("shooter")
		else:
			queue.append("runner")
	if wave >= 3:
		for i in ceili((wave - 2) * (0.6 + 0.4 * roster.size())):
			queue.insert(rng.randi_range(queue.size() / 3, queue.size()), "brute")
	spawn_t = 3.0
	_set_phase(WAVE, 0)

func _end_wave() -> void:
	landing = []
	for id in stats:
		if not stats[id].alive:
			_respawn(id)
	if wave >= waves:
		_set_phase(WON, 25)
		_say("Die Basis steht noch. Ihr habt gewonnen!", Color(0.6, 1, 0.7))
		return
	# Nachschub an der Basis
	for i in 2 + roster.size():
		_spawn("p_ammo", base_spot(), rng.randf() * TAU)
	_spawn("p_medkit", base_spot(), 0)
	for i in 8:
		var p := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(18, 32)
		var at := terrain.at(p.x, p.y)
		if _clear_of_props(p, 1) and _is_reachable(at) and at.y > Terrain.WATER:
			_spawn(["p_stone", "p_wood", "p_scrap"][i % 3], at, rng.randf() * TAU)
	_set_phase(PAUSE, Net.settings.pause)

func _lose(why: String) -> void:
	landing = []
	queue = []
	_set_phase(LOST, 25)
	_say(why, Color(1, 0.4, 0.3))

func _process(dt: float) -> void:
	if phase in [BUILD, PAUSE, WON, LOST]:
		time_left = maxf(0.0, time_left - dt)
	if env:
		env.update(self, dt)

func _physics_process(dt: float) -> void:
	_move_bolts(dt)
	_move_missiles(dt)
	if not is_server:
		return
	paths_left = 2
	second_t -= dt
	if second_t <= 0.0:
		second_t = 1.0
		_write_status()
		if phase in [BUILD, PAUSE]:
			_all("cl_time", [time_left])
	if roster.is_empty():
		return
	match phase:
		BUILD, PAUSE:
			if time_left <= 0.0:
				_start_wave()
		WAVE:
			_run_wave(dt)
		WON, LOST:
			if time_left <= 0.0:
				_restart()
	_players_tick(dt)
	_defences(dt)
	sync_t -= dt
	if sync_t <= 0.0:
		sync_t = 0.05
		_send_state()

@rpc("authority", "unreliable_ordered")
func cl_time(t: float) -> void:
	time_left = t

func _restart() -> void:
	# Neue Runde auf neuer Karte, die Verbindung bleibt bestehen
	for id in roster:
		roster[id].kills = 0
	_new_match()
	var state := world_state()
	for id in roster:
		if id != 1:
			callv("rpc_id", [id, "cl_world"] + state)
		else:
			players[id].reset_gear()
		_respawn(id)

func _run_wave(dt: float) -> void:
	spawn_t -= dt
	if spawn_t <= 0.0 and not queue.is_empty() and aliens.size() < 48:
		spawn_t = maxf(0.5, 2.2 - 0.15 * wave - 0.12 * roster.size())
		_spawn_alien(queue.pop_front(), landing_spot())
	if queue.is_empty() and aliens.is_empty():
		_end_wave()

func landing_spot() -> Vector3:
	var l: Vector3 = landing[rng.randi() % landing.size()]
	for tries in 12:
		var p := terrain.at(l.x + rng.randf_range(-4, 4), l.z + rng.randf_range(-4, 4))
		if _is_reachable(p):
			return p + Vector3.UP * 0.2
	return l + Vector3.UP * 0.2

func _write_status() -> void:
	if Net.status_file == "":
		return
	var names := []
	for r in roster.values():
		names.append(r.name)
	var tmp := Net.status_file + ".neu"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"version": Net.version, "name": Net.server_name, "phase": PHASE_NAME[phase], "laeuft": phase != LOBBY,
		"welle": wave, "wellen": waves, "restzeit": roundi(time_left), "spieler": names, "max": Net.max_players, "zeit": int(Time.get_unix_time_from_system())}))
	f.close()
	DirAccess.rename_absolute(tmp, Net.status_file)

# --- Spieler --------------------------------------------------------------------

func _sender() -> int:
	var s := multiplayer.get_remote_sender_id()
	return s if s != 0 else 1

func _acting() -> Player:
	var id := _sender()
	if not is_server or not stats.has(id) or not stats[id].alive:
		return null
	return players.get(id)

func _players_tick(dt: float) -> void:
	var living := 0
	for id in stats:
		var s: Dictionary = stats[id]
		s.hurt_t += dt
		if s.alive:
			living += 1
			if s.hurt_t > 8.0 and s.hp < Catalog.PLAYER_HP:
				s.hp = minf(Catalog.PLAYER_HP, s.hp + 4.0 * dt)
		else:
			s.respawn -= dt
			if s.respawn <= 0.0:
				_respawn(id)
	if phase == WAVE and living == 0:
		_lose("Alle Verteidiger sind gefallen.")

func _respawn(id: int) -> void:
	stats[id].hp = Catalog.PLAYER_HP
	stats[id].alive = true
	stats[id].hurt_t = 0.0
	var p := spawn_point(id)
	players[id].net_pos = p
	players[id].position = p
	if id == 1:
		cl_place(p)
	else:
		cl_place.rpc_id(id, p)

@rpc("authority", "reliable")
func cl_place(p: Vector3) -> void:
	if players.has(me):
		players[me].position = p
		players[me].velocity = Vector3.ZERO

func hurt_player(id: int, dmg: float, from: Vector3) -> void:
	var s: Dictionary = stats.get(id, {})
	if s.is_empty() or not s.alive or phase != WAVE:
		return
	s.hp -= dmg
	s.hurt_t = 0.0
	if id == 1:
		cl_hurt(from)
	else:
		cl_hurt.rpc_id(id, from)
	if s.hp <= 0.0:
		s.hp = 0.0
		s.alive = false
		s.respawn = 20.0
		_say("%s ist gefallen und kommt in 20 Sekunden zurück." % roster[id].name, Color(1, 0.5, 0.4))

@rpc("authority", "reliable")
func cl_hurt(from: Vector3) -> void:
	if players.has(me):
		players[me].on_hurt(from)

@rpc("any_peer", "call_local", "unreliable_ordered")
func srv_state(pos: Vector3, yaw: float, pitch: float, weapon: int, flags: int) -> void:
	var p: Player = players.get(_sender())
	if not is_server or p == null or not pos.is_finite():
		return
	p.net_pos = pos.clamp(Vector3(-96, -20, -96), Vector3(96, 60, 96))
	p.net_yaw = yaw
	p.net_pitch = pitch
	p.weapon_index = clampi(weapon, 0, Catalog.WEAPON_ORDER.size() - 1)
	p.flags = flags

func _send_state() -> void:
	var pl := []
	for id in players:
		var p: Player = players[id]
		var s: Dictionary = stats.get(id, {})
		if s.is_empty():
			continue
		pl.append([id, p.net_pos, p.net_yaw, p.net_pitch, p.weapon_index, p.flags, s.hp if s.alive else -maxf(s.respawn, 0.1)])
	var buf := PackedByteArray()
	buf.resize(aliens.size() * 11)
	var o := 0
	for id in aliens:
		var a: Alien = aliens[id]
		buf.encode_u16(o, id)
		buf.encode_u8(o + 2, Catalog.ALIEN_ORDER.find(a.type) | (int(a.attacking) << 4))
		buf.encode_s16(o + 3, int(a.position.x * 100))
		buf.encode_s16(o + 5, int(a.position.y * 100))
		buf.encode_s16(o + 7, int(a.position.z * 100))
		buf.encode_u8(o + 9, int(fposmod(a.rotation.y, TAU) / TAU * 255))
		buf.encode_u8(o + 10, int(clampf(a.hp / a.def.hp, 0, 1) * 255))
		o += 11
	for id in roster:
		if id != 1:
			cl_state.rpc_id(id, pl, buf, core_hp)
	cl_state(pl, buf, core_hp)

@rpc("authority", "unreliable_ordered")
func cl_state(pl: Array, buf: PackedByteArray, core: float) -> void:
	core_hp = core
	for e in pl:
		var p: Player = players.get(e[0])
		if p == null:
			continue
		p.hp = e[6]
		if e[0] != me or not visual:
			p.net_pos = e[1]
			p.net_yaw = e[2]
			p.net_pitch = e[3]
			p.weapon_index = e[4]
			p.flags = e[5]
	if is_server:
		return
	var seen := {}
	for o in range(0, buf.size() - 10, 11):
		var id := buf.decode_u16(o)
		if dead_ids.has(id):
			continue
		seen[id] = true
		var b := buf.decode_u8(o + 2)
		var pos := Vector3(buf.decode_s16(o + 3), buf.decode_s16(o + 5), buf.decode_s16(o + 7)) / 100.0
		if not aliens.has(id):
			_make_alien(id, Catalog.ALIEN_ORDER[b & 15], pos)
		var a: Alien = aliens[id]
		a.net_pos = pos
		a.net_yaw = buf.decode_u8(o + 9) / 255.0 * TAU
		a.attacking = b >> 4 != 0
		a.hp = buf.decode_u8(o + 10) / 255.0 * a.def.hp
	for id in aliens.keys():
		if not seen.has(id):
			aliens[id].queue_free()
			aliens.erase(id)

# --- Wünsche der Spieler ----------------------------------------------------------

@rpc("any_peer", "call_local", "reliable")
func srv_use(id: int) -> void:
	var p := _acting()
	var t: Thing = things.get(id)
	if p == null or t == null or p.net_pos.distance_to(t.position) > 7.0:
		return
	if t.def.has("door"):
		_all("cl_open", [id, not t.open])
		for c in structure_cells:
			if structure_cells[c].has(id):
				_weigh(c)
		return
	if t.def.kind != "pickup":
		return
	var who := p.peer
	var gives: String = t.def.gives
	if gives == "heal":
		if stats[who].hp >= Catalog.PLAYER_HP:
			return
		stats[who].hp = minf(Catalog.PLAYER_HP, stats[who].hp + t.def.amount)
	elif Catalog.RES.has(gives):
		_give(gives, t.def.amount)
	if who == 1:
		cl_got(t.type)
	else:
		cl_got.rpc_id(who, t.type)
	_remove(id)

@rpc("authority", "reliable")
func cl_got(type: String) -> void:
	if players.has(me):
		players[me].on_got(type)

@rpc("any_peer", "call_local", "reliable")
func srv_melee(id: int) -> void:
	var p := _acting()
	var t: Thing = things.get(id)
	if p == null or t == null or p.net_pos.distance_to(t.position) > 8.0 or not _cooldown(p.peer, 350):
		return
	if t.def.kind == "node":
		_give(t.def.gives, t.def.amount)
		damage_thing(t, 1)
	elif t.def.kind == "build" and t.hp < t.def.hp:
		# Reparieren kostet Material; gefundene Wandteile werden mit Holz geflickt
		var mat: String = t.def.cost.keys()[0]
		if mat.begins_with("wall_"):
			mat = "wood"
		elif mat == "rocket":
			mat = "scrap"
		if stash[mat] < 1:
			_say_to(p.peer, "Zum Reparieren fehlt %s." % Catalog.RES[mat])
			return
		_give(mat, -1)
		_all("cl_hp", [id, minf(t.def.hp, t.hp + 80.0)])
		for c in structure_cells:
			if structure_cells[c].has(id):
				_weigh(c)

func _say_to(id: int, text: String) -> void:
	if id == 1:
		cl_say(text, Color(1, 0.75, 0.5))
	else:
		cl_say.rpc_id(id, text, Color(1, 0.75, 0.5))

## Begrenzt die Feuerrate in Spielzeit. Bis zu 0,5 s darf jemand nachholen, weil Pakete über das
## Internet gebündelt ankommen und sonst gültige Treffer verloren gingen.
func _cooldown(id: int, ms: int) -> bool:
	var now := Engine.get_physics_frames() * 1000 / Engine.physics_ticks_per_second
	var t: int = maxi(stats[id].last_hit, now - 500)
	if t > now:
		return false
	stats[id].last_hit = t + ms
	return true

## Schüsse zeigt jeder Client sofort an und meldet, was er getroffen hat.
## hits: [[Gegner, Anzahl Kugeln, Kopftreffer], …]
@rpc("any_peer", "call_local", "reliable")
func srv_fire(weapon: int, from: Vector3, ends: PackedVector3Array, hits: Array) -> void:
	var p := _acting()
	if p == null or weapon < 0 or weapon >= Catalog.WEAPON_ORDER.size():
		return
	var w: Dictionary = Catalog.WEAPONS[Catalog.WEAPON_ORDER[weapon]]
	if not _cooldown(p.peer, int(w.rate * 700)):
		return
	var pellets: int = w.get("pellets", 1)
	for id in roster:
		if id != p.peer and id != 1:
			cl_fire.rpc_id(id, p.peer, weapon, ends.slice(0, 9))
	if p.peer != 1:
		cl_fire(p.peer, weapon, ends.slice(0, 9))
	for h in hits.slice(0, pellets):
		if not (h is Array) or h.size() != 3 or pellets <= 0:
			continue
		var a: Alien = aliens.get(h[0])
		var n := clampi(int(h[1]), 0, pellets)
		pellets -= n
		if a == null or a.position.distance_to(p.net_pos) > w.range + 6.0:
			continue
		hurt_alien(a, w.dmg * n * (1.8 if h[2] else 1.0), p.peer)

@rpc("authority", "unreliable")
func cl_fire(id: int, weapon: int, ends: PackedVector3Array) -> void:
	if players.has(id) and visual:
		players[id].show_fire(weapon, ends)

@rpc("any_peer", "call_local", "reliable")
func srv_build(type: String, pos: Vector3, yaw: float, parent: int) -> void:
	var p := _acting()
	if p == null or type not in Catalog.BUILD_BAR or not pos.is_finite() or phase in [WON, LOST]:
		return
	var why := check_place(type, pos, yaw, parent, p.net_pos)
	var d: Dictionary = Catalog.THINGS[type]
	if why == "":
		for k in d.cost:
			if stash[k] < d.cost[k]:
				why = "Nicht genug Material."
	if why != "":
		_say_to(p.peer, why)
		return
	for k in d.cost:
		stash[k] -= d.cost[k]
	_all("cl_stash", [stash])
	_spawn(type, pos, yaw, parent)

@rpc("any_peer", "call_local", "reliable")
func srv_demolish(id: int) -> void:
	var p := _acting()
	var t: Thing = things.get(id)
	if p == null or t == null or t.def.kind != "build" or p.net_pos.distance_to(t.position) > 8.0:
		return
	for k in t.def.cost:
		var part: float = t.hp / t.def.hp
		stash[k] += t.def.cost[k] if t.def.has("found") else floori(t.def.cost[k] * 0.75 * part)
	_all("cl_stash", [stash])
	_remove(id)

## Leerer Text heisst: Platz ist frei. Läuft auf Client (Vorschau) und Server gleich.
func check_place(type: String, pos: Vector3, yaw: float, parent: int, who: Vector3) -> String:
	var d: Dictionary = Catalog.THINGS[type]
	if who.distance_to(pos) > 10.0:
		return "Zu weit weg."
	if absf(pos.x) > 90 or absf(pos.z) > 90:
		return "Hier endet das Gebiet."
	if parent == 0:
		if absf(pos.y - terrain.height(pos.x, pos.z)) > 1.6:
			return "Muss am Boden stehen."
	else:
		var t: Thing = things.get(parent)
		if t == null or not t.is_wall() or t.position.distance_to(pos) > 5.0:
			return "Hält hier nicht."
	var size: Vector3 = d.size
	var b := BoxShape3D.new()
	# Etwas kleiner prüfen, damit Wandenden aneinander und über Eck passen
	b.size = Vector3(maxf(0.3, size.x - 0.7), size.y - 0.3, maxf(0.06, size.z - 0.12))
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = b
	q.transform = Transform3D(Basis(Vector3.UP, yaw), pos + Vector3.UP * (size.y / 2 + 0.08))
	q.collision_mask = Catalog.L_PROP | Catalog.L_STRUCT | Catalog.L_PLAYER | Catalog.L_ALIEN
	if d.has("trap"):
		q.collision_mask |= Catalog.L_PICKUP
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 8):
		var c: Object = hit.collider
		if c is Thing and c.def.kind == "pickup":
			continue
		if c is Thing and c.id == parent:
			continue
		return "Hier ist kein Platz."
	return ""

# --- Gegner ---------------------------------------------------------------------

func _spawn_alien(type: String, pos: Vector3) -> void:
	_make_alien(next_alien, type, pos)
	next_alien = next_alien % 65000 + 1

func _make_alien(id: int, type: String, pos: Vector3) -> void:
	var a := Alien.new()
	a.game = self
	a.id = id
	a.type = type
	a.position = pos
	a.net_pos = pos
	a.name = "A%d" % id
	aliens[id] = a
	add_child(a)

func hurt_alien(a: Alien, dmg: float, by: int) -> void:
	if a.hp <= 0.0:
		return
	a.hp -= dmg
	a.angry_at(by)
	if a.hp <= 0.0:
		if roster.has(by):
			roster[by].kills += 1
			_all("cl_roster", [roster])
		_all("cl_alien_dead", [a.id])

@rpc("authority", "reliable")
func cl_alien_dead(id: int) -> void:
	dead_ids[id] = true
	var a: Alien = aliens.get(id)
	if a:
		aliens.erase(id)
		a.die()

func damage_core(dmg: float) -> void:
	if phase != WAVE:
		return
	if core_hp > Catalog.CORE_HP * 0.5 and core_hp - dmg <= Catalog.CORE_HP * 0.5:
		_say("Der Generator ist zur Hälfte zerstört!", Color(1, 0.5, 0.3))
	core_hp = maxf(0.0, core_hp - dmg)
	if core_hp <= 0.0:
		_lose("Der Generator ist zerstört.")

func fire_bolt(from: Vector3, vel: Vector3, dmg: float) -> void:
	_all("cl_bolt", [from, vel, dmg])

@rpc("authority", "reliable")
func cl_bolt(from: Vector3, vel: Vector3, dmg: float) -> void:
	bolts.append({"p": from, "v": vel, "dmg": dmg, "t": 2.5, "node": fx.bolt(from)})
	fx.sound("bolt", from)

## Rakete folgt ihrem Ziel, bei allen gleich. Schaden rechnet nur der Server.
@rpc("authority", "reliable")
func cl_missile(id: int, alien: int, at: Vector3) -> void:
	var t: Thing = things.get(id)
	if t == null:
		return
	t.aim = at
	var from := t.position + Vector3.UP * 1.3 + (at - t.position).normalized() * 0.9
	missiles.append({"p": from, "to": at, "alien": alien, "shot": t.def.shot, "node": fx.missile(from)})
	fx.sound("rocket", from)

func _move_missiles(dt: float) -> void:
	for m in missiles.duplicate():
		if aliens.has(m.alien):
			m.to = aliens[m.alien].center()
		var way: Vector3 = m.to - m.p
		var step := 30.0 * dt
		if way.length() > step:
			m.p += way.normalized() * step
			if m.node:
				m.node.position = m.p
				if absf(way.normalized().y) < 0.98:
					m.node.look_at(m.to)
			continue
		if m.node:
			m.node.queue_free()
		missiles.erase(m)
		fx.boom(m.to)
		if is_server:
			for a in aliens.values():
				var d: float = a.center().distance_to(m.to)
				if d < m.shot.radius:
					hurt_alien(a, m.shot.dmg * (1.0 - 0.5 * d / m.shot.radius), 0)

func _move_bolts(dt: float) -> void:
	for b in bolts.duplicate():
		var to: Vector3 = b.p + b.v * dt
		b.t -= dt
		var q := PhysicsRayQueryParameters3D.create(b.p, to, Catalog.SOLID | Catalog.L_PLAYER)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() or b.t <= 0.0:
			if not hit.is_empty():
				fx.puff(hit.position, Color(0.4, 1, 0.5), 8)
				if is_server:
					var c: Object = hit.collider
					if c is Player:
						hurt_player(c.peer, b.dmg, b.p)
					elif c is Thing and c.def.kind == "build":
						damage_thing(c, b.dmg * 1.4)
					elif near_core(hit.position) < 0.3 and hit.position.y < 2.0:
						damage_core(b.dmg)
			if b.node:
				b.node.queue_free()
			bolts.erase(b)
			continue
		b.p = to
		if b.node:
			b.node.position = to

## Waagerechter Abstand zum Gehäuse des Generators
func near_core(p: Vector3) -> float:
	var d := p.abs() - Catalog.CORE_SIZE / 2
	return Vector2(maxf(d.x, 0), maxf(d.z, 0)).length()

func _defences(dt: float) -> void:
	turret_t -= dt
	if turret_t > 0.0 or aliens.is_empty():
		return
	turret_t = 0.1
	for t in things.values():
		if t.def.has("shot"):
			var shot: Dictionary = t.def.shot
			t.cool -= 0.1
			if t.cool > 0.0:
				continue
			t.cool = shot.cool
			var eye: Vector3 = t.position + Vector3.UP * shot.eye
			var best: Alien = null
			var bd: float = shot.range
			for a in aliens.values():
				var d: float = a.position.distance_to(eye)
				if d < bd and sees(eye, a.center(), t):
					bd = d
					best = a
			if best == null:
				t.cool = 0.4
			elif shot.has("radius"):
				_all("cl_missile", [t.id, best.id, best.center()])
			else:
				_all("cl_turret", [t.id, best.center()])
				hurt_alien(best, shot.dmg, 0)
		elif t.def.has("trap"):
			t.cool -= 0.1
			if t.cool > 0.0:
				continue
			t.cool = 0.6
			var used := false
			var inv: Transform3D = t.global_transform.affine_inverse()
			for a in aliens.values():
				var l: Vector3 = inv * a.position
				if absf(l.x) < 1.2 and absf(l.z) < 1.2 and absf(l.y) < 1.0:
					hurt_alien(a, 22.0, 0)
					a.slow = 0.7
					used = true
			if used:
				damage_thing(t, 5.0)

@rpc("authority", "unreliable")
func cl_turret(id: int, at: Vector3) -> void:
	var t: Thing = things.get(id)
	if t:
		t.aim = at
		fx.tracer(t.position + Vector3.UP * 1.4, at, Color(1, 0.8, 0.4))
		fx.sound("turret", t.position)

func sees(from: Vector3, to: Vector3, ignore: CollisionObject3D = null) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, Catalog.SOLID)
	if ignore:
		q.exclude = [ignore.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()
