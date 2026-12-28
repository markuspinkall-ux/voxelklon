class_name Game
extends Node3D
## Spielablauf. Der Server entscheidet über Insel, Inventare, Krabben und Schiff,
## die Clients zeigen an und melden Bewegung und Wünsche.

enum { PLAY, SAIL, WON }
const PHASE_NAME := ["Gestrandet", "Legt ab", "Entkommen"]
const SAVE_FORMAT := 1
const SAIL_TIME := 17.0
const PLACED := ["fire", "desk", "hammock", "boat"]   # wird aus der Hand aufgestellt

signal message(text: String, color: Color)
signal got(item: String, n: int)
signal inv_changed
signal phase_changed
signal slept
signal ended(reason: String)

var is_server := true
var visual := true
var me := 1
var terrain: Terrain
var env: DayNight
var fx: Fx
## Bündnis, dem diese Insel gehört. Alles Gebaute trägt die Nummer seines Bündnisses, jeder Spieler ebenso.
## Bisher gibt es eine Insel und ein Bündnis. Weitere Inseln sind später je ein eigenes Game mit eigenem Stand.
const CREW_MAX := 6
var owner_crew := 1
var things := {}
var boats := {}     # Nummer → Boot, steht auch in things
var crabs := {}
var fishes := {}
var players := {}   # Peer-Nummer → Player
var roster := {}    # Peer-Nummer → {name, skin}
var phase := PLAY
var clock := 120.0      # Sekunden seit der Strandung, ein Tag dauert Catalog.DAY
var phase_t := 0.0
var ready_to_play := false
var dead_crabs := {}

# Eigenes Inventar, wie es der Server meldet
var bag := Inv.new()
var loaded := false

# Nur auf dem Server
var stats := {}     # Peer-Nummer → {pid, inv, hp, hunger, thirst, alive, respawn, loaded, gold, hit_t, open}
var known := {}     # Kennung → Stand abwesender Spieler
var regrow: Array = []   # [Zeit, Art, Ort, Drehung]
var next_id := 1
var next_crab := 1
var sync_t := 0.0
var second_t := 0.0
var save_t := 60.0
var rng := RandomNumberGenerator.new()
var quiet := false
var camp := Vector3.ZERO
var save_path := ""

func _ready() -> void:
	is_server = multiplayer.is_server()
	visual = not Net.dedicated
	me = multiplayer.get_unique_id()
	fx = Fx.new()
	fx.visual = visual
	add_child(fx)
	if visual:
		env = DayNight.new()
		add_child(env)
		var sea := Sealife.new()
		sea.game = self
		add_child(sea)
	if is_server:
		rng.randomize()
		if not Net.args.has("frisch"):   # Tests lassen Spielstände in Ruhe
			save_path = "user://insel_server.dat" if Net.online else "user://insel_allein.dat"
		multiplayer.peer_disconnected.connect(_peer_left)
		multiplayer.peer_connected.connect(_peer_connected)
		if not _load():
			_new_island()
		if Net.dedicated:
			ready_to_play = true
			print("Server bereit: UDP-Port %d, Version %s, Tag %d" % [Net.port, Net.version, day()])
		else:
			_add_player(1, Cfg.player_name, Cfg.pid)
			ready_to_play = true
	else:
		srv_hello.rpc_id(1, Cfg.player_name, Net.version, Net.password, Cfg.pid)

func _exit_tree() -> void:
	if is_server:
		save()

func day() -> int:
	return int(clock / Catalog.DAY) + 1

## Tageszeit von 0 bis 1, Morgen bei 0
func daytime() -> float:
	return fmod(clock, Catalog.DAY) / Catalog.DAY

# --- Insel ----------------------------------------------------------------------

func _build_world(map: Dictionary) -> void:
	if terrain:
		remove_child(terrain)
		terrain.queue_free()
	terrain = Terrain.new()
	terrain.unpack(map)
	add_child(terrain)
	terrain.build(visual)

func _clear() -> void:
	for id in things.keys():
		_free_thing(id)
	for id in crabs.keys():
		crabs[id].queue_free()
	crabs.clear()
	for id in fishes.keys():
		fishes[id].queue_free()
	fishes.clear()
	dead_crabs.clear()

func _new_island() -> void:
	_clear()
	regrow = []
	known = {}
	clock = 120.0
	var t := Terrain.new()
	t.generate(int(Net.args.get("seed", rng.randi())))
	_build_world(t.pack())
	t.free()
	quiet = true
	_populate()
	quiet = false

func _populate() -> void:
	var a := rng.randf() * TAU
	var beach := func(turn: float, inland: float) -> Vector3:
		var r := terrain.shore(a + turn) - inland
		var d := Vector2.from_angle(a + turn) * r
		return terrain.at(d.x, d.y)
	camp = beach.call(0.0, 7.0)
	var taken: Array[Vector3] = [camp]
	# Angeschwemmtes am Startplatz
	for e in [["barrel", -0.09, 4.0], ["barrel", -0.13, 6.5], ["crate", 0.08, 5.0], ["crate", 0.11, 7.5], ["anchor", 0.16, 2.5], ["p_wood", 0.05, 9.0], ["p_wood", -0.05, 9.5], ["p_pitcher", 0.03, 5.0]]:
		var p: Vector3 = beach.call(e[1], e[2])
		_spawn(e[0], p, rng.randf() * TAU)
		taken.append(p)
	var place := func(type: String, count: int, lo: float, hi: float, gap: float) -> void:
		var tries := 0
		while count > 0 and tries < 6000:
			tries += 1
			var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 74.0
			var at := terrain.at(p.x, p.y)
			if at.y < lo or at.y > hi or absf(terrain.height(p.x + 1, p.y) - at.y) > 0.75 or absf(terrain.height(p.x, p.y + 1) - at.y) > 0.75:
				continue
			var free := true
			for q in taken:
				if Vector2(q.x - at.x, q.z - at.z).length_squared() < gap * gap:
					free = false
					break
			if not free:
				continue
			taken.append(at)
			_spawn(type, at, rng.randf() * TAU)
			count -= 1
	place.call("spring", 1, 2.4, 6.0, 6.0)
	place.call("chest", Catalog.CHESTS, 1.4, 30.0, 14.0)
	place.call("palm", 34, 0.9, 1.7, 4.5)
	place.call("palm", 46, 1.7, 30.0, 4.5)
	place.call("bamboo", 26, 1.5, 30.0, 4.0)
	place.call("pile", 14, 1.0, 30.0, 6.0)
	place.call("tuft", 80, 1.7, 30.0, 2.4)
	place.call("p_stone", 40, 0.5, 30.0, 2.4)
	place.call("p_wood", 22, 0.3, 1.2, 2.6)
	place.call("p_coconut", 16, 0.5, 5.0, 2.4)
	for i in 11:
		_spawn_crab()
	_stock()

## Fische und Haie auffüllen
func _stock() -> void:
	var n := Fish.COUNT.duplicate()
	for f in fishes.values():
		n[f.kind] -= 1
	for k in n:
		for i in n[k]:
			var f := _make_fish(next_crab, k, Vector3.ZERO)
			next_crab = next_crab % 60000 + 1
			f.shy = k == "fish" and i % 4 == 0   # drei von vier Fischen bleiben im flachen Wasser
			f.position = f._sea(rng.randf() * TAU, f.out())
			f.roam()

func _make_fish(id: int, kind: String, p: Vector3) -> Fish:
	var f := Fish.new()
	f.id = id
	f.kind = kind
	f.game = self
	f.position = p
	fishes[id] = f
	add_child(f)
	return f

func warn_shark(id: int) -> void:
	_tell(id, "Ein Hai hat dich entdeckt! Raus aus dem Wasser!", Color(1, 0.45, 0.35))
	_one(id, "cl_sound", ["shark", players[id].net_pos])

func _spawn_crab() -> void:
	for tries in 40:
		var a := rng.randf() * TAU
		var d := Vector2.from_angle(a) * (terrain.shore(a) - rng.randf_range(0.0, 8.0))
		var p := terrain.at(d.x, d.y)
		var near := false
		for q in players.values():
			near = near or q.net_pos.distance_to(p) < 16.0
		if not near and p.distance_to(camp) > 9.0:
			_make_crab(next_crab, p)
			next_crab = next_crab % 60000 + 1
			return

func _make_crab(id: int, p: Vector3) -> Crab:
	var c := Crab.new()
	c.id = id
	c.game = self
	c.position = p
	c.rotation.y = randf() * TAU
	crabs[id] = c
	add_child(c)
	return c

# --- Spielstand -----------------------------------------------------------------

func _thing_list() -> Array:
	var list := []
	for t in things.values():
		list.append([t.id, t.type, t.position, t.rotation.y, t.hp, t.parent_id, t.data, t.crew])
	return list

func world_state() -> Array:
	return [terrain.pack(), _thing_list(), phase, clock]

func _remember(id: int) -> void:
	var s: Dictionary = stats[id]
	known[s.pid] = {"slots": s.inv.slots.duplicate(true), "hp": s.hp if s.alive else 60.0, "hunger": s.hunger, "thirst": s.thirst,
		"loaded": s.loaded, "gold": s.gold, "crew": s.crew, "bed": s.bed, "pos": players[id].net_pos, "skin": roster[id].skin}

func save() -> void:
	if save_path == "" or terrain == null or phase != PLAY:
		return
	for id in stats:
		_remember(id)
	var f := FileAccess.open(save_path + ".neu", FileAccess.WRITE)
	if f == null:
		return
	f.store_var({"format": SAVE_FORMAT, "map": terrain.pack(), "things": _thing_list(), "regrow": regrow, "clock": clock, "known": known, "camp": camp, "owner": owner_crew, "tidy": true})
	f.close()
	DirAccess.rename_absolute(save_path + ".neu", save_path)

static func saved(path := "user://insel_allein.dat") -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	var d = f.get_var() if f else null
	return d if d is Dictionary and d.get("format", 0) == SAVE_FORMAT else {}

func _load() -> bool:
	if save_path == "":
		return false
	var d := saved(save_path)
	if d.is_empty():
		return false
	_build_world(d.map)
	quiet = true
	for t in d.things:
		if t[1] in ["skull", "hoard"] or (t[1] == "p_gold" and not d.has("tidy")):
			continue   # lag bis 0.2.1 auf der Insel herum
		if t[1] == "boat":
			t[6] = []   # niemand sitzt mehr darin
		cl_thing(t)
		next_id = maxi(next_id, t[0] + 1)
	regrow = d.regrow
	clock = d.clock
	known = d.known
	camp = d.camp
	owner_crew = d.owner
	_unearth()
	for i in 11:
		_spawn_crab()
	_stock()
	quiet = false
	return true

func _forget() -> void:
	if save_path != "" and FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)

# --- Dinge: anlegen, entfernen, ändern --------------------------------------------

func _spawn(type: String, pos: Vector3, yaw: float, parent := 0, hp := -1.0, data = null, crew := 0) -> int:
	var id := next_id
	next_id += 1
	_all("cl_thing", [[id, type, pos, yaw, hp if hp >= 0.0 else float(Catalog.thing(type).get("hp", 1)), parent, data, crew]])
	return id

func _all(method: String, args: Array) -> void:
	if not quiet:
		for id in roster:
			if id != 1:
				callv("rpc_id", [id, method] + args)
	callv(method, args)

func _one(id: int, method: String, args: Array) -> void:
	if id == 1:
		callv(method, args)
	else:
		callv("rpc_id", [id, method] + args)

@rpc("authority", "reliable")
func cl_thing(d: Array) -> void:
	if things.has(d[0]):
		return
	var t := Thing.new()
	t.game = self
	t.setup(d, visual)
	add_child(t)
	things[d[0]] = t
	if t.def.kind == "boat":
		boats[t.id] = t
	if visual and terrain and not t.def.kind in ["node", "pickup", "boat"]:
		terrain.clear(t.position, {"build": 2.4, "ship": 6.0}.get(t.def.kind, 1.2))
	if ready_to_play and t.def.kind in ["build", "fire", "desk", "ship"]:
		fx.sound("build", t.position)
		fx.puff(t.position + Vector3.UP * 0.6, Color(0.6, 0.5, 0.36), 12)

func _free_thing(id: int) -> void:
	var t: Thing = things.get(id)
	if t:
		things.erase(id)
		boats.erase(id)
		t.queue_free()

@rpc("authority", "reliable")
func cl_gone(id: int, broken: bool) -> void:
	var t: Thing = things.get(id)
	if t and broken and ready_to_play:
		fx.sound("rustle" if t.def.has("soft") else "break", t.position)
		fx.puff(t.position + Vector3.UP * 0.6, Color(0.45, 0.5, 0.25) if t.def.kind == "node" and t.type != "pile" else Color(0.5, 0.45, 0.4), 20)
	_free_thing(id)

@rpc("authority", "reliable")
func cl_hp(id: int, hp: float) -> void:
	var t: Thing = things.get(id)
	if t:
		if hp < t.hp:
			t.punch()
			fx.sound("stone" if t.type == "pile" else "chop", t.position)
			fx.puff(t.position + Vector3.UP * 0.8, Color(0.55, 0.52, 0.48) if t.type == "pile" else Color(0.5, 0.36, 0.2), 6)
		t.hp = hp

@rpc("authority", "reliable")
func cl_data(id: int, v) -> void:
	if things.has(id):
		things[id].set_data(v)

func _set_data(id: int, v) -> void:
	_all("cl_data", [id, v])

@rpc("authority", "reliable")
func cl_sound(n: String, p: Vector3) -> void:
	fx.sound(n, p)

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
	return {"version": Net.version, "phase": PHASE_NAME[phase], "day": day(), "stage": ship_stage(), "count": names.size(),
		"names": [] if Net.password != "" else names, "max": Net.max_players, "locked": Net.password != ""}

@rpc("any_peer", "reliable")
func srv_hello(pname: String, version: String, password: String, pid: String) -> void:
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
	_add_player(id, pname, pid.left(40))

@rpc("authority", "reliable")
func cl_denied(why: String) -> void:
	ended.emit(why)

@rpc("authority", "reliable")
func cl_world(map: Dictionary, list: Array, ph: int, t: float) -> void:
	ready_to_play = false
	_clear()
	_build_world(map)
	for d in list:
		cl_thing(d)
	clock = t
	cl_phase(ph)
	ready_to_play = true

func _kit() -> Dictionary:
	var inv := Inv.new()
	inv.add("pistol", 1)
	inv.add("blueprint", 1)
	return {"inv": inv, "hp": 100.0, "hunger": 75.0, "thirst": 70.0, "loaded": true, "air": 100.0, "gold": 0, "crew": owner_crew, "bed": 0}

func _add_player(id: int, pname: String, pid: String) -> void:
	pname = pname.strip_edges().left(16)
	if pname == "":
		pname = "Spieler"
	for s in stats.values():
		if s.pid == pid:   # dieselbe Kennung zweimal, zum Beispiel zwei Fenster auf einem Rechner
			pid += "+"
	var old: Dictionary = known.get(pid, {})
	var s := _kit()
	if not old.is_empty():
		s.merge({"inv": Inv.new(old.slots), "hp": old.hp, "hunger": old.hunger, "thirst": old.thirst, "loaded": old.loaded, "gold": old.gold, "crew": old.crew, "bed": old.get("bed", 0)}, true)
	s.merge({"pid": pid, "alive": true, "respawn": 0.0, "hit_t": 0.0})
	roster[id] = {"name": pname, "skin": old.get("skin", (known.size() + roster.size()) % 2)}
	stats[id] = s
	_all("cl_roster", [roster])
	_put(id, old.pos + Vector3.UP * 0.2 if not old.is_empty() else spawn_point(id))
	_send_inv(id)
	_say("%s ist %s." % [pname, "wieder da" if not old.is_empty() else "gestrandet"], Color(0.6, 1, 0.7))
	if Net.dedicated:
		print("Beigetreten: %d (%d Spieler)" % [id, roster.size()])

func _peer_left(id: int) -> void:
	if not roster.has(id):
		return
	stats[id].inv.close()
	_leave_boat(id)
	_remember(id)
	var n: String = roster[id].name
	roster.erase(id)
	stats.erase(id)
	_all("cl_roster", [roster])
	_say("%s ist gegangen." % n, Color(1, 0.8, 0.5))
	if Net.dedicated:
		print("Gegangen: %d (%d Spieler)" % [id, roster.size()])
	if roster.is_empty() and phase != PLAY:
		_restart()
	save()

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
			p.skin = roster[id].skin
			p.name = "P%d" % id
			players[id] = p
			add_child(p)
		players[id].set_label(roster[id].name)

func spawn_point(id: int) -> Vector3:
	var p := camp + Vector3(1.6, 0, 0).rotated(Vector3.UP, maxi(0, roster.keys().find(id)) * TAU / 8)
	return terrain.at(p.x, p.z) + Vector3.UP * 0.15

## Wo man nach dem Tod aufwacht: neben der Hängematte, in der man zuletzt geschlafen hat, sonst am Strand
func _wake_up(id: int) -> Vector3:
	var s: Dictionary = stats[id]
	if s.bed != 0:
		var t: Thing = things.get(s.bed)
		if t and t.type == "hammock":
			return t.position + Vector3(0, 0.1 - Catalog.HANG_H, 0.75).rotated(Vector3.UP, t.rotation.y)
		s.bed = 0
		_tell(id, "Deine Hängematte ist weg, du wachst am Strand auf.")
	return spawn_point(id)

func _put(id: int, p: Vector3) -> void:
	players[id].net_pos = p
	players[id].position = p
	_one(id, "cl_place", [p])

@rpc("authority", "reliable")
func cl_place(p: Vector3) -> void:
	if players.has(me):
		players[me].position = p
		players[me].velocity = Vector3.ZERO

func _say(text: String, col := Color.WHITE) -> void:
	_all("cl_say", [text, col])

func _tell(id: int, text: String, col := Color(1, 0.85, 0.6)) -> void:
	_one(id, "cl_say", [text, col])

@rpc("authority", "reliable")
func cl_say(text: String, col: Color) -> void:
	message.emit(text, col)

# --- Takt -----------------------------------------------------------------------

func _process(dt: float) -> void:
	if phase == PLAY and not roster.is_empty():
		clock += dt
	if phase == SAIL:
		_sail(dt)
	elif phase == WON:
		phase_t += dt
	if env:
		env.update(self)
	if visual and terrain and terrain.sea_mat:
		var list := PackedVector4Array()
		for b in boats.values():
			if list.size() < 8:
				list.append(Vector4(b.position.x, b.position.z, b.rotation.y, 1.0))
		list.resize(8)
		terrain.sea_mat.set_shader_parameter("boats", list)
	var p: Player = players.get(me)
	if visual and p and terrain:
		var flat := Vector2(p.position.x, p.position.z)
		Sfx.surf_at(terrain.shore(flat.angle()) - flat.length())

func _physics_process(dt: float) -> void:
	if not is_server:
		return
	second_t -= dt
	if second_t <= 0.0:
		second_t = 1.0
		_write_status()
		if not roster.is_empty():
			_all("cl_time", [clock])
			_grow()
	if roster.is_empty():
		return
	if phase == PLAY:
		save_t -= dt
		if save_t <= 0.0:
			save_t = 60.0
			save()
		_players_tick(dt)
		_fires(dt)
		for c in crabs.values():
			c.think(dt)
		for f in fishes.values():
			f.think(dt)
	elif phase == SAIL and phase_t > SAIL_TIME:
		_all("cl_phase", [WON])
	elif phase == WON and phase_t > 16.0:
		_restart()
	sync_t -= dt
	if sync_t <= 0.0:
		sync_t = 0.05
		_send_state()

@rpc("authority", "unreliable_ordered")
func cl_time(t: float) -> void:
	clock = t

func _grow() -> void:
	for i in range(regrow.size() - 1, -1, -1):
		var r: Array = regrow[i]
		if r[0] > clock:
			continue
		var free := true
		for p in players.values():
			free = free and p.net_pos.distance_to(r[2]) > 6.0
		for t in things.values():
			if t.def.kind in ["build", "ship", "fire", "desk"] and t.position.distance_to(r[2]) < (7.0 if t.type == "ship" else 2.6):
				free = false
		regrow.remove_at(i)
		if free:
			_spawn(r[1], r[2], r[3])
		else:
			regrow.append([clock + 30.0, r[1], r[2], r[3]])
	# Geplünderte Truhen verschwinden, irgendwo auf der Insel taucht später eine neue auf
	var chests := 0
	for t in things.values():
		if t.type == "chest":
			chests += 1
			if t.data != null and clock - float(t.data) > 150.0:
				_all("cl_gone", [t.id, false])
	if chests < Catalog.CHESTS and rng.randf() < 0.003:
		_hide_chest()
	# Lose Steine spült es nach. Ohne sie käme man nach dem Verlust der Spitzhacke nie mehr an eine neue
	if things.values().filter(func(t): return t.type == "p_stone").size() < 15 and rng.randf() < 0.1:
		var a := rng.randf() * TAU
		var d := Vector2.from_angle(a) * (terrain.shore(a) - rng.randf_range(3.0, 9.0))
		var at := terrain.at(d.x, d.y)
		if things.values().all(func(t): return t.position.distance_to(at) > (3.0 if t.def.kind in ["build", "ship"] else 1.2)):
			_spawn("p_stone", at, rng.randf() * TAU)
	if crabs.size() < 11 and rng.randf() < 0.03:
		_spawn_crab()
	if rng.randf() < 0.03:
		_stock()

# --- Fischerboot ------------------------------------------------------------------

func boat_of(id: int) -> Thing:
	for b in boats.values():
		if id in b.data:
			return b
	return null

func _leave_boat(id: int) -> Thing:
	var b := boat_of(id)
	if b:
		_set_data(b.id, b.data.filter(func(e): return e != id))
	return b

## Aussteigen: neben das Boot, möglichst zum Ufer hin
@rpc("any_peer", "call_local", "reliable")
func srv_leave() -> void:
	var id := _acting()
	if id == 0:
		return
	var b := _leave_boat(id)
	if b == null:
		return
	var best := Vector3.ZERO
	var top := -1e9
	for v in [Vector3(1.4, 0, 0), Vector3(-1.4, 0, 0), Vector3(0, 0, -2.7), Vector3(0, 0, 2.7)]:
		var p: Vector3 = b.position + v.rotated(Vector3.UP, b.rotation.y)
		var h := terrain.height(p.x, p.z)
		if h > top:
			top = h
			best = Vector3(p.x, maxf(h + 0.1, Terrain.WATER - 1.2), p.z)
	_put(id, best)

## Wasser unter dem Kiel. Unter 0 sitzt das Boot auf.
func boat_room(p: Vector3, yaw: float) -> float:
	var room := 1e9
	for z in [-1.9, 0.0, 1.9]:
		var q := p + Vector3(0, 0, z).rotated(Vector3.UP, yaw)
		room = minf(room, Terrain.WATER - 0.2 - terrain.height(q.x, q.z))
	var s := ship()
	if s:
		room = minf(room, Vector2(p.x - s.position.x, p.z - s.position.z).length() - 6.0)
	return room

## Wer rudert, meldet den Weg des Boots. Der Server prüft Platz und Tempo und gibt ihn weiter.
@rpc("any_peer", "call_local", "unreliable_ordered")
func srv_boat(pos: Vector3, yaw: float) -> void:
	var id := _acting()
	var b := boat_of(id) if id != 0 else null
	if b == null or b.data[0] != id or not pos.is_finite() or not is_finite(yaw):
		return
	pos.y = Catalog.BOAT_Y
	var flat := Vector2(pos.x, pos.z)
	if id != 1 and (pos.distance_to(b.position) > 4.0 or flat.length() > Catalog.BOAT_LIMIT + 1.0 or boat_room(pos, yaw) < minf(boat_room(b.position, b.rotation.y), 0.0) - 0.3):
		return
	b.position = pos
	b.rotation.y = yaw
	for r in roster:
		if r != 1 and r != id:
			cl_boat.rpc_id(r, b.id, pos, yaw)

@rpc("authority", "unreliable_ordered")
func cl_boat(tid: int, pos: Vector3, yaw: float) -> void:
	if boats.has(tid):
		boats[tid].net_pos = pos
		boats[tid].net_yaw = yaw

func _hide_chest() -> void:
	for tries in 60:
		var q := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 74.0
		var at := terrain.at(q.x, q.y)
		var free := at.y > 1.0 and absf(terrain.height(q.x + 1, q.y) - at.y) < 0.6 and absf(terrain.height(q.x, q.y + 1) - at.y) < 0.6
		for t in things.values():
			free = free and Vector2(t.position.x - at.x, t.position.z - at.z).length() > (9.0 if t.def.kind in ["build", "ship"] else 2.0)
		for p in players.values():
			free = free and p.net_pos.distance_to(at) > 20.0
		if free:
			_spawn("chest", at, rng.randf() * TAU)
			return

func _players_tick(dt: float) -> void:
	for id in stats:
		var s: Dictionary = stats[id]
		s.hit_t -= dt
		if not s.alive:
			s.respawn -= dt
			if s.respawn <= 0.0:
				s.merge({"alive": true, "hp": 70.0, "air": 100.0, "hunger": maxf(s.hunger, 40.0), "thirst": maxf(s.thirst, 40.0)}, true)
				_put(id, _wake_up(id))
			continue
		# Luft reicht beim Tauchen für 35 Sekunden
		if players[id].net_pos.y + Player.EYE < Terrain.WATER - 0.05:
			s.air = maxf(0.0, s.air - dt * 100.0 / 35.0)
			if s.air <= 0.0:
				s.hp -= dt * 12.0
				if s.hp <= 0.0:
					_die(id, "ist ertrunken")
					continue
		else:
			s.air = minf(100.0, s.air + dt * 40.0)
		s.hunger = maxf(0.0, s.hunger - dt * 100.0 / 1200.0)
		s.thirst = maxf(0.0, s.thirst - dt * 100.0 / 840.0)
		if s.hunger <= 0.0 or s.thirst <= 0.0:
			s.hp -= dt * (0.8 if s.hunger > 0.0 or s.thirst > 0.0 else 1.6)
			if s.hp <= 0.0:
				_die(id, "ist %s" % ("verdurstet" if s.thirst <= 0.0 else "verhungert"))
		elif s.hunger > 40.0 and s.thirst > 40.0:
			s.hp = minf(100.0, s.hp + dt * 1.2)

func _die(id: int, how: String) -> void:
	_leave_boat(id)
	stats[id].hp = 0.0
	stats[id].alive = false
	stats[id].respawn = 8.0
	_say("%s %s." % [roster[id].name, how], Color(1, 0.5, 0.4))

func hurt_player(id: int, dmg: float, from: Vector3, how := "wurde von einer Krabbe besiegt") -> void:
	var s: Dictionary = stats.get(id, {})
	if s.is_empty() or not s.alive or phase != PLAY:
		return
	s.hp -= dmg
	_one(id, "cl_hurt", [from])
	if s.hp <= 0.0:
		_die(id, how)

@rpc("authority", "reliable")
func cl_hurt(from: Vector3) -> void:
	if players.has(me):
		players[me].on_hurt(from)

func _fires(dt: float) -> void:
	for t in things.values():
		if t.def.kind != "fire" or not t.data is Array:
			continue
		for i in t.data.size():
			if t.data[i][1] > 0.0:
				t.data[i][1] = maxf(0.0, t.data[i][1] - dt)
				if t.data[i][1] == 0.0:
					_set_data(t.id, t.data.duplicate(true))
					_all("cl_sound", ["done", t.position])

@rpc("any_peer", "call_local", "unreliable_ordered")
func srv_state(pos: Vector3, yaw: float, pitch: float, sel: int, flags: int) -> void:
	var p: Player = players.get(_sender())
	if not is_server or p == null or not pos.is_finite():
		return
	p.net_pos = pos.clamp(Vector3(-99, -20, -99), Vector3(99, 60, 99))
	p.net_yaw = yaw
	p.net_pitch = pitch
	p.sel = clampi(sel, 0, Inv.BAR - 1)
	p.flags = flags

func _send_state() -> void:
	var pl := []
	for id in players:
		var p: Player = players[id]
		var s: Dictionary = stats.get(id, {})
		if not s.is_empty():
			pl.append([id, p.net_pos, p.net_yaw, p.net_pitch, p.flags, s.hp if s.alive else -maxf(s.respawn, 0.1), s.hunger, s.thirst, s.air])
	var buf := PackedByteArray()
	buf.resize((crabs.size() + fishes.size()) * 10)
	var o := 0
	for c in crabs.values() + fishes.values():
		var id: int = c.id
		buf.encode_u16(o, id)
		buf.encode_s16(o + 2, int(c.position.x * 100))
		buf.encode_s16(o + 4, int(c.position.y * 100))
		buf.encode_s16(o + 6, int(c.position.z * 100))
		buf.encode_u8(o + 8, int(fposmod(c.rotation.y, TAU) / TAU * 255))
		buf.encode_u8(o + 9, Fish.KINDS.find(c.kind) + 1 if c is Fish else 0)
		o += 10
	for id in roster:
		if id != 1:
			cl_state.rpc_id(id, pl, buf)
	cl_state(pl, buf)

@rpc("authority", "unreliable_ordered")
func cl_state(pl: Array, buf: PackedByteArray) -> void:
	for e in pl:
		var p: Player = players.get(e[0])
		if p == null:
			continue
		p.hp = e[5]
		p.hunger = e[6]
		p.thirst = e[7]
		p.air = e[8]
		if not is_server and e[0] != me:
			p.net_pos = e[1]
			p.net_yaw = e[2]
			p.net_pitch = e[3]
			p.flags = e[4]
	if is_server or terrain == null:
		return
	var seen := {}
	for o in range(0, buf.size() - 9, 10):
		var id := buf.decode_u16(o)
		if dead_crabs.has(id):
			continue
		seen[id] = true
		var pos := Vector3(buf.decode_s16(o + 2), buf.decode_s16(o + 4), buf.decode_s16(o + 6)) / 100.0
		var k := buf.decode_u8(o + 9)
		var all := fishes if k > 0 else crabs
		if not all.has(id):
			if k > 0:
				_make_fish(id, Fish.KINDS[mini(k, 3) - 1], pos)
			else:
				_make_crab(id, pos)
		all[id].net_pos = pos
		all[id].net_yaw = buf.decode_u8(o + 8) / 255.0 * TAU
	for all in [crabs, fishes]:
		for id in all.keys():
			if not seen.has(id):
				all[id].queue_free()
				all.erase(id)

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
	f.store_string(JSON.stringify({"version": Net.version, "name": Net.server_name, "phase": PHASE_NAME[phase], "laeuft": not roster.is_empty(),
		"tag": day(), "abschnitt": ship_stage(), "abschnitte": Catalog.SHIP.size(), "spieler": names, "max": Net.max_players, "zeit": int(Time.get_unix_time_from_system())}))
	f.close()
	DirAccess.rename_absolute(tmp, Net.status_file)

# --- Wünsche der Spieler -----------------------------------------------------------

func _sender() -> int:
	var s := multiplayer.get_remote_sender_id()
	return s if s != 0 else 1

## Nummer des Absenders, wenn er gerade handeln darf, sonst 0
func _acting() -> int:
	var id := _sender()
	return id if is_server and phase == PLAY and stats.has(id) and stats[id].alive else 0

func _send_inv(id: int) -> void:
	var s: Dictionary = stats[id]
	for e in s.inv.spill:
		_drop(id, e[0], e[1])
	s.inv.spill.clear()
	_one(id, "cl_inv", [s.inv.slots.duplicate(true), s.loaded])

@rpc("authority", "reliable")
func cl_inv(list: Array, has_shot: bool) -> void:
	bag.slots = list
	loaded = has_shot
	inv_changed.emit()

func _give(id: int, item: String, n: int) -> void:
	var over: int = stats[id].inv.add(item, n)
	if item == "gold":
		stats[id].gold += n
	if over > 0:
		_drop(id, item, over)
		_tell(id, "Dein Rucksack ist voll.")
	_send_inv(id)
	if over < n:
		_one(id, "cl_got", [item, n - over])

@rpc("authority", "reliable")
func cl_got(item: String, n: int) -> void:
	got.emit(item, n)
	if visual:
		Sfx.play("pickup", 0.08)

func _drop(id: int, item: String, n: int) -> void:
	var p: Player = players[id]
	var a := p.net_yaw + rng.randf_range(-0.5, 0.5)
	var dir := Vector3(-sin(a), 0, -cos(a))
	# Nicht durch eine Wand werfen, und im Haus auf den Boden statt darunter
	var chest := p.net_pos + Vector3.UP
	var q := PhysicsRayQueryParameters3D.create(chest, chest + dir * 1.5, Catalog.SOLID)
	var b := boat_of(id)
	if b:
		q.exclude = [b.get_rid()]
	var wall := get_world_3d().direct_space_state.intersect_ray(q)
	var at := chest + dir * (1.3 if wall.is_empty() else maxf(chest.distance_to(wall.position) - 0.25, 0.0))
	at.y = maxf(_surface(at), Terrain.WATER - 1.2)   # im tiefen Wasser treibt es in Reichweite
	_spawn("p_" + item, at, rng.randf() * TAU, 0, n)

## Höhe der nächsten Fläche unter einem Punkt: Hausboden, Treppe oder Insel
func _surface(from: Vector3, without: Thing = null) -> float:
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 30.0, Catalog.L_STRUCT | Catalog.L_TERRAIN)
	if without:
		q.exclude = [without.get_rid()]
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	return h.position.y if not h.is_empty() else terrain.height(from.x, from.z)

## Fundstücke im Grundriss eines Hausbodens, deren Höhe über dem Boden zwischen lo und hi liegt
func _on_floor(f: Thing, lo: float, hi: float) -> Array:
	return things.values().filter(func(t):
		var d: Vector3 = (t.position - f.position).rotated(Vector3.UP, -f.rotation.y)
		return t.def.kind == "pickup" and absf(d.x) < 1.5 and absf(d.z) < 1.5 and d.y > lo and d.y < hi)

func _move_pickup(t: Thing, y: float) -> void:
	_all("cl_gone", [t.id, false])
	_spawn(t.type, Vector3(t.position.x, y, t.position.z), t.rotation.y, 0, t.hp)

## Was unter einem Hausboden begraben liegt, kommt obenauf
func _unearth() -> void:
	for f in things.values():
		if f.type == "h_floor":
			for t in _on_floor(f, -1.2, 0.05):
				_move_pickup(t, f.position.y + 0.1)

@rpc("any_peer", "call_local", "reliable")
func srv_inv(op: String, i: int) -> void:
	var id := _acting()
	if id == 0:
		return
	var inv: Inv = stats[id].inv
	match op:
		"left": inv.click(i, false)
		"right": inv.click(i, true)
		"quick": inv.quick(i)
		"craft", "craftall":
			var r := inv.recipe()
			if r >= 0 and inv.craft(op == "craftall") > 0:
				_one(id, "cl_made", [Catalog.RECIPES[r].out])
		"fill":
			if not inv.fill(i):
				var lack := inv.missing(i) if i >= 0 and i < Catalog.RECIPES.size() else {}
				_tell(id, "Dir fehlt noch: %s." % Catalog.cost_text(lack) if not lack.is_empty() else "Das Handwerksfeld ist voll.")
		"close": inv.close()
		"drop", "dropall":
			if i >= 0 and i < Inv.SIZE and inv.slots[i] != null:
				var s = inv.slots[i]
				var n: int = s[1] if op == "dropall" else 1
				_drop(id, s[0], n)
				inv.use_slot(i, n)
	_send_inv(id)

@rpc("authority", "reliable")
func cl_made(item: String) -> void:
	if visual:
		Sfx.play("craft", 0.05)
		message.emit("%s hergestellt" % Catalog.ITEMS[item].name, Color(0.7, 1, 0.8))

func _reach(id: int, t: Thing) -> bool:
	return t != null and players[id].net_pos.distance_to(t.position) < (13.0 if t.type == "ship" else 6.5)

func _held(id: int, sel: int) -> String:
	return stats[id].inv.item_at(clampi(sel, 0, Inv.BAR - 1))

## Linke Maustaste auf etwas zum Ernten
@rpc("any_peer", "call_local", "reliable")
func srv_hit(tid: int, sel: int) -> void:
	var id := _acting()
	var t: Thing = things.get(tid)
	if id == 0 or not _reach(id, t) or t.def.kind != "node" or stats[id].hit_t > 0.0:
		return
	stats[id].hit_t = 0.3
	var pick := _held(id, sel) == "pick"
	match t.type:
		"tuft": _give(id, "grass", 2)
		"bamboo": _give(id, "bamboo", 1)
		"palm":
			if not pick:
				_shake(id, t)
				return
			_give(id, "wood", 1)
			if t.hp <= 1.0:
				_give(id, "wood", 1)
				_give(id, "leaf", 3)
				if t.data == null:
					_nut(t)
		"pile":
			if not pick:
				_tell(id, "Dafür brauchst du eine Spitzhacke.")
				return
			_give(id, "stone", 1)
			if int(t.hp) % 3 == 1:   # jeder dritte Schlag
				_give(id, "flint", 1)
	if t.hp <= 1.0:
		if t.def.has("regrow"):
			regrow.append([clock + t.def.regrow * rng.randf_range(0.9, 1.3), t.type, t.position, t.rotation.y])
		_all("cl_gone", [tid, true])
	else:
		_all("cl_hp", [tid, t.hp - 1.0])

## Ohne Werkzeug an der Palme rütteln: nach drei Schlägen fällt eine Kokosnuss, einmal je Palme
func _shake(id: int, t: Thing) -> void:
	_all("cl_hp", [t.id, t.hp - 0.001])
	var n := roundi((ceilf(t.hp) - t.hp) * 1000.0)
	if t.data == null and n >= 3:
		_nut(t)
		_set_data(t.id, true)
	elif n == 1 or n == 6:
		_tell(id, "Holz bekommst du mit einer Spitzhacke." if t.data != null else "Rüttle weiter, da hängt eine Kokosnuss. Holz gibt es mit einer Spitzhacke.")

func _nut(t: Thing) -> void:
	var p := t.position + Vector3(1.1, 0, 0).rotated(Vector3.UP, rng.randf() * TAU)
	_spawn("p_coconut", terrain.at(p.x, p.z), rng.randf() * TAU)

@rpc("any_peer", "call_local", "reliable")
func srv_stab(cid: int, sel: int) -> void:
	var id := _acting()
	var c: Node3D = crabs.get(cid, fishes.get(cid))
	if id == 0 or c == null or stats[id].hit_t > 0.0 or players[id].net_pos.distance_to(c.position) > 6.0:
		return
	stats[id].hit_t = 0.3
	var item := _held(id, sel)
	var dmg: float = Catalog.ITEMS[item].get("dmg", 5.0) if item != "" else 5.0
	if c is Fish:
		_hurt_fish(id, c, dmg if item == "spear" else 0.0)   # Fische erwischt man nur mit dem Speer
	else:
		_hurt_crab(c, dmg, players[id].net_pos)

func _hurt_fish(id: int, f: Fish, dmg: float) -> void:
	if dmg <= 0.0:
		_tell(id, "Dafür brauchst du einen Speer.")
	f.hurt(dmg, players[id].net_pos)
	var dead := f.hp <= 0.0
	_all("cl_crab_hit", [f.id, f.position, dead])
	if dead:
		_give(id, f.kind + "_raw", 1)
	elif f.kind == "shark" and f.tired > 100.0:
		_say("%s hat den Hai verjagt." % roster[id].name, Color(0.7, 1, 0.8))

func _hurt_crab(c: Crab, dmg: float, by: Vector3) -> void:
	c.hurt(dmg, by)
	_all("cl_crab_hit", [c.id, c.position, c.hp <= 0.0])
	if c.hp <= 0.0:
		_spawn("p_crab_raw", c.position, c.rotation.y)

@rpc("authority", "reliable")
func cl_crab_hit(cid: int, p: Vector3, dead: bool) -> void:
	var c: Node3D = crabs.get(cid, fishes.get(cid))
	fx.sound("splash" if c is Fish else "crack", p)
	fx.puff(p + Vector3.UP * 0.2, Color(0.35, 0.5, 0.62) if c is Crab else Color(0.6, 0.12, 0.1), 8)
	if c:
		c.flash = 1.0
		if dead:
			dead_crabs[cid] = true
			crabs.erase(cid)
			fishes.erase(cid)
			c.queue_free()

## Der eine Schuss der Pistole
@rpc("any_peer", "call_local", "reliable")
func srv_shot(sel: int, from: Vector3, to: Vector3, cid: int) -> void:
	var id := _acting()
	if id == 0 or _held(id, sel) != "pistol" or not stats[id].loaded or not from.is_finite() or not to.is_finite():
		return
	stats[id].loaded = false
	_send_inv(id)
	_all("cl_shot", [id, from, to])
	var c: Node3D = crabs.get(cid, fishes.get(cid))
	if c and c.position.distance_to(to) < 3.0:
		if c is Fish:
			_hurt_fish(id, c, 200.0)
		else:
			_hurt_crab(c, 200.0, from)

@rpc("authority", "reliable")
func cl_shot(id: int, from: Vector3, to: Vector3) -> void:
	fx.sound("shot", from)
	if id != me:
		fx.smoke(from + (to - from).normalized() * 0.8)
	fx.puff(to, Color(0.6, 0.55, 0.45), 6)

## Rechte Maustaste: essen oder trinken
@rpc("any_peer", "call_local", "reliable")
func srv_eat(sel: int) -> void:
	var id := _acting()
	if id == 0:
		return
	var item := _held(id, sel)
	if item == "" or not Catalog.ITEMS[item].has("food"):
		return
	var s: Dictionary = stats[id]
	var d: Dictionary = Catalog.ITEMS[item]
	if (d.food[0] == 0.0 or s.hunger > 99.0) and s.thirst > 99.0:
		_tell(id, "Du bist satt.")
		return
	s.hunger = minf(100.0, s.hunger + d.food[0])
	s.thirst = minf(100.0, s.thirst + d.food[1])
	s.inv.use_slot(sel)
	if d.has("leaves"):
		s.inv.slots[sel] = [d.leaves, 1]
	_send_inv(id)
	_all("cl_sound", ["eat" if d.food[0] > 10.0 else "drink", players[id].net_pos + Vector3.UP * 1.5])

## Taste E
@rpc("any_peer", "call_local", "reliable")
func srv_use(tid: int, sel: int) -> void:
	var id := _acting()
	var t: Thing = things.get(tid)
	if id == 0 or not _reach(id, t):
		return
	var s: Dictionary = stats[id]
	var item := _held(id, sel)
	match t.def.kind:
		"pickup":
			_all("cl_gone", [tid, false])
			_give(id, t.def.item, int(t.hp))
		"build":
			if t.def.has("door"):
				_set_data(tid, t.data != true)
				_all("cl_sound", ["build", t.position])
		"spring":
			if item == "pitcher":
				s.inv.slots[sel] = ["pitcher_full", 1]
				_send_inv(id)
			else:
				s.thirst = minf(100.0, s.thirst + 25.0)
			_all("cl_sound", ["drink", t.position])
		"chest":
			if t.data == null:
				_set_data(tid, clock)
				_all("cl_sound", ["build", t.position])
				var loot := Catalog.LOOT.duplicate()
				if rng.randf() < Catalog.EXTRA_CHANCE:
					loot.append(Catalog.LOOT_EXTRA[rng.randi() % Catalog.LOOT_EXTRA.size()])
				if rng.randf() < Catalog.SPYGLASS_CHANCE and s.inv.count("spyglass") == 0:
					loot.append(["spyglass", 1, 1])
				var found := []
				for l in loot:
					var n := rng.randi_range(l[1], l[2])
					_give(id, l[0], n)
					found.append("%d %s" % [n, Catalog.ITEMS[l[0]].name])
				_tell(id, "In der Truhe: " + ", ".join(found), Color(1, 0.85, 0.45))
		"boat":
			if boat_of(id) == null and t.data.size() < Catalog.SEATS.size():
				_set_data(tid, t.data + [id])
		"hammock":
			s.bed = tid
			_all("cl_sound", ["rustle", t.position])
			_one(id, "cl_sleep", [])
		"fire":
			_use_fire(id, t, sel, item)
		"desk":
			_use_desk(id, t)
		"ship":
			_use_ship(id, t)

@rpc("authority", "reliable")
func cl_sleep() -> void:
	if visual:
		slept.emit()
	message.emit("Gut geschlafen! Hier wachst du ab jetzt wieder auf, wenn du stirbst.", Color(0.7, 1, 0.8))

## Auf dem Tisch liegt die Blaupause, ohne sie geht der Schiffsbau nicht
func _use_desk(id: int, t: Thing) -> void:
	if t.data != true:
		if stats[id].inv.count("blueprint") == 0:
			_tell(id, "Du hast keine Blaupause dabei.")
			return
		_set_data(t.id, true)
		_all("cl_sound", ["rustle", t.position])
		_say("%s hat die Blaupause ausgebreitet. Jetzt könnt ihr am Strand das Schiff bauen." % roster[id].name, Color(0.7, 1, 0.8))
		return
	var n := ship_stage()
	if n < Catalog.SHIP.size():
		_tell(id, "Als Nächstes: %s (%s)" % [Catalog.SHIP[n].name, Catalog.cost_text(Catalog.SHIP[n].cost)], Color(0.7, 0.9, 1))

func has_plan() -> bool:
	for t in things.values():
		if t.type == "desk" and t.data == true:
			return true
	return false

func _use_fire(id: int, t: Thing, sel: int, item: String) -> void:
	var list: Array = t.data.duplicate(true) if t.data is Array else []
	var done := -1
	for i in list.size():
		if list[i][1] <= 0.0:
			done = i
	var raw: bool = item != "" and Catalog.ITEMS[item].has("cooks")
	if raw and list.size() < 4:
		list.append([item, Catalog.COOK_TIME])
		stats[id].inv.use_slot(sel)
		_send_inv(id)
		_all("cl_sound", ["sizzle", t.position])
	elif done >= 0:
		var food: String = Catalog.ITEMS[list.pop_at(done)[0]].cooks
		_give(id, food, 1)
	elif raw:
		_tell(id, "Auf dem Feuer ist kein Platz mehr.")
		return
	else:
		_tell(id, "Es brät noch." if not list.is_empty() else "Nimm eine rohe Krabbe oder einen rohen Fisch in die Hand.")
		return
	_set_data(t.id, list)

# --- Schiff ---------------------------------------------------------------------

func ship() -> Thing:
	for t in things.values():
		if t.type == "ship":
			return t
	return null

func ship_stage() -> int:
	var s := ship()
	return s.data.stage if s and s.data is Dictionary else 0

## Liegeplatz am Ufer in der Richtung, in der der Spieler steht: Bug zum Meer
func ship_spot(p: Vector3) -> Dictionary:
	var a := Vector2(p.x, p.z).angle()
	var r := terrain.shore(a) + 3.5
	var d := Vector2.from_angle(a) * r
	return {"pos": Vector3(d.x, Terrain.WATER - 0.75, d.y), "yaw": atan2(d.x, d.y), "parent": 0}

func check_place(type: String, pos: Vector3, yaw: float, parent: int, who: Vector3) -> String:
	if type == "ship":
		if not has_plan():
			return "Stellt zuerst einen Tisch auf und breitet die Blaupause darauf aus."
		if ship():
			return "Euer Schiff liegt schon auf der Helling."
		if pos.distance_to(who) > 22.0:
			return "Geh zum Strand, dort kannst du das Schiff bauen."
		for t in things.values():
			if t.def.kind in ["build", "fire", "desk", "spring"] and t.position.distance_to(pos) < 8.0:
				return "%s steht im Weg." % t.def.name
		return ""
	if type == "hammock":
		return "Zu weit weg." if pos.distance_to(who) > 6.0 else Building.hang(self, pos, yaw).why
	if type == "boat":
		if pos.distance_to(who) > 8.0:
			return "Zu weit weg."
		if boat_room(pos, yaw) < 0.0:
			return "Das Boot braucht tieferes Wasser."
		for b in boats.values():
			if b.position.distance_to(pos) < 3.5:
				return "Hier liegt schon ein Boot."
		return ""
	if type in PLACED:
		if pos.distance_to(who) > 6.0:
			return "Zu weit weg."
		if pos.y < Terrain.WATER + 0.15:
			return "Nicht im Wasser."
		for t in things.values():
			if t.def.kind in ["node", "fire", "desk", "chest", "spring"] and not t.def.has("soft") and t.position.distance_to(pos) < 1.4:
				return "%s steht im Weg." % t.def.name
		return ""
	return Building.check(self, type, pos, yaw, parent, who)

@rpc("any_peer", "call_local", "reliable")
func srv_place(type: String, pos: Vector3, yaw: float, parent: int, sel: int) -> void:
	var id := _acting()
	if id == 0 or not pos.is_finite() or not is_finite(yaw) or not (type in Catalog.BUILD_BAR or type in PLACED + ["ship"]):
		return
	var inv: Inv = stats[id].inv
	var why := ""
	if type == "ship":
		var spot := ship_spot(players[id].net_pos)
		pos = spot.pos
		yaw = spot.yaw
		if _held(id, sel) != "blueprint":
			why = "Dafür brauchst du die Blaupause."
	elif type in PLACED and Catalog.PLACE.get(_held(id, sel), "") != type:
		why = "Das hast du nicht in der Hand."
	elif type in Catalog.BUILD_BAR and not inv.has_all(Catalog.THINGS[type].cost):
		why = "Dir fehlt Holz."
	if why == "":
		why = check_place(type, pos, yaw, parent, players[id].net_pos)
	if why != "":
		_tell(id, why)
		return
	var data = {"stage": 0, "have": {}} if type == "ship" else ([] if type in ["fire", "boat"] else null)
	if type == "hammock":
		var h := Building.hang(self, pos, yaw)
		pos = h.pos
		yaw = h.yaw
		parent = 0
		data = h.data
	if type == "boat":
		pos.y = Catalog.BOAT_Y
	if type in PLACED:
		inv.use_slot(sel)
	elif type != "ship":
		inv.take("wood", Catalog.THINGS[type].cost.wood)
	_send_inv(id)
	# Gras und Fundstücke unter dem neuen Teil wegräumen
	for t in things.values():
		var flat := Vector2(t.position.x - pos.x, t.position.z - pos.z).length()
		if (t.def.has("soft") and flat < 2.0) or (type == "ship" and t.def.kind in ["node", "deco"] and flat < 6.0):
			_all("cl_gone", [t.id, false])
	_spawn(type, pos, yaw, parent, 1.0, data, stats[id].crew)
	if type == "h_floor":
		_unearth()
	if type == "ship":
		_say("%s hat den Bauplatz für den Einmaster abgesteckt." % roster[id].name, Color(0.7, 1, 0.8))

@rpc("any_peer", "call_local", "reliable")
func srv_demolish(tid: int) -> void:
	var id := _acting()
	var t: Thing = things.get(tid)
	if id == 0 or not _reach(id, t) or not ((t.def.kind == "build" or t.type in PLACED)):
		return
	if t.type == "boat" and not t.data.is_empty():
		_tell(id, "Es sitzt noch jemand im Boot.")
		return
	if t.def.kind != "build":
		for e in _pack_up(t):
			_give(id, e, 1)
	else:
		var wood := _tear(tid)
		_give(id, "wood", wood)

## Reisst ein Teil samt allem ab, was daran hängt, und nennt das Holz, das übrig bleibt.
## Was noch an einem anderen Teil Halt findet, bleibt stehen und hängt sich dort an.
func _tear(tid: int) -> int:
	var t: Thing = things[tid]
	var wood: int = t.def.cost.wood
	var kids := []
	for k in things.values():
		if k.parent_id == tid:
			kids.append(k)
	_all("cl_gone", [tid, true])
	if t.type == "h_wall":   # ohne die Wand fällt die Hängematte herunter
		for k in things.values():
			if k.type == "hammock" and tid in k.data.walls:
				for e in _pack_up(k):
					_spawn("p_" + e, k.position + Vector3.DOWN * (Catalog.HANG_H - 0.05), k.rotation.y)
	if t.type == "h_floor":   # was darauf stand, liegt danach am Boden
		for k in things.values():
			if k.def.kind in ["fire", "desk"] and absf(k.position.y - t.position.y) < 0.4 and absf(k.position.x - t.position.x) < 2.0 and absf(k.position.z - t.position.z) < 2.0:
				for e in _pack_up(k):
					_spawn("p_" + e, terrain.at(k.position.x, k.position.z), k.rotation.y)
		for k in _on_floor(t, 0.05, 0.5):
			_move_pickup(k, _surface(k.position, t))
	for k in kids:
		if not things.has(k.id):
			continue
		var hold := 0
		for c in Building.places(things, k.type, k.position):
			if c[2] != k.id and c[0].distance_to(k.position) < 0.05 and not _hangs_on(c[2], k.id):
				hold = c[2]
		if hold != 0:
			k.parent_id = hold
		elif k.type == "h_floor" and k.position.y - terrain.height(k.position.x, k.position.z) < 1.8:
			k.parent_id = 0
		else:
			wood += _tear(k.id)
	return wood

## Feuer oder Tisch wegräumen, liefert die Gegenstände
func _pack_up(t: Thing) -> Array:
	var out := [Catalog.PLACE.find_key(t.type)]
	for c in (t.data if t.type == "fire" else []):
		out.append(c[0] if c[1] > 0.0 else Catalog.ITEMS[c[0]].cooks)
	_all("cl_gone", [t.id, true])
	return out

func _hangs_on(a: int, b: int) -> bool:
	for i in 200:
		if a == b:
			return true
		if a == 0 or not things.has(a):
			return false
		a = things[a].parent_id
	return true

func _use_ship(id: int, t: Thing) -> void:
	var d: Dictionary = t.data.duplicate(true)
	if d.stage >= Catalog.SHIP.size():
		_cast_off(id, t)
		return
	if not has_plan():
		_tell(id, "Ohne ausgebreitete Blaupause auf dem Tisch geht es nicht weiter.")
		return
	var inv: Inv = stats[id].inv
	var gave := {}
	while d.stage < Catalog.SHIP.size():
		var cost: Dictionary = Catalog.SHIP[d.stage].cost
		var full := true
		for k in cost:
			var n := mini(cost[k] - d.have.get(k, 0), inv.count(k))
			if n > 0:
				inv.take(k, n)
				d.have[k] = d.have.get(k, 0) + n
				gave[k] = gave.get(k, 0) + n
			full = full and d.have.get(k, 0) >= cost[k]
		if not full:
			break
		_say("%s fertig!" % Catalog.SHIP[d.stage].name, Color(0.7, 1, 0.8))
		_all("cl_sound", ["stage", t.position])
		d.stage += 1
		d.have = {}
		if d.stage == Catalog.SHIP.size():
			_say("Das Schiff ist fertig. Alle an Bord und ablegen!", Color(1, 0.9, 0.5))
	if gave.is_empty():
		_tell(id, "Es fehlt noch: %s" % Catalog.cost_text(Catalog.SHIP[d.stage].cost, {"": 0} if d.have.is_empty() else d.have))
		return
	_send_inv(id)
	_all("cl_sound", ["build", t.position])
	_set_data(t.id, d)

func _cast_off(_id: int, t: Thing) -> void:
	var missing := []
	for p in stats:
		if not stats[p].alive or players[p].net_pos.distance_to(t.position) > 14.0:
			missing.append(roster[p].name)
	if not missing.is_empty():
		_say("Wartet noch auf: %s" % ", ".join(missing), Color(1, 0.85, 0.6))
		return
	var total := 0
	for s in stats.values():
		total += s.gold
	_all("cl_result", [day(), total])
	_all("cl_phase", [SAIL])
	_forget()

var result := {"day": 1, "gold": 0}

@rpc("authority", "reliable")
func cl_result(d: int, gold: int) -> void:
	result = {"day": d, "gold": gold}

@rpc("authority", "reliable")
func cl_phase(p: int) -> void:
	var changed := p != phase
	phase = p
	phase_t = 0.0
	if changed and visual:
		if p == SAIL:
			Sfx.play("win")
			message.emit("Leinen los!", Color(1, 0.9, 0.5))
	phase_changed.emit()

func _sail(dt: float) -> void:
	phase_t += dt
	var s := ship()
	if s == null:
		return
	var v := minf(phase_t * 0.5, 4.5)
	s.position += s.global_basis.z * v * dt
	s.position.y = move_toward(s.position.y, Terrain.WATER - 1.25, dt * 0.25)
	s.rotation.z = sin(phase_t * 0.8) * 0.025
	s.rotation.x = sin(phase_t * 0.6) * 0.015

func _restart() -> void:
	# Neue Insel, die Verbindung bleibt bestehen
	var keep := {}
	for id in stats:
		keep[id] = stats[id].pid
	_new_island()
	_all("cl_phase", [PLAY])
	var state := world_state()
	for id in roster:
		if id != 1:
			callv("rpc_id", [id, "cl_world"] + state)
		var s := _kit()
		s.merge({"pid": keep[id], "alive": true, "respawn": 0.0, "hit_t": 0.0})
		stats[id] = s
		_put(id, spawn_point(id))
		_send_inv(id)
	save()
