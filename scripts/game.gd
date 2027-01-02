class_name Game
extends Node3D
## Spielablauf. Der Server entscheidet über Insel, Inventare, Krabben und Schiff,
## die Clients zeigen an und melden Bewegung und Wünsche.

const SAVE_FORMAT := 1
const HIT := {"palm": "hack", "bamboo": "bamboo", "pile": "stone", "powder": "stone", "ore_pile": "stone"}
const BREAK := {"palm": "timber", "bamboo": "bamboo_break", "tuft": "grass", "pile": "crumble", "powder": "crumble", "ore_pile": "crumble"}
const PLACED := ["fire", "desk", "furnace", "hammock", "boat", "box", "brine_barrel", "spike_trap","crab_pot"]   # wird aus der Hand aufgestellt

signal message(text: String, color: Color)
signal got(item: String, n: int)
signal inv_changed
signal slept
signal ended(reason: String)
signal chat_changed
signal sea_splash(strength: float)  # local visual breaker impact, never sent or persisted
signal poker_changed
var poker:Poker
var poker_seats:={}
var poker_view:={}
signal answered(text: String)   # Antwort auf einen Wunsch rund ums Bündnis

var is_server := true
var visual := true
var me := 1
var terrain: Terrain      # die Insel in der Mitte, sie bleibt immer wach und gehört dem ersten Bündnis
var isles: Array[Terrain] = []   # alle Inseln, vorn die Heimatinsel
var world := 0            # Zahl, aus der die Karte entsteht
var sea: Sea
var env: DayNight
var weather: Weather
var fx: Fx
var battle: Battle
var treasure: Treasure
var zones: Zones
## Jedes Bündnis hat eine Heimatinsel. Alles Gebaute trägt die Nummer seines Bündnisses, jeder Spieler ebenso.
## Rundherum liegen unbewohnte Inseln, sie schlafen, solange niemand in der Nähe ist.
const CREW_MAX := 6
const PATIENCE := 120.0   # so lange gilt eine Einladung
## Schläge mit der Spitzhacke, bis etwas Gebautes bricht. Anderes Werkzeug und die Faust brauchen dreimal so lange.
const TOUGH := {"wood": 8, "clay": 14, "stone": 24, "fire": 4, "hammock": 3, "desk": 6, "furnace": 16, "boat": 8, "box": 8, "brine_barrel":8, "cabin_stove":16, "spike_trap":8,"crab_pot":6, "barrel": 4, "crate": 4}
const FLOTSAM := ["barrel", "crate"]   # angeschwemmt, lässt sich aufschlagen
const HARD := ["clay", "stone", "furnace", "spike_trap"]   # da hilft nur die Spitzhacke
const HEAL := 120.0        # so lange nach dem letzten Schlag ist alles wieder heil
var crews := {}     # Nummer → {name, isle, camp, also, flag}, auf dem Server dazu seen und map (siehe Treasure), beim Client count und on. flag: Entwurf, siehe FlagFace. also: weitere Inseln, die Mitglieder mitgebracht haben
var invited := {}   # wer einen gerade einlädt: {by, name}, leer: niemand
var my_pid := ""    # unter dieser Kennung kennt einen der Server
var sent := []      # wen das eigene Bündnis gerade eingeladen hat, Peer-Nummern
var things := {}
var traps := {}
var crab_pot_markers:Array=[] # authoritative own-crew map positions, including sleeping islands
var _pot_sent:Dictionary={}
var trap_t := 0.0
var bar_tables:={}
var bar_counters:={}
var boats := {}     # Nummer → Boot, steht auch in things
var ships := {}     # Nummer → Einmaster, steht auch in things
var big: Thing:     # das Schiff, auf dem man steht, sonst das des eigenen Bündnisses
	get:
		var s := ship_of(me)
		return s if s else ship()
var waiting := {}   # Nummer → Beschreibung: Dinge einer erwachten Insel, die gleich angelegt werden
var crabs := {}
var skeleton_cooldown := {}
var parrots: Parrots
var fishes := {}
var players := {}   # Peer-Nummer → Player
var roster := {}    # Peer-Nummer → {name, skin}
var clock := 120.0      # Sekunden seit der Strandung, ein Tag dauert Catalog.DAY
var ready_to_play := false
# Initial presentation gate: keep the client at the title until its first complete join.
var entry_pending := false
var entry_synced := false
const CHAT_MAX := 240
const CHAT_HISTORY := 60
var chat_history: Array = []
var chat_last := {}    # nur Server: letzte Nachricht eines Spielers
var dead_crabs := {}
var slain := {}          # Server: wann das Krokodil einer Insel erlegt wurde, unter -1 minus Nummer der Krake, unter 1000 plus Nummer ein Hai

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
var landing := Vector3.ZERO   # Strand der mittleren Insel
var camp: Vector3:   # wo das eigene Bündnis gestrandet ist
	get: return crews.get(crew_of(me), {}).get("camp", landing)
var home: Terrain:   # die Insel des eigenen Bündnisses
	get: return isles[crews[crew_of(me)].isle] if crews.has(crew_of(me)) else terrain
var next_crew := 1
var checking := {}  # Peer-Nummer: wartet auf die Antwort des Forums, wem das Konto gehört
var claimed := {}   # alte Kennung → Stand, bevor ihn ein Konto übernahm. Wird nie gelöscht
var invites := {}   # Peer-Nummer des Eingeladenen → {from, crew, name, until}
var refused := {}   # [Kennung, Kennung] → Uhrzeit der letzten Absage
var raids := {}     # Bauteil oder Kiste an Bord → [Schläge, die es schon abbekommen hat, Uhrzeit des letzten]
var alarm := {}     # Bündnis → Zeit der letzten Warnung
var save_path := ""

func _ready() -> void:
	is_server = multiplayer.is_server()
	visual = not Net.dedicated
	me = multiplayer.get_unique_id()
	poker=Poker.new()
	poker.game=self
	fx = Fx.new()
	fx.visual = visual
	add_child(fx)
	battle = Battle.new()
	battle.name = "Battle"   # derselbe Name auf jedem Rechner, sonst finden sich die Aufrufe nicht
	battle.game = self
	add_child(battle)
	zones = Zones.new()
	zones.name = "Zones"
	zones.game = self
	add_child(zones)
	treasure = Treasure.new()
	treasure.game = self
	add_child(treasure)
	if visual:
		add_child(CelLook.new())
		weather = Weather.new()
		weather.game = self
		add_child(weather)
		env = DayNight.new()
		add_child(env)
		sea = Sea.new()
		add_child(sea)
		var life := Sealife.new()
		life.game = self
		add_child(life)
		var shoals := Shoals.new()
		shoals.game = self
		add_child(shoals)
		var turtles := Turtles.new()
		turtles.game = self
		add_child(turtles)
		if Parrots.present():
			parrots = Parrots.new()
			parrots.game = self
			add_child(parrots)
	if is_server:
		rng.randomize()
		if not Net.args.has("frisch"):   # Tests lassen Spielstände in Ruhe
			save_path = "user://insel_server.dat" if Net.online else "user://insel_allein.dat"
		multiplayer.peer_disconnected.connect(_peer_left)
		multiplayer.peer_connected.connect(_peer_connected)
		if not _load():
			_new_island()
		if Net.args.has("schiff"):
			_gift.call_deferred()
		if Net.dedicated:
			ready_to_play = true
			print("Server bereit: UDP-Port %d, Version %s, Tag %d" % [Net.port, Net.version, day()])
		else:
			_add_player(1, Cfg.player_name, Cfg.pid, 0, Cfg.look)
			ready_to_play = not entry_pending
	else:
		_hello()

func _hello() -> void:
	var ticket := ""
	if Net.info.get("account", false):
		var d: Dictionary = await Account.ticket()
		if not is_inside_tree():
			return
		if not d.ok:
			ended.emit(d.fehler)
			return
		ticket = str(d.ticket)
	srv_hello.rpc_id(1, Cfg.player_name, Net.version, Net.password, Cfg.pid, Cfg.look, ticket)

func _exit_tree() -> void:
	if is_server:
		save()

func day() -> int:
	return int(clock / Catalog.DAY) + 1

## Tageszeit von 0 bis 1, Morgen bei 0
func daytime() -> float:
	return fmod(clock, Catalog.DAY) / Catalog.DAY

# --- Insel ----------------------------------------------------------------------

func _build_world(map: Dictionary, number: int) -> void:
	for t in isles:
		remove_child(t)
		t.queue_free()
	isles.clear()
	world = number
	terrain = Terrain.new()
	terrain.unpack(map)
	add_child(terrain)
	isles.append(terrain)
	terrain.build(visual)
	for f in Isles.plan(world):
		var t := Terrain.new()
		t.form = f
		t.mid = f.mid
		add_child(t)
		isles.append(t)
	_near = terrain
	zones.build(world)

var _near: Terrain

## Die nächste Insel. Meist ist es dieselbe wie beim letzten Mal.
func isle_at(x: float, z: float) -> Terrain:
	var p := Vector2(x, z)
	if not isles.is_empty() and isles.back().form.has("harbor") and p.distance_to(isles.back().mid)<PiratesHarbor.SAFE_RADIUS:
		return isles.back()
	if _near and not _near.form.has("harbor") and p.distance_to(_near.mid) < Isles.GAP / 2.0:
		return _near
	var best := 1e9
	for t in isles:
		var d := p.distance_squared_to(t.mid)
		if d < best:
			best = d
			_near = t
	return _near

## Friedenszone einschließlich der Anlegestege und des Hafenbeckens.
func navy_at(p:Vector3)->bool:
	for t in isles:
		if t.form.has("navy") and t.from_mid(p)<100.0:return true
	return false

func neutral_at(p: Vector3) -> bool:
	return not isles.is_empty() and isles.back().form.has("harbor") and isles.back().from_mid(p) <= PiratesHarbor.SAFE_RADIUS

func height(x: float, z: float) -> float:
	return isle_at(x, z).height(x, z)

func at(x: float, z: float) -> Vector3:
	return Vector3(x, height(x, z), z)

func isle_of(p: Vector3) -> Terrain:
	return isle_at(p.x, p.z)

## Der Server weckt Inseln, denen jemand nahe kommt, und legt verlassene schlafen
func _watch() -> void:
	for nr in range(1, isles.size()):
		var t := isles[nr]
		var d := 1e9
		for p in players.values():
			d = minf(d, t.from_mid(p.net_pos))
		if t.state == Terrain.ASLEEP and d < Isles.WAKE:
			t.fresh = not t.known
			t.prepare(t.fresh)
		elif t.state == Terrain.AWAKE and d > Isles.DOZE:
			_doze(nr)

func _awake(nr: int) -> void:
	var t := isles[nr]
	var list := t.stored
	if t.fresh:
		list = []
		for e in t.found:
			list.append([next_id, e[0], e[1], e[2], float(Catalog.thing(e[0]).get("hp", 1)), 0, null, 0])
			next_id += 1
	elif not t.form.has("harbor") and clock - t.left > Catalog.DAY:   # nach einem Tag hat das Meer etwas Neues gebracht
		var rng_ := RandomNumberGenerator.new()
		rng_.randomize()
		if t.form.has("navy"):
			list = list.filter(func(o): return o[1] != "navy_chest" or o[6] == null or clock - float(o[6]) < 150.0)
		var finds := NavyOutpost.loot_spots(t).filter(func(e): return not list.any(func(o): return o[1] == "navy_chest" and o[2].distance_to(e[1]) < 1.0)) if t.form.has("navy") else Isles.spread(t, rng_, list.map(func(o): return o[2]), "chest", 1, 1.1, 30.0, 5.0, t.form.radius)
		for e in finds:
			if t.form.has("navy") and t.navy_edit_revision>0 and not list.any(func(o):return o[1] in NavyOutpost.PARTS and o[1] not in ["navy_wall","navy_gate","navy_corner","navy_pier"] and Geometry2D.is_point_in_polygon(Vector2(e[1].x,e[1].z),NavyOutpost.footprint(o[1],o[2],o[3]))):continue
			list.append([next_id, e[0], e[1], e[2], 1.0, 0, null, 0])
			next_id += 1
	if t.form.has("navy") and t.navy_revision < NavyOutpost.REVISION:
		if not t.fresh:
			for o in list:
				if o[1] not in ["palm","bamboo","tuft","pile","ore_pile"]:
					continue
				var local:Vector2=Vector2(o[2].x,o[2].z)-t.mid
				if not NavyOutpost.occupied(t,local,.6):
					continue
				for i in 32:
					var d:=local.normalized().rotated((i%8-4)*.12)
					var candidate:=d*(43.0+floori(i/8.0)*3.0)
					var at:=t.at(t.mid.x+candidate.x,t.mid.y+candidate.y)
					if at.y>=1.5 and not list.any(func(other):return other[2].distance_to(at)<3.0):
						o[2]=at
						break
			# Preserve saved chests and player structures; supplement new loot
			# and plants once, never reset a previously visited island.
			for e in Isles.stock(t):
				if e[0] not in ["navy_chest","palm","bamboo"]:
					continue
				var clearance := .8 if e[0]=="navy_chest" else 3.0
				if list.any(func(o): return o[2].distance_to(e[1])<clearance):
					continue
				list.append([next_id,e[0],e[1],e[2],float(Catalog.thing(e[0]).get("hp",1)),0,null,0])
				next_id+=1
		t.navy_revision=NavyOutpost.REVISION
	if t.form.has("navy") and t.navy_edit_revision<1:
		for e in NavyOutpost.records(t):
			list.append([next_id,e[0],e[1],e[2],1.0,0,{"width":e[3]},0])
			next_id+=1
		t.navy_edit_revision=1
	# Convert the preview's static shell into persistent native build pieces once.
	if t.form.has("harbor") and t.harbor_revision < 1:
		if not t.fresh:
			for e in Isles.stock(t):
				if not list.any(func(o):return o[2].distance_to(e[1])<2.8):
					list.append([next_id,e[0],e[1],e[2],float(Catalog.thing(e[0]).get("hp",1)),0,null,0])
					next_id+=1
		for e in PiratesHarbor.structure(t):
			var data = true if e[0]=="h_doorway" else {"harbor_scale":e[3]}
			list.append([next_id,e[0],e[1],e[2],1.0,0,data,0])
			next_id+=1
		t.harbor_revision=1
	if t.form.has("harbor") and t.harbor_revision<2:
		for e in PiratesHarbor.furniture_records(t):
			list.append([next_id,e[0],e[1],e[2],1.0,0,e[3],0])
			next_id+=1
		t.harbor_revision=2
	if t.form.has("harbor") and t.harbor_revision<3:
		# Remove only the original row of duplicated stools; user-placed furniture remains.
		var old_stools:=[-5.8,-3.9,-1.95,0.0,1.95,3.9,5.8]
		list=list.filter(func(e):
			if e[1]!="bar_stool":return true
			var q:Vector3=e[2]-Vector3(t.mid.x,3.12,t.mid.y)
			return absf(q.z+4.44)>.05 or old_stools.all(func(x):return absf(q.x-x)>.05))
		for e in PiratesHarbor.torch_records(t):
			list.append([next_id,e[0],e[1],e[2],1.0,0,e[3],0])
			next_id+=1
		t.harbor_revision=3
	if t.form.has("harbor") and t.harbor_revision<4:
		for e in PiratesHarbor.decor_records(t):
			if list.any(func(o):return o[1]==e[0] and o[2].distance_to(e[1])<.7):continue
			list.append([next_id,e[0],e[1],e[2],1.0,0,e[3],0])
			next_id+=1
		t.harbor_revision=4
	if t.ruin_revision<1:
		if not list.any(func(o):return o[1]=="abandoned_house"):
			var ruin:=Isles.ruin(t,list.map(func(o):return o[2]))
			if not ruin.is_empty():
				list.append([next_id,ruin[0],ruin[1],ruin[2],8.0,0,null,0])
				next_id+=1
		t.ruin_revision=1
	t.known = true
	t.found = []
	t.stored = []
	_all("cl_wake", [nr, t.pack(), list])
	for i in _crabs(t):
		_spawn_crab(t)
	_stock(t)
	_prowl(t)
	_sow(t)

@rpc("authority", "reliable")
func cl_wake(nr: int, map: Dictionary, list: Array) -> void:
	var t := isles[nr]
	if not is_server:
		if t.state != Terrain.ASLEEP:
			t.sleep()
		t.unpack(map)
		t.prepare(false)
	for d in list:
		waiting[d[0]] = d

func _doze(nr: int) -> void:
	var t := isles[nr]
	t.stored = _belongings(t)
	t.left = clock
	_all("cl_doze", [nr])
	for all in [crabs, fishes]:
		for id in all.keys():
			if all[id].isle == t:
				all[id].queue_free()
				all.erase(id)

## Alles, was auf einer Insel liegt und steht. Schiff und Boote gehören dem Meer.
func _belongings(t: Terrain) -> Array:
	return _thing_list().filter(func(d): return isle_of(d[2]) == t and not d[1] in ["ship", "boat"])

@rpc("authority", "reliable")
func cl_doze(nr: int) -> void:
	for d in _belongings(isles[nr]):
		waiting.erase(d[0])
		_free_thing(d[0])
	isles[nr].sleep()

@rpc("authority", "reliable")
func cl_seen(nr: int) -> void:
	isles[nr].seen = true
	var o := owner_of(nr)
	if o != 0:
		message.emit("Hier wohnt „%s“. Ihr dürft euch nur nicht erwischen lassen." % crews[o].name, Color(1, 0.6, 0.45))
	elif nr == 0 or nr > Isles.COUNT:
		message.emit("Ihr habt „%s“ entdeckt." % isle_name(isles[nr]), Color(1, 0.9, 0.5))
	else:
		message.emit("Ihr habt „%s“ entdeckt, %d von %d Inseln." % [isles[nr].form.name, seen_count(), Isles.COUNT], Color(1, 0.9, 0.5))
	if visual:
		Sfx.play("stage")

## Entdeckte unbewohnte Inseln, die Heimatinseln zählen nicht mit
func seen_count() -> int:
	return isles.slice(1, Isles.COUNT + 1).filter(func(t): return t.seen).size()

func isle_name(t: Terrain) -> String:
	var o := owner_of(isles.find(t))
	return crews[o].name if o != 0 else t.form.get("name", "Alte Heimat")

## Rechnet fertig, was im Hintergrund lief, und legt wartende Dinge an, ohne dass das Bild stockt
func _tend() -> void:
	for nr in range(1, isles.size()):
		var t := isles[nr]
		if t.done():
			t.finish(visual)
			var late := t.late
			t.late = []
			for e in late:
				cl_pit.callv([nr] + e)
			if is_server:
				_awake(nr)
			return
	var start := Time.get_ticks_usec()
	for id in waiting.keys():
		_fetch(id)
		if visual and Time.get_ticks_usec() - start > 2500:
			break
	if not visual:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for t in isles:
		if not t.form.is_empty() and t.far == null:
			t.sketch()   # eine je Bild
			return
		if t.state == Terrain.AWAKE and not t.decorated and t.from_mid(cam.global_position) < Isles.DOZE:
			_plant(t)

## So viel Platz lassen die Pflanzen: Rohstoffe und Truhen bleiben sichtbar
const ROOM := {"build": 2.4, "ship": 11.0, "fire": 2.4, "desk": 2.4, "furnace": 2.4, "box": 1.4, "spring": 3.0, "chest": 1.6, "deco": 1.2, "pickup": 0.3,
	"pile": 1.4, "ore_pile": 1.4, "powder": 1.4, "bamboo": 0.4, "tuft": 0.3}

func _plant(t: Terrain) -> void:
	t.taken.clear()
	if t.form.has("harbor"):
		for x in range(-65,66,3):
			for z in range(-65,66,3):
					if PiratesHarbor.clear_path(Vector2(x,z)):
						t.keep_free(t.at(t.mid.x+x,t.mid.y+z),2.0)
	if t.form.has("navy"):
		for p in NavyOutpost.reserved(t):
			t.keep_free(p, 2.2)
	for o in things.values():
		if isle_of(o.position) == t:
			t.keep_free(o.position, ROOM.get(o.type, ROOM.get(o.def.kind, 0.0)))
	await t.decorate(true)
	for o in things.values():
		if o.def.kind in ["build", "fire", "desk", "furnace", "box", "spring"]:
			t.clear(o.position, 2.4)

func _fetch(id: int) -> void:
	if waiting.has(id):
		var d: Array = waiting[id]
		waiting.erase(id)
		_add(d)

func _clear() -> void:
	for id in things.keys():
		_free_thing(id)
	for id in crabs.keys():
		crabs[id].queue_free()
	crabs.clear()
	skeleton_cooldown.clear()
	raids.clear()
	for id in fishes.keys():
		fishes[id].queue_free()
	fishes.clear()
	dead_crabs.clear()
	slain.clear()
	waiting.clear()
	crab_pot_markers.clear()
	_pot_sent.clear()
	battle.clear()
	for f in flags.values():
		f.queue_free()
	flags.clear()

func _new_island() -> void:
	_clear()
	regrow = []
	known = {}
	crews = {}
	zones.again = {}
	next_crew = 1
	clock = 120.0
	var t := Terrain.new()
	t.generate(int(Net.args.get("seed", rng.randi())))
	_build_world(t.pack(), int(Net.args.get("seed", rng.randi())))
	t.free()
	quiet = true
	_populate()
	quiet = false
	if not Net.dedicated:   # auf dem Server gründen die Spieler selbst
		_found("Die Gestrandeten")

func _populate() -> void:
	var a := rng.randf() * TAU
	var beach := func(turn: float, inland: float) -> Vector3:
		var r := terrain.shore(a + turn) - inland
		var d := Vector2.from_angle(a + turn) * r
		return terrain.at(d.x, d.y)
	landing = beach.call(0.0, 7.0)
	for tries in 60:   # der Stollen soll entdeckt werden, nicht im Lager stehen
		if Vector2(landing.x - terrain.mine.at.x, landing.z - terrain.mine.at.z).length() > 26.0:
			break
		a += 0.4
		landing = beach.call(0.0, 7.0)
	for e in Isles.mine(terrain):
		_spawn(e[0], e[1], e[2])
	var taken: Array[Vector3] = [landing]
	# Angeschwemmtes am Startplatz
	for e in [["barrel", -0.09, 4.0], ["barrel", -0.13, 6.5], ["crate", 0.08, 5.0], ["crate", 0.11, 7.5], ["anchor", 0.16, 2.5], ["p_wood", 0.05, 9.0], ["p_wood", -0.05, 9.5], ["p_pitcher", 0.03, 5.0]]:
		var p: Vector3 = beach.call(e[1], e[2])
		_spawn(e[0], p, rng.randf() * TAU)
		taken.append(p)
	var place := func(type: String, count: int, lo: float, hi: float, gap: float) -> void:
		for e in Isles.spread(terrain, rng, taken, type, count, lo, hi, gap):
			_spawn(e[0], e[1], e[2])
	var ruin:=Isles.ruin(terrain,taken+things.values().map(func(o):return o.position))
	if not ruin.is_empty():
		_spawn(ruin[0],ruin[1],ruin[2])
		for x in [-3.0,0.0,3.0]:
			for z in [-3.0,0.0,3.0]:
				taken.append(ruin[1]+Vector3(x,0,z))
	terrain.ruin_revision=1
	place.call("spring", 1, 2.4, 6.0, 6.0)
	place.call("chest", Catalog.CHESTS, 1.4, 30.0, 14.0)
	place.call("palm", 34, 0.9, 1.7, 4.5)
	place.call("palm", 46, 1.7, 30.0, 4.5)
	place.call("bamboo", 26, 1.5, 30.0, 4.0)
	place.call("pile", 14, 1.0, 30.0, 6.0)
	place.call("ore_pile", Catalog.ORES, 1.4, 30.0, 6.0)
	place.call("tuft", 80, 1.7, 30.0, 2.4)
	place.call("p_stone", 40, 0.5, 30.0, 2.4)
	place.call("p_wood", 22, 0.3, 1.2, 2.6)
	place.call("p_coconut", 16, 0.5, 5.0, 2.4)
	for e in Isles.bones(terrain, rng, things.values().map(func(t): return [t.type, t.position]) + [["camp", landing]]):
		_spawn(e[0], e[1], e[2])
	for i in 11:
		_spawn_crab(terrain)
	_stock(terrain)
	_prowl(terrain)
	_sow(terrain)

## Muschelbänke im flachen Wasser auffüllen
func _sow(isle: Terrain, most := 99) -> void:
	if isle.form.has("harbor"):
		return
	var near := []
	for d in _thing_list():
		if d[1] == "p_mussel_raw" and isle_of(d[2]) == isle:
			near.append(d[2])
	var lack := mini(most, Catalog.MUSSELS - near.size())
	for tries in 200:
		if lack <= 0:
			return
		var p := isle.coast_at(rng.randf() * TAU, rng.randf_range(1.5, 9.0))
		if p.y > -0.3 or p.y < -1.5 or near.any(func(q): return q.distance_to(p) < 1.2) or ships.values().any(func(s): return s.position.distance_to(p) < 11.0):
			continue
		near.append(p)
		_spawn("p_mussel_raw", p, rng.randf() * TAU, 0, rng.randi_range(1, 3))
		lack -= 1

## Fische, Haie und Kraken auffüllen. Auch ein erlegter Krake kommt erst nach zwei Tagen wieder.
func _stock(isle: Terrain) -> void:
	if isle.form.has("harbor"):
		return
	var n := (Fish.COUNT if _is_home(isle) else Fish.ABROAD).duplicate()
	if clock - slain.get(-1 - isles.find(isle), -1e9) < Catalog.DAY * 2.0:
		n.kraken = 0
	if clock - slain.get(1000 + isles.find(isle), -1e9) < Catalog.DAY:   # nach einem erlegten Hai ist einen Tag Ruhe
		n.shark = 0
	for f in fishes.values():
		if f.isle == isle:
			n[f.kind] -= 1
	for k in n:
		for i in n[k]:
			var f := _make_fish(next_crab, k, Vector3(isle.mid.x, 0, isle.mid.y))
			next_crab = next_crab % 60000 + 1
			f.shy = k == "fish" and i % 4 == 0   # drei von vier Fischen bleiben im flachen Wasser
			f.position = f._sea(rng.randf() * TAU, f.out())
			f.roam()

## Ob auf einer Insel heute ein Krokodil lebt, wird jeden Spieltag neu ausgelost. Das Los ergibt sich aus Welt, Insel und
## Tag. So steht nichts im Spielstand, und nach einem Neustart gilt am selben Tag dasselbe.
func has_croc(nr: int) -> bool:
	return hash([world, nr, day()]) % 100 < Beast.CROC

## Schlangen und Krokodil auffüllen. Nach einem erlegten Krokodil ist Ruhe bis zur nächsten Auslosung.
func _prowl(isle: Terrain) -> void:
	if isle.form.has("harbor"):
		return
	var n := {"snake": Beast.SNAKES, "crocodile": 0, "goat":0, "komodo":0, "doberman":0}
	var nr := isles.find(isle)
	if isle.form.has("navy"):
		n.doberman=2 if clock-slain.get("dog:%d"%nr,-1e9)>Catalog.DAY else 0
	else:
		for kind in ["goat", "komodo"]:
			if clock - slain.get("%s:%d" % [kind, nr], -1e9) > Catalog.DAY:
				n[kind] = Beast.island_population(world, nr, kind)
	if Catalog.has_model("crocodile") and has_croc(nr) and floorf(slain.get(nr, -1e9) / Catalog.DAY) < floorf(clock / Catalog.DAY):
		n.crocodile = 1
	for c in crabs.values():
		if c is Beast and c.isle == isle and n.has(c.kind):
			n[c.kind] -= 1
	for k in n:
		for i in n[k]:
			for tries in 60:
				var p := isle.coast_at(rng.randf() * TAU, -rng.randf_range(2.0, 7.0) if k == "crocodile" else -rng.randf_range(9.0, 34.0))
				if k=="doberman":
					var angle:=rng.randf()*TAU
					var radius:=rng.randf_range(20.0,29.0)
					p=isle.at(isle.mid.x+cos(angle)*radius,isle.mid.y+sin(angle)*radius)
					if NavyOutpost.occupied(isle,Vector2(p.x,p.z)-isle.mid,1.0):continue
				var room := 26.0 if k == "crocodile" and tries < 40 else 14.0
				if p.y > 0.2 and not housed(p, 3.0) and p.distance_to(landing) > room and crews.values().all(func(c): return p.distance_to(c.camp) > room) \
						and players.values().all(func(q): return q.net_pos.distance_to(p) > 16.0):
					var from := p
					if k == "crocodile":
						if tries < 40 and known.values().any(func(q): return q.get("pos", Vector3.INF).distance_to(p) < 30.0):
							continue   # dort wacht vielleicht gleich jemand auf
						if not unseen(p):   # jemand könnte zusehen: Es kommt aus dem Meer an Land
							from = _deep(isle, isle.angle_of(p))
							if from == Vector3.INF or players.values().any(func(q): return q.net_pos.distance_to(from) < Beast.SHY):
								continue
					_make_beast(next_crab, k, from).home = p
					next_crab = next_crab % 60000 + 1
					break

## So weit weg von allen Spielern, dass niemand dort ein Tier sieht
func unseen(p: Vector3) -> bool:
	return players.values().all(func(q): return q.net_pos.distance_to(p) > Beast.FAR)

## Die nächste Stelle vor dem Ufer, an der ein Krokodil ganz untertaucht, sonst INF
func _deep(isle: Terrain, angle: float) -> Vector3:
	for out in range(4, 40, 2):
		var p := isle.coast_at(angle, out)
		if p.y < Beast.DEEP:
			return p
	return Vector3.INF

## Hat ein lebendes Krokodil heute kein Los, zieht es ab
func _dismiss() -> void:
	for c in crabs.values():
		if c is Beast and c.kind == "crocodile":
			c.leaving = not has_croc(isles.find(c.isle))

## Nur nachts, nur in der Nähe aktiver Spieler, nicht im neutralen Hafen.
func _night_skeletons() -> void:
	var night := NightSkeleton.night_at(daytime())
	var active: Array = []
	for c in crabs.values():
		if c is NightSkeleton and c.kind == "skeleton":
			if not night or c.isle.state != Terrain.AWAKE or unseen(c.position):
				crabs.erase(c.id)
				c.queue_free()
			else:
				active.append(c)
	if not night:
		skeleton_cooldown.clear()
		return
	for peer in skeleton_cooldown.keys():
		if not players.has(peer):
			skeleton_cooldown.erase(peer)
	for p in players.values():
		if active.size() >= 16:
			break
		if not NightSkeleton.eligible(self, p) or clock < skeleton_cooldown.get(p.peer, -1.0):
			continue
		if active.filter(func(c): return c.position.distance_to(p.net_pos) < 45.0).size() >= 2:
			continue
		var isle := isle_of(p.net_pos)
		if isle.state != Terrain.AWAKE:
			continue
		for attempt in 24:
			var offset := Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(12.0, 19.0)
			var pos := isle.at(p.net_pos.x + offset.x, p.net_pos.z + offset.z)
			if pos.y <= .2 or neutral_at(pos) or housed(pos, 1.0) or navy_at(pos):
				continue
			if players.values().any(func(q): return q.net_pos.distance_to(pos) < 10.0):
				continue
			if active.any(func(c): return c.position.distance_to(pos) < 7.0):
				continue
			var shape := SphereShape3D.new()
			shape.radius = .55
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = shape
			query.transform.origin = pos + Vector3.UP * .9
			query.collision_mask = Catalog.SOLID
			if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
				continue
			while crabs.has(next_crab) or fishes.has(next_crab) or dead_crabs.has(next_crab):
				next_crab = next_crab % 60000 + 1
			active.append(_make_beast(next_crab, "skeleton", pos))
			next_crab = next_crab % 60000 + 1
			skeleton_cooldown[p.peer] = clock + 40.0
			break

## Ein Salzgigant je unbewohnter Insel, erst nach Anreise mit einem fertigen Bündnisschiff.
func _salt_giants() -> void:
	var active := {}
	for c in crabs.values():
		if c is SaltGiant:
			var nr := isles.find(c.isle)
			if not SaltGiant.foreign_island(self, c.isle) or c.isle.state != Terrain.AWAKE:
				crabs.erase(c.id)
				c.queue_free()
			else:
				active[nr] = c
	for p in players.values():
		if not SaltGiant.hunter(self, p):
			continue
		var isle := isle_of(p.net_pos)
		var nr := isles.find(isle)
		if isle.state != Terrain.AWAKE or active.has(nr) or clock - slain.get("salt_giant:%d" % nr, -1e9) < Catalog.DAY:
			continue
		for attempt in 32:
			var offset := Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(18.0, 29.0)
			var pos := isle.at(p.net_pos.x + offset.x, p.net_pos.z + offset.z)
			if pos.y <= .6 or housed(pos, 2.0) or isle_of(pos) != isle:
				continue
			if players.values().any(func(q): return q.net_pos.distance_to(pos) < 15.0):
				continue
			var shape := CapsuleShape3D.new()
			shape.radius = .85
			shape.height = 3.3
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = shape
			query.transform.origin = pos + Vector3.UP * 1.7
			query.collision_mask = Catalog.SOLID
			if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
				continue
			while crabs.has(next_crab) or fishes.has(next_crab) or dead_crabs.has(next_crab):
				next_crab = next_crab % 60000 + 1
			active[nr] = _make_beast(next_crab, "salt_giant", pos)
			next_crab = next_crab % 60000 + 1
			break

func _make_beast(id: int, kind: String, p: Vector3) -> Beast:
	var b: Beast = SaltGiant.new() if kind == "salt_giant" else (NightSkeleton.new() if kind == "skeleton" else Beast.new())
	b.kind = kind
	_place_crab(b, id, p)
	return b

## Steht ein Ort auf dem Boden eines Hauses? Dort ist man vor Tieren sicher.
func housed(p: Vector3, more := 0.0) -> bool:
	if isle_of(p).inside_mine(p):
		return true
	for t in things.values():
		if t.type == "h_floor" and absf(t.position.x - p.x) < 4.0 + more and absf(t.position.z - p.z) < 4.0 + more:
			var d: Vector3 = t.to_local(p)
			if Fit.holds(Fit.outline(t), Vector2(d.x, d.z), 0.1 + more):
				return true
	return false

func warn_beast(id: int, b: Beast) -> void:
	_all("cl_sound", ["hiss" if b.kind == "snake" else "growl", b.position])
	_tell(id, "%s greift an! Halt Abstand." % Beast.NAME[b.kind], Color(1, 0.45, 0.35))

func beast_bites(b: Beast, p: Player) -> void:
	_all("cl_bite", [b.id])
	hurt_player(p.peer, Beast.DAMAGE[b.kind], b.position, "wurde von %s angegriffen" % Beast.NAME[b.kind])

@rpc("authority", "reliable")
func cl_bite(cid: int) -> void:
	var b: Crab = crabs.get(cid)
	if b is Beast:
		b.bite()
		fx.sound("hiss" if b.kind == "snake" else "snap", b.position)

func shark_bites(f: Fish, id: int) -> void:
	_all("cl_shark_bite", [f.id])
	hurt_player(id, Fish.BITE, f.position, "wurde von einem Hai gefressen")

@rpc("authority", "reliable")
func cl_shark_bite(fid: int) -> void:
	if fishes.has(fid):
		fishes[fid].bite()

func warn_kraken(id: int) -> void:
	_tell(id, "Ein Krake! Schwimm ins flache Wasser oder wehr dich mit dem Speer.", Color(1, 0.45, 0.35))
	_one(id, "cl_sound", ["shark", players[id].net_pos])

func kraken_strikes(f: Fish) -> void:
	_all("cl_shark_bite", [f.id])

func kraken_grabs(f: Fish, id: int) -> void:
	hurt_player(id, Fish.GRAB, f.position, "wurde von einem Kraken in die Tiefe gezogen")

func _make_fish(id: int, kind: String, p: Vector3) -> Fish:
	var f := Fish.new()
	f.id = id
	f.kind = kind
	f.game = self
	f.isle = isle_of(p)
	f.position = p
	fishes[id] = f
	add_child(f)
	return f

func warn_shark(id: int) -> void:
	_tell(id, "Ein Hai hat dich entdeckt! Raus aus dem Wasser!", Color(1, 0.45, 0.35))
	_one(id, "cl_sound", ["shark", players[id].net_pos])

func _spawn_crab(isle: Terrain) -> void:
	for tries in 40:
		var p := isle.coast_at(rng.randf() * TAU, -rng.randf_range(0.0, 8.0))
		var near := false
		for q in players.values():
			near = near or q.net_pos.distance_to(p) < 16.0
		if not near and p.distance_to(landing) > 9.0 and crews.values().all(func(c): return p.distance_to(c.camp) > 9.0):
			_make_crab(next_crab, p)
			next_crab = next_crab % 60000 + 1
			return

func _make_crab(id: int, p: Vector3) -> Crab:
	return _place_crab(Crab.new(), id, p)

func _place_crab(c: Crab, id: int, p: Vector3) -> Crab:
	c.id = id
	c.game = self
	c.isle = isle_of(p)
	c.position = p
	c.rotation.y = randf() * TAU
	crabs[id] = c
	add_child(c)
	return c

# --- Spielstand -----------------------------------------------------------------

func _thing_list() -> Array:
	var list := []
	for t in things.values():
		list.append([t.id, t.type, t.rest(), t.rotation.y, t.hp, t.parent_id, t.data, t.crew])
	return list + waiting.values()

func world_state(crew: int) -> Array:
	var up := []
	for nr in range(1, isles.size()):
		if isles[nr].state == Terrain.AWAKE:
			up.append([nr, isles[nr].pack()])
	return [terrain.pack(), world, up, crews[crew].seen, _thing_list(), clock]

func _remember(id: int) -> void:
	var s: Dictionary = stats[id]
	var remembered:Vector3=players[id].net_pos
	if poker.seated(id):
		var seat:Array=poker.seats[id]
		var p:=poker.seat_at(seat[0],seat[1])
		remembered=p+(p-poker.center(seat[0])).normalized()*.8+Vector3.UP*.15
	if AdminAnimals.sea(str(s.get("admin_animal",""))):
		remembered.y=water(remembered)-.85
	if s.get("admin_flight",false):
		var island:=isle_of(remembered)
		remembered=Vector3(remembered.x,island.height(remembered.x,remembered.z)+.3,remembered.z) if island.state==Terrain.AWAKE and island.height(remembered.x,remembered.z)>0.0 else spawn_point(id)
	known[s.pid] = {"slots": s.inv.slots.duplicate(true), "equipment":true, "hp": s.hp if s.alive else 60.0, "hunger": s.hunger, "thirst": s.thirst,
		"loaded": s.loaded, "gold": s.gold, "wallet": s.inv.gold, "crew": s.crew, "bed": s.bed, "pos": remembered, "skin": roster[id].skin, "look": roster[id].look, "name": roster[id].name, "aboard": ship_of(id).id if aboard(id) else 0}

const ResetWorld = preload("res://scripts/world_reset.gd")
var resetting_world:=false

func _snapshot() -> Dictionary:
	for id in stats:
		_remember(id)
	# Dinge auf fremden Inseln stehen bei ihrer Insel, der Rest gehört zur Heimat und zum Meer
	var far := {}
	var list := []
	for nr in range(1, isles.size()):
		if isles[nr].known:
			far[nr] = {"map": isles[nr].pack(), "things": isles[nr].stored.duplicate(), "left": isles[nr].left if isles[nr].state != Terrain.AWAKE else clock}
	for d in _thing_list():
		var nr := isles.find(isle_of(d[2]))
		if far.has(nr) and isles[nr].state == Terrain.AWAKE and not d[1] in ["ship", "boat"]:
			far[nr].things.append(d)
		else:
			list.append(d)
	return {"format": SAVE_FORMAT, "wallet_version": 2, "map": terrain.pack(), "things": list, "world": world, "isles": far, "crews": crews, "next_crew": next_crew, "regrow": regrow, "clock": clock, "known": known, "claimed": claimed, "camp": landing, "tidy": true, "wide": true, "ore": true, "kegs": true, "slain": slain, "zones": zones.again, "poker_escrow": poker.escrow()}

func save() -> void:
	if save_path == "" or terrain == null or resetting_world:
		return
	var f := FileAccess.open(save_path + ".neu", FileAccess.WRITE)
	if f == null:
		return
	f.store_var(_snapshot())
	f.close()
	DirAccess.rename_absolute(save_path + ".neu", save_path)

## The button is only shown on dedicated servers; the server additionally
## validates the current authenticated admin rank and exact confirmation.
@rpc("any_peer","call_remote","reliable")
func srv_world_reset(confirmation:String)->void:
	var id:=_sender()
	if not is_server or not Net.dedicated or resetting_world or not stats.has(id) or not is_admin(id):
		return
	if confirmation!=ResetWorld.CONFIRM:
		_tell(id,"Server Reset nicht bestätigt.")
		return
	# Revalidate against the actual account service (fail closed if unavailable).
	var account:=_account_of(id)
	if account<=0:return
	var current:=await Account.states([account])
	if resetting_world or not stats.has(id) or _account_of(id)!=account or not is_admin(id):
		return
	var verified:Dictionary=current.get(account,{})
	if verified.get("rolle","")!="admin" or verified.get("gesperrt",true) or verified.get("geloescht",false):
		_tell(id,"Adminrang konnte nicht bestätigt werden. Kein Reset durchgeführt.")
		return
	resetting_world=true
	var problem:=ResetWorld.apply(save_path,_snapshot())
	if problem!="":
		resetting_world=false
		_tell(id,problem)
		return
	print("Server Reset: Welt gesichert und zurückgesetzt, Admin-Konto ",account)
	_say("Server Reset: Die Welt wurde zurückgesetzt. Der Server startet neu.")
	# Never allow normal shutdown/disconnect saves to overwrite the reset.
	save_path=""
	get_tree().quit(75)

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
	if int(d.get("wallet_version",0)) < 2:
		var backup := save_path + ".vor-goldkonto"
		if not FileAccess.file_exists(backup):
			var err := DirAccess.copy_absolute(save_path, backup)
			if err != OK:
				push_warning("Goldkonto: Sicherung konnte nicht erstellt werden: %s" % error_string(err))
		preload("res://scripts/gold_wallet.gd").migrate(d)
		print("Goldkonto: vorhandene Münzen umgebucht.")
	for list in [d.things] + d.get("isles", {}).values().map(func(e): return e.things):
		for o in list:
			next_id = maxi(next_id, o[0] + 1)
	var mines := []
	if not d.map.has("mine"):
		var home := Terrain.new()
		home.unpack(d.map)
		mines += _open_mine(home, d.things, d)
		d.map = home.pack()
		home.free()
	_build_world(d.map, d.get("world", rng.randi()))   # bis 0.2.7 gab es nur die eine Insel
	if not d.has("wide"):
		_widen(d)
	slain = d.get("slain", {})
	zones.again = d.get("zones", {})
	quiet = true
	for nr in d.get("isles", {}):
		var t := isles[nr]
		var e: Dictionary = d.isles[nr]
		t.unpack(e.map)
		if not e.map.has("mine"):
			for o in _open_mine(t, e.things, d):
				e.things.append([next_id, o[0], o[1], o[2], float(Catalog.thing(o[0]).get("hp", 1)), 0, null, 0])
				next_id += 1
		t.stored = e.things
		t.left = e.left
		t.known = true
	landing = d.camp
	crews = d.get("crews", {1: {"name": "Die Gestrandeten", "isle": 0, "camp": d.camp, "seen": d.get("seen", [])}})   # bis 0.3.1 gab es nur ein Bündnis
	next_crew = d.get("next_crew", 2)
	if not Net.dedicated:
		for nr in crews.get(1, {"seen": []}).seen:
			isles[nr].seen = true
	for t in d.things:
		if t[1] in ["skull", "hoard"] or (t[1] == "p_gold" and not d.has("tidy")):
			continue   # lag bis 0.2.1 auf der Insel herum
		if t[1] == "boat":
			t[6] = []   # niemand sitzt mehr darin
			t[2] = zones.outside(t[2])
		if t[1] == "ship":
			t[6].merge({"aboard": [], "helm": 0}, true)
			if not d.has("wide"):   # der Einmaster ist seitdem doppelt so groß: neu an den Strand legen
				var isle := isle_of(t[2])
				if isle.heights.is_empty():
					isle.generate(isle.form.seed)
				if isle.from_mid(t[2]) < 170.0:
					var s := ship_spot(t[2])
					t[2] = s.pos
					t[3] = s.yaw
				else:
					t[2].y = Catalog.SHIP_Y
			t[2] = zones.outside(t[2])   # mitten in einer Seemonster-Zone lädt kein Schiff
		cl_thing(t)
	for e in mines:
		_spawn(e[0], e[1], e[2])
	if terrain.ruin_revision<1:
		if not things.values().any(func(o):return o.type=="abandoned_house"):
			var ruin:=Isles.ruin(terrain,things.values().map(func(o):return o.position)+crews.values().map(func(c):return c.camp))
			if not ruin.is_empty():_spawn(ruin[0],ruin[1],ruin[2])
		terrain.ruin_revision=1
	if not d.has("ore"):   # bis 0.4.0 gab es weder Erz noch Skelette
		for t in isles:
			_add_finds(t)
	if not d.has("kegs"):   # bis 0.5.0 gehörten die Fässer vor dem Stollen zu seinem Modell
		for t in isles:
			_add_kegs(t)
	regrow = d.regrow
	clock = d.clock
	known = d.known
	# A restart cancels unfinished hands and returns committed coins, including offline players.
	for pid in d.get("poker_escrow",{}):
		if known.has(pid):known[pid].wallet=int(known[pid].get("wallet",0))+int(d.poker_escrow[pid])
	claimed = d.get("claimed", {})
	if Net.dedicated and not d.has("claimed"):   # letzter Stand aus der Zeit vor den Konten
		DirAccess.copy_absolute(save_path, save_path + ".vor-konten")
	_unearth()
	for i in 11:
		_spawn_crab(terrain)
	_stock(terrain)
	_prowl(terrain)
	_sow(terrain)
	quiet = false
	return true

## Erzhaufen und Skelett für eine Insel aus einem alten Spielstand, mit Abstand zu allem, was dort steht
func _add_finds(t: Terrain) -> void:
	var here: bool = t == terrain or t.state == Terrain.AWAKE
	if not here and not t.known:
		return   # bekommt es beim ersten Besuch
	if t.heights.is_empty():
		t.generate(t.form.seed)
	var there: Array = things.values().filter(func(o): return isle_of(o.position) == t).map(func(o): return [o.type, o.position]) if here else t.stored.map(func(o): return [o[1], o[2]])
	for c in crews.values():
		there.append(["camp", c.camp])
	var finds := Isles.spread(t, rng, there.map(func(o): return o[1]), "ore_pile", Catalog.ORES if _is_home(t) else 3, 1.4, 30.0, 4.0, t.form.get("radius", 64.0) + 10.0)
	for e in finds + Isles.bones(t, rng, there + finds):
		if here:
			_spawn(e[0], e[1], e[2])
		else:
			t.stored.append([next_id, e[0], e[1], e[2], float(Catalog.thing(e[0]).get("hp", 1)), 0, null, 0])
			next_id += 1

func _add_kegs(t: Terrain) -> void:
	var here: bool = t == terrain or t.state == Terrain.AWAKE
	if not here and not t.known:
		return
	if t.heights.is_empty():
		t.generate(t.form.seed)
	for e in Isles.kegs(t):
		if here and not things.values().any(func(o): return o.type == e[0] and o.position.distance_to(e[1]) < 0.5):
			_spawn(e[0], e[1], e[2])
		elif not here and not t.stored.any(func(o): return o[1] == e[0] and o[2].distance_to(e[1]) < 0.5):
			t.stored.append([next_id, e[0], e[1], e[2], 1.0, 0, null, 0])
			next_id += 1

## Bis 0.3.1 gab es keine Stollen. Der neue Hügel kommt dorthin, wo nichts gebaut ist, und was darauf wächst oder liegt, wandert mit nach oben.
## Gibt zurück, was dort jetzt steht: [Art, Ort, Drehung]
func _open_mine(t: Terrain, list: Array, d: Dictionary) -> Array:
	var keep := []
	for o in list:
		var kind: String = Catalog.thing(o[1]).kind
		if not kind in ["node", "pickup", "deco", "chest"]:
			keep.append([o[2], 16.0 if kind == "ship" else (4.0 if kind == "boat" else 11.0)])
	for c in [d.camp] + d.get("crews", {}).values().map(func(e): return e.camp):
		keep.append([c, 22.0])
	for k in d.known.values():
		keep.append([k.pos, 10.0])
	var before := t.heights.duplicate()
	for o in list:   # das neue Becken der Quelle braucht ebenen Boden
		if o[1] == "spring" and keep.all(func(k): return k[0] == o[2] or k[0].distance_to(o[2]) > 7.5):
			t.flatten(o[2], 2.8)
	if t.has_mine() and not t.dig(keep, false):
		t.dig(keep.map(func(k): return [k[0], minf(k[1], 9.0)]), true)
	var after := t.heights
	var lift := func(p: Vector3) -> float:
		var new := t.height(p.x, p.z)
		t.heights = before
		var old := t.height(p.x, p.z)
		t.heights = after
		return new - old
	for i in range(list.size() - 1, -1, -1):
		var o: Array = list[i]
		var up: float = lift.call(o[2])
		if t.at_mouth(o[2].x, o[2].z):
			if Catalog.thing(o[1]).kind in ["node", "deco"]:
				list.remove_at(i)
				continue
			o[2] = t.mine_spot(Vector3(fposmod(o[2].x, 4.0) - 2.0, 0, 5.0))   # Fundstücke und Truhen vor den Eingang
			o[2].y = t.height(o[2].x, o[2].z)
		elif absf(up) > 0.01 and Catalog.thing(o[1]).kind in ["node", "deco", "pickup", "chest"]:
			o[2].y += up
	for r in d.regrow:
		if Vector2(r[2].x, r[2].z).distance_to(t.mid) < 100.0:
			r[2].y += lift.call(r[2])
			if t.at_mouth(r[2].x, r[2].z):
				r[2] = t.mine_spot(Vector3(5.5, 0, 6.0))
				r[2].y = t.height(r[2].x, r[2].z)
	return Isles.mine(t)

## Bis 0.3.1 lagen die Inseln halb so weit auseinander. Alles zieht mit seiner Insel um, was auf See ist, verdoppelt den Abstand.
func _widen(d: Dictionary) -> void:
	var move := func(p: Vector3) -> Vector3:
		for t in isles:
			var old: Vector2 = t.mid / Isles.WIDE
			if Vector2(p.x, p.z).distance_to(old) < Isles.GAP / Isles.WIDE / 2.0:
				return p + Vector3(t.mid.x - old.x, 0, t.mid.y - old.y)
		return Vector3(p.x * Isles.WIDE, p.y, p.z * Isles.WIDE)
	for e in d.get("isles", {}).values():
		for o in e.things:
			o[2] = move.call(o[2])
	for o in d.things:
		o[2] = move.call(o[2])
	for r in d.regrow:
		r[2] = move.call(r[2])
	for k in d.known.values():
		k.pos = move.call(k.pos)
	for c in d.get("crews", {}).values():
		c.camp = move.call(c.camp)

## Startwunsch "--schiff": ein fertiger Einmaster am Strand, falls noch keiner fertig ist
func _gift() -> void:
	if crews.is_empty():
		return
	var c: int = crews.keys()[0]
	if ship_stage(c) >= Catalog.SHIP.size():
		return
	if crew_ship(c):
		cl_gone(crew_ship(c).id, false)
	var isle := isles[crews[c].isle]
	for turn in 24:
		var a := isle.angle_of(crews[c].camp) + (turn + 1) / 2 * (0.26 if turn % 2 else -0.26)
		var s := ship_spot(isle.coast_at(a, 0.0))
		if things.values().all(func(t): return not t.def.kind in ["build", "fire", "desk", "furnace", "box", "spring"] or ShipDeck.gap(s.pos, s.yaw, t.position) > 1.5):
			for t in things.values():
				if t.def.kind in ["node", "deco"] and ShipDeck.gap(s.pos, s.yaw, t.position) < 1.0:
					cl_gone(t.id, false)
			var data := {"stage": Catalog.SHIP.size(), "have": {}, "aboard": [], "helm": 0}
			if Net.args.has("feind"):   # zum Ausprobieren: bewaffnet, und der Feind kommt sofort
				data.guns = {0: true, 1: true, 2: true, 3: true, 4: true, 5: true}
				data.store = [["ball", 20], ["wood", 40], ["fish_cooked", 5]]
				battle.calm = 3.0
			if Net.args.has("zone"):   # ebenso: bewaffnet und mit Besatzung vor der ersten Seemonster-Zone
				var z: Dictionary = zones.list[0]
				data.guns = {0: true, 1: true, 2: true, 3: true, 4: true, 5: true}
				data.store = [["ball", 32], ["ball", 32], ["ball", 32], ["wood", 60], ["fish_cooked", 5]]
				battle.calm = 1e9
				s = {"pos": zones.outside(Vector3(z.mid.x, Catalog.SHIP_Y, z.mid.y), 45.0), "yaw": -PI / 2}
			_spawn("ship", s.pos, s.yaw, 0, 1.0, data, c)
			for id in players:
				_muster(id)
			return

func _muster(id: int) -> void:
	if Net.args.has("zone") and crew_ship(stats[id].crew):
		_board(id, crew_ship(stats[id].crew))

# --- Dinge: anlegen, entfernen, ändern --------------------------------------------

func _spawn(type: String, pos: Vector3, yaw: float, parent := 0, hp := -1.0, data = null, crew := 0) -> int:
	var id := next_id
	next_id += 1
	_all("cl_thing", [[id, type, pos, yaw, hp if hp >= 0.0 else float(Catalog.thing(type).get("hp", 1)), parent, data, crew]])
	return id

func _all(method: String, args: Array) -> void:
	if not quiet:
		for id in roster:
			if id != 1 and id in multiplayer.get_peers():
				callv("rpc_id", [id, method] + args)
	callv(method, args)

func _one(id: int, method: String, args: Array) -> void:
	if id == 1:
		callv(method, args)
	else:
		callv("rpc_id", [id, method] + args)

@rpc("authority", "reliable")
func cl_thing(d: Array) -> void:
	_add(d)
	var t: Thing = things[d[0]]
	if ready_to_play and t.def.kind in ["build", "fire", "desk", "furnace", "box", "ship","trap"]:
		fx.sound("build", t.position)
		fx.puff(t.position + Vector3.UP * 0.6, Color(0.6, 0.5, 0.36), 12)

func _add(d: Array) -> void:
	if things.has(d[0]):
		return
	var t := Thing.new()
	t.game = self
	t.setup(d, visual)
	add_child(t)
	things[d[0]] = t
	if t.type=="spike_trap":traps[t.id]=t
	if t.type in ["bar_table","bar_poker"]:bar_tables[int(t.data.slot)]=t
	if t.type=="bar_counter":bar_counters[t.id]=t
	if t.def.kind == "boat":
		boats[t.id] = t
	elif t.def.kind == "ship":
		ships[t.id] = t
	if visual and terrain and t.type=="abandoned_house":isle_of(t.position).clear(t.position,4.6)
	if visual and terrain and not t.def.kind in ["node", "boat","test_build"]:   # Abgelegtes soll nicht im Gebüsch verschwinden
		isle_of(t.position).clear(t.position, {"build": 2.4, "ship": 11.0, "pickup": 0.9 if Catalog.LONG.has(t.def.get("item", "")) else 0.4}.get(t.def.kind, 1.2))

func _free_thing(id: int) -> void:
	var t: Thing = things.get(id)
	if t:
		things.erase(id)
		traps.erase(id)
		if t.type in ["bar_table","bar_poker"]:bar_tables.erase(int(t.data.slot))
		bar_counters.erase(id)
		boats.erase(id)
		ships.erase(id)
		t.queue_free()

@rpc("authority", "reliable")
func cl_gone(id: int, broken: bool) -> void:
	_fetch(id)
	var t: Thing = things.get(id)
	if t and broken and ready_to_play:
		fx.sound(BREAK.get(t.type, "crumble" if t.type in Catalog.STONES + Catalog.CLAYS else "break"), t.position)
		fx.puff(t.position + Vector3.UP * 0.6, Color(0.45, 0.5, 0.25) if t.def.kind == "node" and not t.type in ["pile", "powder", "ore_pile"] else Color(0.5, 0.45, 0.4), 20)
	_free_thing(id)

@rpc("authority", "reliable")
func cl_hp(id: int, hp: float) -> void:
	_fetch(id)
	var t: Thing = things.get(id)
	if t:
		if hp < t.hp:
			t.punch()
			fx.sound("rustle" if fmod(hp, 1.0) > 0.0 else HIT.get(t.type, "chop"), t.position)   # mit blossen Händen wird nur gerüttelt
			fx.puff(t.position + Vector3.UP * 0.8, Color(0.55, 0.52, 0.48) if t.type == "pile" else (Color(0.16, 0.15, 0.15) if t.type == "powder" else Color(0.4, 0.3, 0.22) if t.type == "ore_pile" else Color(0.5, 0.36, 0.2)), 6)
		t.hp = hp

@rpc("authority", "reliable")
func cl_data(id: int, v) -> void:
	_fetch(id)
	if things.has(id):
		things[id].set_data(v)

func _set_data(id: int, v) -> void:
	_all("cl_data", [id, v])

@rpc("authority", "reliable")
func cl_sound(n: String, p: Vector3) -> void:
	fx.sound(n, p)

# --- Ein- und Aussteigen --------------------------------------------------------

func _peer_connected(id: int) -> void:
	Net.impatient(id)
	# Wer weder mitspielt noch aus dem Menü nachfragt, fliegt raus
	while true:
		await get_tree().create_timer(10.0).timeout
		if roster.has(id) or checking.has(id) or not id in multiplayer.get_peers():
			break
		if Time.get_ticks_msec() - Net.asked.get(id, 0) > 12000:
			multiplayer.multiplayer_peer.disconnect_peer(id)
			break
	Net.asked.erase(id)

func state_name() -> String:
	return "Auf See" if ships.values().any(func(s): return not s.data.get("aboard", []).is_empty()) else ("Seetüchtig" if best_stage() >= Catalog.SHIP.size() else "Gestrandet")

## Wie weit das am weitesten gebaute Schiff ist
func best_stage() -> int:
	return ships.values().reduce(func(n, s): return maxi(n, s.data.stage), 0)

## Auskunft für das Menü
func about() -> Dictionary:
	var names := []
	for r in roster.values():
		names.append(r.name)
	return {"version": Net.version, "phase": state_name(), "day": day(), "stage": best_stage(), "count": names.size(),
		"names": [] if Net.password != "" else names, "max": Net.max_players, "locked": Net.password != "", "account": Account.needed}

@rpc("any_peer", "reliable")
func srv_hello(pname: String, version: String, password: String, pid: String, look: Dictionary, ticket: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if roster.has(id) or checking.has(id):
		return
	var why := ""
	if version != Net.version:
		why = "Andere Spielversion: Der Server hat %s, du hast %s. Bitte die passende Fassung laden." % [Net.version, version.left(20)]
	elif Net.password != "" and password != Net.password:
		why = "Falsches Passwort."
	elif roster.size() >= Net.max_players:
		why = "Der Server ist voll."
	pid = pid.left(40)
	if pid.begins_with("konto:"):   # so heißen nur geprüfte
		pid = ""
	if why == "" and Account.needed:
		checking[id] = true
		var d: Dictionary = await Account.check(ticket)
		checking.erase(id)
		if not id in multiplayer.get_peers():
			return
		if not d.ok:
			why = d.fehler
		else:
			var mine := "konto:%d" % int(d.konto.id)
			var before: Dictionary = known.get(mine, known.get(pid, {}))
			pname = _clean(pname, 16, "Spieler")
			if pname == "Spieler" or look.is_empty() and pname == str(d.konto.get("name", "")).left(16):   # neuer Rechner, der Charakter gehört zum Konto
				pname = _clean(before.get("name", pname), 16, "Spieler")
			why = _name_trouble(pname, mine)
			if why != "":
				_turn_away(id, why)
				return
			pid = _claim(int(d.konto.id), pid)
			ranks[id] = str(d.konto.get("rolle", ""))
			if known.has(pid):
				known[pid].name = pname
			for other in stats.keys():   # auch nach einem Absturz, wenn die alte Verbindung noch hängt
				if stats[other].pid == pid:
					_peer_left(other)
					_turn_away(other, "Du hast dich an einem anderen Rechner angemeldet.")
			if roster.size() >= Net.max_players:
				why = "Der Server ist voll."
	if why != "":
		_turn_away(id, why)
		return
	var crew: int = known.get(pid, {}).get("crew", 0)
	if not crews.has(crew):   # wer neu ist, beginnt allein auf einer eigenen Insel
		crew = _found(_clean(pname, 16, "Spieler"))
		if crew == 0:
			_turn_away(id, "Alle Inseln sind bewohnt. Versuch es später noch einmal.")
			return
	_enter(id, pname, pid, crew, look)

# --- Globaler Chat ---------------------------------------------------------------

## Nur bereits beigetretene Spieler dürfen schreiben. Name und Zeit kommen vom Server.
@rpc("any_peer", "reliable")
func srv_chat(text: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_server or not Net.online or not roster.has(id) or not stats.has(id) or text.length() > CHAT_MAX:
		return
	var clean := RegEx.create_from_string("[\\p{Cc}\\p{Cf}]").sub(text, " ", true).strip_edges()
	if clean == "":
		return
	var now := Time.get_ticks_msec()
	if now - int(chat_last.get(id, -1000)) < 1000:
		return
	chat_last[id] = now
	_all("cl_chat", [{"name": roster[id].name, "text": clean, "time": int(Time.get_unix_time_from_system())}])

@rpc("authority", "reliable")
func cl_chat(entry: Dictionary) -> void:
	chat_history.append(entry)
	if chat_history.size() > CHAT_HISTORY:
		chat_history.pop_front()
	chat_changed.emit()

@rpc("authority", "reliable")
func cl_chat_history(entries: Array) -> void:
	chat_history = entries.slice(maxi(0, entries.size() - CHAT_HISTORY))
	chat_changed.emit()

# --- Verwaltung ---

signal staff_changed
const WATCH := 10.0        # so oft fragt der Server nach Sperren und Rängen
var harbor_admin := false # confirmed account permission, not an active mode
var admin_mode := false
var ranks := {}
var staff_list := {}
var watch_t := WATCH

func is_admin(id:int=0)->bool:
	if not is_server:return harbor_admin and (id==0 or id==me)
	if id==0:id=me
	return (not Net.online and id==1) or ranks.get(id,"")=="admin"

func can_edit_harbor(id:int=0)->bool:
	if not is_admin(id):return false
	if not is_server:return admin_mode
	if id==0:id=me
	return stats.get(id,{}).get("admin_mode",false)

@rpc("authority","reliable")
func cl_harbor_admin(allowed:bool)->void:
	harbor_admin=allowed
	if not allowed:admin_mode=false

@rpc("authority","reliable")
func cl_admin_mode(on:bool,flying:bool,bird:bool,kind:String="")->void:
	admin_mode=on
	if players.has(me):players[me].set_animal_form((kind if kind!="" else ("parrot" if bird else "")) if on else "",on and flying)

# Land only on valid dry terrain/structure below the current position. Never
# pick a roof above the parrot or make it walk on the sea.
func _admin_ground(id:int)->Vector3:
	var p:Player=players.get(id)
	if p==null:return Vector3.INF
	var at:=p.net_pos
	var t:=isle_of(at)
	if t.state!=Terrain.AWAKE:return Vector3.INF
	var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.25,Vector3(at.x,-5,at.z),Catalog.SOLID)
	var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit.position.y<=water(at)+.05 or hit.normal.y<.55:return Vector3.INF
	return hit.position+Vector3.UP*.12

func _land_admin(id:int)->void:
	if not players.has(id):return
	var at:=_admin_ground(id)
	if not at.is_finite():at=spawn_point(id)
	_put(id,at)

func _admin_form(id:int,bird:bool,flying:bool)->void:
	_set_animal_form(id,"parrot" if bird else "",flying)

func _set_animal_form(id:int,kind:String,flying:bool=false)->void:
	var s:Dictionary=stats[id]
	s.admin_animal=kind
	s.admin_parrot=kind=="parrot"
	s.admin_flight=s.admin_parrot and flying
	players[id].set_animal_form(kind,s.admin_flight)
	_one(id,"cl_admin_mode",[s.get("admin_mode",false),s.admin_flight,s.admin_parrot,kind])

func _animal_kind(id:int)->String:
	return str(stats.get(id,{}).get("admin_animal","")) if can_edit_harbor(id) else ""

func _animal_invulnerable(id:int)->bool:
	return can_edit_harbor(id)

func _exit_animal(id:int)->void:
	var kind:String=stats[id].get("admin_animal","")
	if stats[id].get("admin_flight",false):_land_admin(id)
	elif AdminAnimals.sea(kind):
		var at:Vector3=players[id].net_pos
		at.y=water(at)-.85
		_put(id,at)

# Transformations are only accepted for authenticated active administrators.
# From land, a marine form moves to safe nearby water; if none exists, reject.
@rpc("any_peer","call_local","reliable")
func srv_admin_animal(kind:String)->void:
	var id:=_acting()
	if id==0 or not can_edit_harbor(id):return
	if kind=="":
		_exit_animal(id)
		_set_animal_form(id,"")
		return
	if not AdminAnimals.FORMS.has(kind) or aboard(id) or boat_of(id)!=null:return
	var p:Vector3=players[id].net_pos
	if AdminAnimals.sea(kind):
		var at:=AdminAnimals.sea_position(self,kind,p)
		if not at.is_finite():
			var t:=isle_of(p)
			var angle:=t.angle_of(p)
			var nearest:=INF
			for i in 16:
				for distance in [12.0,28.0,48.0]:
					var candidate:=t.coast_at(angle+TAU*i/16.0,distance)
					candidate.y=-2.5
					if absf(candidate.x)>3300 or absf(candidate.z)>3300:continue
					var safe:=AdminAnimals.sea_position(self,kind,candidate)
					if safe.is_finite() and p.distance_squared_to(safe)<nearest:
						nearest=p.distance_squared_to(safe)
						at=safe
		if not at.is_finite():
			_tell(id,"Hier ist kein ausreichend tiefes Wasser für dieses Tier.")
			return
		_put(id,at)
	elif kind!="parrot":
		if stats[id].get("admin_flight",false) or AdminAnimals.sea(_animal_kind(id)) or height(p.x,p.z)<-.2:
			_land_admin(id)
	_set_animal_form(id,kind,kind=="parrot")

@rpc("any_peer","call_local","reliable")
func srv_animal_attack()->void:
	var id:=_acting()
	var kind:=_animal_kind(id)
	if id==0 or not AdminAnimals.FORMS.has(kind):return
	var s:Dictionary=stats[id]
	if s.hit_t>0.0:return
	var p:Player=players[id]
	if neutral_at(p.net_pos):return
	s.hit_t=1.0
	var reach:float=AdminAnimals.FORMS[kind][4]
	var damage:float=AdminAnimals.FORMS[kind][3]
	var origin:=p.net_pos+Vector3.UP*(0.0 if AdminAnimals.sea(kind) else (.9 if s.get("admin_flight",false) else .45))
	var direction:=Vector3(0,0,-1).rotated(Vector3.RIGHT,clampf(p.net_pitch,-1.5,1.5)).rotated(Vector3.UP,p.net_yaw)
	var victim:=0
	var closest:=reach
	for other in players:
		if other==id or not stats[other].alive or neutral_at(players[other].net_pos) or _animal_invulnerable(other):continue
		var target:Vector3=players[other].net_pos+Vector3.UP*(0.0 if _animal_kind(other)!="" else .85)
		var delta:=target-origin
		var length:=delta.length()
		if length>closest or (length>.2 and direction.dot(delta.normalized())<.35):continue
		var ray:=PhysicsRayQueryParameters3D.create(origin,target,Catalog.SOLID)
		if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():continue
		victim=other
		closest=length
	_all("cl_animal_strike",[id])
	if victim!=0:
		hurt_player(victim,damage,origin,"wurde von einem %s angegriffen"%AdminAnimals.FORMS[kind][0])
		return
	for guard in battle.guards.values():
		var delta:Vector3=guard.position-origin
		if delta.length()<=reach and not neutral_at(guard.position) and (delta.length()<.2 or direction.dot(delta.normalized())>.35):
			battle.hurt_guard(id,guard.id,damage,reach)
			break

@rpc("authority","reliable")
func cl_animal_strike(id:int)->void:
	if players.has(id):players[id].animal_strike()

func _set_admin(id:int,on:bool)->void:
	if not stats.has(id):return
	var s:Dictionary=stats[id]
	if not on:_exit_animal(id)
	s.admin_mode=on
	_set_animal_form(id,str(s.get("admin_animal","")) if on else "",on and s.get("admin_flight",false))

@rpc("any_peer","call_local","reliable")
func srv_admin_mode(on:bool)->void:
	var id:=_acting()
	if id==0 or not is_admin(id):return
	_set_admin(id,on)

# F3 transforms to a bird and starts flight, or returns to the human form.
@rpc("any_peer","call_local","reliable")
func srv_admin_fly(on:bool)->void:
	var id:=_acting()
	if id==0 or not can_edit_harbor(id):return
	if on and (aboard(id) or boat_of(id)!=null):return
	var s:Dictionary=stats[id]
	if not on:_exit_animal(id)
	_admin_form(id,on,on)

# F9 toggles locomotion without transforming. Landing requests are validated.
@rpc("any_peer","call_local","reliable")
func srv_admin_bird_walk(walk:bool)->void:
	var id:=_acting()
	if id==0 or not can_edit_harbor(id) or not stats[id].get("admin_parrot",false):return
	if walk:
		var at:=_admin_ground(id)
		if not at.is_finite():
			_tell(id,"Hier kannst du nicht landen. Fliege über festen Boden.")
			return
		_put(id,at)
	_admin_form(id,true,not walk)

func _account_of(id: int) -> int:
	return int(stats[id].pid.trim_prefix("konto:")) if stats.has(id) and stats[id].pid.begins_with("konto:") else 0

## Wirft hinaus, wer inzwischen gesperrt ist, und übernimmt neue Ränge
func _check_accounts() -> void:
	watch_t = INF   # erst die Antwort abwarten
	var now := await Account.states(stats.keys().map(_account_of).filter(func(a): return a > 0))
	watch_t = WATCH
	for id in stats.keys():
		var s: Dictionary = now.get(_account_of(id), {})
		if s.is_empty():
			continue
		var before := is_admin(id)
		ranks[id] = s.rolle
		if before != is_admin(id):
			if not is_admin(id):_set_admin(id,false)
			_one(id,"cl_harbor_admin",[is_admin(id)])
		if s.get("geloescht", false):
			_peer_left(id)
			_turn_away(id, "Dein Konto wurde gelöscht.")
		elif s.gesperrt:
			_peer_left(id)
			_turn_away(id, "Dein Konto ist gesperrt. Tritt noch einmal bei, dann siehst du, wie lange und warum.")

@rpc("any_peer", "reliable")
func srv_who() -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_server or not ranks.get(id, "") in ["admin", "moderator"]:
		return
	var list := {}
	for pid in known:
		if pid.begins_with("konto:"):
			list[int(pid.trim_prefix("konto:"))] = [known[pid].get("name", ""), false]
	for other in stats:
		if _account_of(other) > 0:
			list[_account_of(other)] = [roster[other].name, true]
	cl_who.rpc_id(id, list)

@rpc("authority", "reliable")
func cl_who(list: Dictionary) -> void:
	staff_list = list
	staff_changed.emit()

@rpc("any_peer", "reliable")
func srv_kick(account: int) -> void:
	var by := multiplayer.get_remote_sender_id()
	if not is_server or not ranks.get(by, "") in ["admin", "moderator"]:
		return
	for id in stats.keys():
		var role: String = ranks.get(id, "")
		if _account_of(id) != account or id == by or role == "admin" or role == "moderator" and ranks[by] != "admin":
			continue
		print("Rausgeworfen: Konto %d von Konto %d" % [account, _account_of(by)])
		_peer_left(id)
		_turn_away(id, "Du wurdest von der Verwaltung aus dem Spiel geworfen.")

func _turn_away(id: int, why: String) -> void:
	cl_denied.rpc_id(id, why)
	await get_tree().create_timer(1.0).timeout
	if id in multiplayer.get_peers():
		multiplayer.multiplayer_peer.disconnect_peer(id)

## Unter dieser Kennung steht ein Konto im Spielstand. Beim ersten Mal übernimmt es, was auf diesem Rechner ohne Konto gespielt wurde
func _claim(account: int, old: String) -> String:
	var pid := "konto:%d" % account
	if not known.has(pid) and known.has(old) and not stats.values().any(func(s): return s.pid == old):
		known[pid] = known[old]
		claimed[old] = known[old].duplicate(true)
		known.erase(old)
		for c in crews.values():
			for e in c.get("also", {}).values():
				if e.pid == old:
					e.pid = pid
	return pid

## Darf dieses Konto so heißen? Sagt sonst, warum nicht. Namen gehören Konten, auch wenn sie gerade nicht spielen
func _name_trouble(pname: String, pid: String) -> String:
	if pname == "Spieler":
		return "Gib deinem Charakter zuerst einen Namen. Das geht im Startmenü unter „Charakter“."
	var key := _name_key(pname)
	if key == "" or RegEx.create_from_string("[^A-Za-z0-9À-ÖØ-öø-ÿ _.'-]").search(pname):
		return "Dieser Name geht nicht. Erlaubt sind Buchstaben, Ziffern, Leerzeichen, Punkt, Strich und Unterstrich. Ändere ihn unter „Charakter“."
	var used := {}
	for k in known:
		used[k] = known[k].get("name", "")
	for id in stats:
		used[stats[id].pid] = roster[id].name
	for k in used:
		if k != pid and k.begins_with("konto:") and _name_key(used[k]) == key:
			return "Den Namen „%s“ hat schon jemand. Wähle unter „Charakter“ einen anderen." % pname
	return ""

## Namen, die man leicht verwechselt, haben denselben Schlüssel: „Anna“, „ANNA“ und „An-na“, auch l, I und 1 oder O und 0
static func _name_key(pname: String) -> String:
	var out := ""
	for c in pname.to_lower():
		if not c in " _.'-":
			out += {"l": "i", "1": "i", "0": "o"}.get(c, c)
	return out

func _enter(id: int, pname: String, pid: String, crew: int, look: Dictionary) -> void:
	callv("rpc_id", [id, "cl_world"] + world_state(crew))
	_add_player(id, pname, pid, crew, look)

@rpc("authority", "reliable")
func cl_denied(why: String) -> void:
	if why == "Dein Konto wurde gelöscht.":
		Account._forget()
	ended.emit(why)

@rpc("authority", "reliable")
func cl_world(map: Dictionary, number: int, up: Array, seen: Array, list: Array, t: float) -> void:
	ready_to_play = false
	invited = {}
	sent = []
	_clear()
	_build_world(map, number)
	for nr in seen:
		isles[nr].seen = true
	for e in up:
		cl_wake(e[0], e[1], [])
	for d in list:
		_add(d)
	clock = t
	ready_to_play = not entry_pending

func _kit() -> Dictionary:
	var inv := Inv.new()
	inv.add("pistol", 1)
	inv.add("blueprint", 1)
	if Net.args.has("harpune"):   # zum Ausprobieren
		inv.add("harpoon", 1)
	return {"inv": inv, "hp": 100.0, "hunger": 75.0, "thirst": 70.0, "loaded": true, "air": 100.0, "gold": 0, "crew": 0, "bed": 0}

## look: gewünschtes Aussehen. Ist es leer, gilt das gespeicherte, bis 0.5.1 nur die Nummer der Figur
func _add_player(id: int, pname: String, pid: String, crew := 0, look := {}) -> void:
	_pot_sent.erase(id)
	pname = _clean(pname, 16, "Spieler")
	for s in stats.values():
		if s.pid == pid and not pid.begins_with("konto:"):   # dieselbe Kennung zweimal, zum Beispiel zwei Fenster auf einem Rechner
			pid += "+"
	var old: Dictionary = known.get(pid, {})
	var s := _kit()
	if not old.is_empty():
		s.merge({"inv": Inv.new(old.slots,old.get("equipment",false)), "hp": old.hp, "hunger": old.hunger, "thirst": old.thirst, "loaded": old.loaded, "gold": old.get("gold",0), "bed": old.get("bed", 0)}, true)
		s.inv.gold += int(old.get("wallet", 0)) + int(old.get("poker_credit", 0))
	if crew == 0:
		crew = old.crew if crews.has(old.get("crew", 0)) else crews.keys()[0]
	s.merge({"pid": pid, "alive": true, "respawn": 0.0, "hit_t": 0.0})
	s.crew = crew
	var skin: int = old.get("skin", (known.size() + roster.size()) % 2)
	look = Figure.clean(look if not look.is_empty() else old.get("look", {}), skin)
	roster[id] = {"name": pname, "skin": skin, "look": look, "crew": crew}
	stats[id] = s
	_one(id, "cl_pid", [pid])
	_one(id,"cl_harbor_admin",[is_admin(id)])
	_share_crews()
	_all("cl_roster", [roster])
	_put(id, old.pos + Vector3.UP * 0.2 if not old.is_empty() else spawn_point(id))
	var berth = old.get("aboard", 0)   # bis 0.3.1 stand hier nur ja oder nein
	var s_: Thing = crew_ship(crew) if berth is bool and berth else things.get(int(berth))
	if s_ and s_.def.kind == "ship":
		_board(id, s_)
	_send_inv(id)
	_share_invites()
	_send_base(id)
	treasure.send(id)
	zones.greet(id)
	_muster(id)
	_one(id, "cl_chat_history", [chat_history])
	_one(id,"cl_poker_seats",[poker.seats.duplicate(true)])
	_one(id, "cl_entry_ready", [])
	_say("%s ist %s." % [pname, "wieder da" if not old.is_empty() else "gestrandet"], Color(0.6, 1, 0.7))
	if Net.dedicated:
		print("Beigetreten: %d (%d Spieler)" % [id, roster.size()])

@rpc("authority", "reliable")
func cl_entry_ready() -> void:
	entry_synced = true

func _peer_left(id: int) -> void:
	if not roster.has(id):
		return
	poker.leave(id,true)
	prank_last.erase(id)
	prank_target_last.erase(id)
	if stats[id].get("admin_flight",false):
		var at:Vector3=players[id].net_pos
		var t:=isle_of(at)
		players[id].net_pos=Vector3(at.x,t.height(at.x,at.z)+.3,at.z) if t.state==Terrain.AWAKE and t.height(at.x,at.z)>0.0 else spawn_point(id)
	stats[id].inv.close()
	_leave_boat(id)
	_remember(id)
	_leave_ship(id)
	var n: String = roster[id].name
	roster.erase(id)
	stats.erase(id)
	ranks.erase(id)
	chat_last.erase(id)
	_all("cl_roster", [roster])
	_share_crews()
	_tidy_invites()
	_say("%s ist gegangen." % n, Color(1, 0.8, 0.5))
	if Net.dedicated:
		print("Gegangen: %d (%d Spieler)" % [id, roster.size()])
	save()

@rpc("authority", "reliable")
func cl_roster(r: Dictionary) -> void:
	roster = r
	if Account.on() and Cfg.look.is_empty() and r.has(me) and not is_server:   # neuer Rechner, der Charakter kommt vom Server
		Cfg.look = r[me].look
		Cfg.player_name = r[me].name
		Cfg.save()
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
			p.figure = roster[id].look
			p.position = spawn_point(id)   # der richtige Ort folgt gleich
			p.name = "P%d" % id
			players[id] = p
			add_child(p)
		players[id].set_label(roster[id].name, "" if crew_of(id) == crew_of(me) else crews.get(crew_of(id), {}).get("name", ""))

func spawn_point(id: int) -> Vector3:
	var c: Vector3 = crews.get(crew_of(id), {}).get("camp", landing)
	var p := c + Vector3(1.6, 0, 0).rotated(Vector3.UP, maxi(0, roster.keys().find(id)) * TAU / 8)
	if not isle_of(p).heights.is_empty():
		p.y = height(p.x, p.z)
	return p + Vector3.UP * 0.15

# --- Bündnisse --------------------------------------------------------------------

func crew_of(id: int) -> int:
	return roster.get(id, {}).get("crew", 0)

## Bündnis, dem eine Insel gehört, sonst 0
func owner_of(nr: int) -> int:
	for c in crews:
		if crews[c].isle == nr or crews[c].get("also", {}).has(nr):
			return c
	return 0

## Gehört etwas einem anderen Bündnis? Was ein aufgelöstes Bündnis zurücklässt, gehört niemandem.
func foreign(t: Thing, crew := 0) -> bool:
	return t.crew != (crew if crew != 0 else crew_of(me)) and crews.has(t.crew)

## Ein eigenes oder herrenloses Ding dieser Art
func mine(type: String) -> Thing:
	for t in things.values():
		if t.type == type and not foreign(t):
			return t
	return null

## Die Insel in der Mitte zählt immer als Heimat, auch bevor jemand sie bekommt
func _is_home(t: Terrain) -> bool:
	return t == terrain or owner_of(isles.find(t)) != 0

func _crabs(t: Terrain) -> int:
	if t.form.has("harbor"):
		return 0
	return 11 if _is_home(t) else 6

static func _clean(text: String, n: int, other: String) -> String:
	text = text.replace("\n", " ").strip_escapes().strip_edges().left(n).strip_edges()
	return text if text != "" else other

## Heißt schon ein anderes Bündnis so? Groß und klein zählt nicht
func name_taken(cname: String, but: int) -> bool:
	return crews.keys().any(func(c): return c != but and crews[c].name.to_lower() == cname.to_lower())

## Für Namen, die niemand gewählt hat: hängt eine Zahl an, wenn es ihn schon gibt
func _free_name(cname: String, but := 0) -> String:
	var n := 1
	var out := cname
	while name_taken(out, but):
		n += 1
		out = "%s %d" % [cname.left(20), n]
	return out

## Kennungen aller Mitglieder, auch der abwesenden
func _members(crew: int) -> Dictionary:
	var out := {}
	for pid in known:
		if known[pid].crew == crew:
			out[pid] = false
	for s in stats.values():
		out.erase(s.pid)
		if s.crew == crew:
			out[s.pid] = true
	return out

## Was alle über die Bündnisse wissen: Name, Insel, Strand, Mitglieder und wie viele davon da sind
func crew_list() -> Dictionary:
	if not is_server:
		return crews
	var out := {}
	for c in crews:
		var m := _members(c)
		out[c] = {"name": crews[c].name, "isle": crews[c].isle, "camp": crews[c].camp, "count": m.size(), "on": m.values().count(true), "also": crews[c].get("also", {}).duplicate(true), "flag": crews[c].get("flag", {}), "titled": crews[c].get("titled", false), "posts": crews[c].get("posts", {}).duplicate(true), "megalodon_blueprint_unlocked": crews[c].get("megalodon_blueprint_unlocked",false), "ship_variant_plan": crews[c].get("ship_variant_plan",ShipVariant.START)}
	return out

func _share_crews() -> void:
	var list := crew_list()
	for id in roster:
		if id != 1:
			cl_crews.rpc_id(id, list)

@rpc("authority", "reliable")
func cl_crews(list: Dictionary) -> void:
	crews = list
	_hoist()

@rpc("authority", "reliable")
func cl_pid(pid: String) -> void:
	my_pid = pid

var flag_t := 0.0
var flags := {}   # Inselnummer → Flagge des Bündnisses, dem sie gehört

## Eine Flagge hat, wer nicht allein ist oder selbst eine gestaltet hat
func has_flag(c: Dictionary) -> bool:
	return c.get("count", 1) > 1 or not c.get("flag", {}).is_empty()

## Zeigt auf jeder wachen Insel eines Bündnisses dessen Flagge
func _hoist() -> void:
	if not visual:
		return
	var want := {}
	var all := crew_list()
	for c in all:
		if has_flag(all[c]):
			_sew(c, all[c])
			want[all[c].isle] = [c, all[c].camp]
			for nr in all[c].also:
				want[nr] = [c, all[c].also[nr].camp]
	var homes := _homes()
	for nr in homes:   # auch auf einer Insel, die niemandem gehört, weht sie über der Basis
		if not want.has(nr):
			for c in homes[nr]:
				if all.has(c) and has_flag(all[c]):
					want[nr] = [c, homes[nr][c]]
					break
	for c in cloths.keys():
		if not all.has(c) or not has_flag(all[c]):
			cloths[c][0].queue_free()
			cloths.erase(c)
	for nr in flags.keys():
		if not want.has(nr) or isles[nr].state != Terrain.AWAKE or want[nr][0] != flags[nr].crew:
			flags[nr].queue_free()
			flags.erase(nr)
	for nr in want:
		if isles.size() <= nr or isles[nr].state != Terrain.AWAKE:
			continue
		var c: int = want[nr][0]
		var at: Vector3 = homes.get(nr, {}).get(c, Vector3.INF)
		var f: Flag = flags.get(nr)
		var fresh := f == null
		if fresh:
			f = Flag.new()
			f.crew = c
			f.face = flag_of(c)
			add_child(f)
			flags[nr] = f
		var post: Dictionary = all[c].get("posts", {}).get(nr, {})
		if not post.is_empty():
			f.foe = c != crew_of(me)
			f.placed = true
			f.position = _post_at(isles[nr], post)
			f.rotation.y = post.yaw
			continue
		if not fresh and not f.placed and f.base == at and (at == Vector3.INF or _flag_fits(isles[nr], f.position, f.rotation.y, _around(at), f.tight)):
			f.foe = c != crew_of(me)
			continue
		f.foe = c != crew_of(me)
		f.base = at
		f.placed = false
		_raise(f, isles[nr], want[nr][1])

## Wo die Bündnisse wohnen: Insel → Bündnis → Ort seiner ältesten Hängematte, sonst mitten in seinem größten Haus
func _homes() -> Dictionary:
	var beds := {}
	var floors := {}
	for t: Thing in things.values():
		if t.crew != 0 and t.type in ["hammock", "h_floor"]:
			var nr := isles.find(isle_of(t.position))
			var list: Dictionary = (beds if t.type == "hammock" else floors).get_or_add(nr, {})
			list.get_or_add(t.crew, []).append(t)
	var out := {}
	for nr in floors:
		for c in floors[nr]:
			var all: Array = floors[nr][c]
			var key := hash(all.map(func(t): return t.id))
			if houses.get([nr, c], [0])[0] != key:   # nur rechnen, wenn sich am Haus etwas geändert hat
				var best: Thing = null
				var most := 0
				for t: Thing in all:
					var n := all.filter(func(o): return o.position.distance_to(t.position) < 7.0).size()
					if n > most or (n == most and t.id < best.id):
						most = n
						best = t
				houses[[nr, c]] = [key, best.position]
			out.get_or_add(nr, {})[c] = houses[[nr, c]][1]
	for nr in beds:
		for c in beds[nr]:
			out.get_or_add(nr, {})[c] = beds[nr][c].reduce(func(a, b): return a if a.id < b.id else b).position
	return out

var houses := {}   # [Insel, Bündnis] → [Prüfzahl der Böden, Mitte], siehe _homes

## Stellt die Flagge neben die Basis, wo Mast und Tuch frei stehen, am liebsten zum Strand hin. Ohne Basis steht sie am Strand
func _raise(f: Flag, t: Terrain, beach: Vector3) -> void:
	if f.base != Vector3.INF:
		var near := _around(f.base)
		var to := Vector2(beach.x - f.base.x, beach.z - f.base.z).angle()
		for tight in [false, true]:   # notfalls darf das Tuch zwischen Palmen hängen
			for r in range(8):
				for k in 16:
					var a := to + (k + 1) / 2 * (TAU / 16 if k % 2 else -TAU / 16)
					var d := Vector2.from_angle(a) * (3.4 + r * 1.6)
					var at := Vector3(f.base.x + d.x, t.height(f.base.x + d.x, f.base.z + d.y), f.base.z + d.y)
					for turn in [0.0, 0.8, -0.8, 1.6, -1.6]:
						if _flag_fits(t, at, -a + turn, near, tight):
							f.position = at
							f.rotation.y = -a + turn
							f.tight = tight
							return
	var inland := Vector2(t.mid.x - beach.x, t.mid.y - beach.z).normalized() * 3.2   # neben dem Platz, an dem man aufwacht
	f.position = Vector3(beach.x + inland.x, t.height(beach.x + inland.x, beach.z + inland.y), beach.z + inland.y)
	f.rotation.y = -inland.angle()

## Wo eine versetzte Flagge steht. Ist das Haus darunter weg oder dort gegraben worden, steht sie wieder auf dem Boden
func _post_at(t: Terrain, post: Dictionary) -> Vector3:
	return post.at if things.has(post.on) else Vector3(post.at.x, t.height(post.at.x, post.at.z), post.at.z)

## Die eigene Flagge auf der Insel, auf der man gerade ist, sonst null
func my_flag() -> Flag:
	var f: Flag = flags.get(isles.find(isle_of(players[me].position))) if players.has(me) else null
	return f if f and f.crew == crew_of(me) else null

## Kann ein Bündnis seine Flagge hier aufstellen? on: Bauteil, auf dem sie stehen soll, 0: Boden. Leer: ja, sonst der Grund
func check_post(crew: int, at_: Vector3, on: int, from: Vector3) -> String:
	if neutral_at(at_):
		return "Der Hafen bleibt neutral."
	var t := isle_of(at_)
	var nr := isles.find(t)
	if owner_of(nr) != crew and (owner_of(nr) != 0 or not _homes().get(nr, {}).has(crew)):
		return "Eure Flagge kann nur auf eurer Insel stehen."
	if from.distance_to(at_) > 9.0:
		return "Das ist zu weit weg."
	if on != 0:
		var o: Thing = things.get(on)
		if o == null or o.def.kind != "build" or o.crew != crew or Vector2(o.position.x - at_.x, o.position.z - at_.z).length() > 3.5 or absf(o.position.y - at_.y) > 4.0:
			return "Darauf hält sie nicht."
	elif at_.y < Terrain.WATER + 0.3:
		return "Im Wasser hält sie nicht."
	elif absf(t.height(at_.x, at_.z) - at_.y) > 0.5 or t.inside_mine(at_):
		return "Ziel auf den Boden, einen Hausboden oder ein Dach."
	elif t.slope(at_.x, at_.z, 0.6) > 1.0:
		return "Hier ist es zu steil."
	for o: Thing in things.values():
		var d := Vector2(o.position.x - at_.x, o.position.z - at_.z).length()
		if o.def.kind == "build":
			if d < 1.9 and o.position.y > at_.y + 1.0:
				return "Darüber ist kein Platz für den Mast."
		elif d < 0.8 and not o.def.has("soft") and o.def.kind != "pickup" and absf(o.position.y - at_.y) < 3.0:
			return "Da steht etwas im Weg."
	return ""

## Versetzt die Flagge des eigenen Bündnisses, das darf jeder darin und kostet nichts
@rpc("any_peer", "call_local", "reliable")
func srv_post(at_: Vector3, yaw: float, on: int) -> void:
	var id := _acting()
	if id == 0 or not at_.is_finite() or not is_finite(yaw) or aboard(id):
		return
	var crew: int = stats[id].crew
	if not has_flag(crew_list()[crew]):
		return
	var why := check_post(crew, at_, on, players[id].net_pos)
	if why != "":
		_tell(id, why)
		return
	crews[crew].get_or_add("posts", {})[isles.find(isle_of(at_))] = {"at": at_, "yaw": wrapf(yaw, -PI, PI), "on": on}
	_share_crews()
	_hoist()
	_say_crew(crew, "%s hat eure Flagge versetzt." % roster[id].name, Color(0.7, 1, 0.8))
	save()

## Alles, was einer Flagge bei der Basis im Weg stehen kann
func _around(at: Vector3) -> Array:
	return things.values().filter(func(t): return absf(t.position.x - at.x) < 24.0 and absf(t.position.z - at.z) < 24.0 and not t.def.has("soft") and t.def.kind != "pickup")

## Steht der Mast auf festem, ebenem Boden und nichts zu nah an ihm oder am Tuch?
func _flag_fits(t: Terrain, at: Vector3, yaw: float, near: Array, tight: bool) -> bool:
	if at.y < Terrain.WATER + 0.7 or absf(t.height(at.x, at.z) - at.y) > 0.1 or t.slope(at.x, at.z, 0.8) > 0.7 or t.inside_mine(at) or t.at_mouth(at.x, at.z, 1.0):
		return false
	var foot := Vector2(at.x, at.z)
	var out := Vector2(cos(yaw), -sin(yaw))
	for o: Thing in near:
		var p := Vector2(o.position.x, o.position.z)
		var build: bool = o.def.kind == "build"
		var d := p.distance_to(foot)
		if d < (12.0 if o.type == "ship" else 3.6 if o.def.has("door") else 2.6 if build else 1.5):
			return false
		if (build and o.position.y > at.y + 1.0) or (o.type == "palm" and not tight):
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, foot, foot + out * Flag.SIZE.x)) < 2.4:
				return false
	return true

var cloths := {}   # Bündnis → [SubViewport mit dem Bild seiner Flagge, FlagFace, Prüfzahl]

## Zeichnet das Tuch neu, wenn sich Entwurf oder Name geändert haben. Mast und Seekarte zeigen dasselbe Bild
func _sew(c: int, crew: Dictionary) -> void:
	var foe := c != crew_of(me)
	var key := hash([crew.name, crew.get("flag", {}), foe])
	if not cloths.has(c):
		var view := SubViewport.new()
		view.size = Vector2i(FlagFace.SIZE)
		var face := FlagFace.new()
		view.add_child(face)
		add_child(view)
		cloths[c] = [view, face, 0]
	if cloths[c][2] != key:
		cloths[c][2] = key
		cloths[c][1].show_design(crew.get("flag", {}), crew.name, foe)
		cloths[c][0].render_target_update_mode = SubViewport.UPDATE_ONCE

## Bild der Flagge eines Bündnisses, null: Es hat keine
func flag_of(crew: int) -> Texture2D:
	return cloths[crew][0].get_texture() if cloths.has(crew) else null

## Hisst eine selbst gestaltete Flagge, das kostet eine Tinte
@rpc("any_peer", "call_local", "reliable")
func srv_flag(design: Dictionary) -> void:
	var id := _acting()
	if id == 0:
		return
	design = FlagFace.clean(design)
	var c: Dictionary = crews[stats[id].crew]
	if design.is_empty():
		_tell(id, "Diese Flagge lässt sich nicht hissen. Male sie mit einem dickeren Pinsel.")
		return
	if design == c.get("flag", {}):
		return
	if stats[id].inv.count("ink") < 1:
		_tell(id, "Dir fehlt Tinte.")
		return
	stats[id].inv.take("ink", 1)
	_send_inv(id)
	c.flag = design
	_share_crews()
	_hoist()
	_say_crew(stats[id].crew, "%s hat eure neue Flagge gehisst." % roster[id].name, Color(0.7, 1, 0.8))
	save()

@rpc("authority", "reliable")
func cl_answer(text: String) -> void:
	answered.emit(text)

@rpc("authority", "reliable")
func cl_invites(mine_: Dictionary, sent_: Array) -> void:
	invited = mine_
	sent = sent_

@rpc("authority", "reliable")
func cl_chart(list: Array) -> void:
	for nr in isles.size():
		isles[nr].seen = nr in list

## Gründet ein Bündnis auf einer freien Heimatinsel, am liebsten auf einer unberührten. Sind alle vergeben, gibt es eine
## der unbewohnten Inseln, zuletzt die eines Abwesenden, der nie etwas gebaut hat. 0, wenn gar nichts frei ist
func _found(cname: String) -> int:
	var best := -1
	for nr in [0] + range(Isles.COUNT + 1, Isles.COUNT + Isles.HOMES + 1):
		if owner_of(nr) == 0 and (best < 0 or (isles[best].known and not isles[nr].known)):
			best = nr
	if best < 0:
		best = _wild()
	if best < 0:
		best = _idle()
	if best < 0:
		return 0
	var t := isles[best]
	if t.heights.is_empty():
		t.generate(t.form.seed)
	var c := next_crew
	next_crew += 1
	crews[c] = {"name": _free_name(cname), "isle": best, "camp": landing if best == 0 else Isles.beach(t), "seen": _counted(best)}
	if Net.args.has("schiff"):
		_gift.call_deferred()
	return c

## Eine unbewohnte Insel zählt weiter zu den 30, auch wenn jetzt jemand darauf wohnt
func _counted(nr: int) -> Array:
	return [nr] if nr > 0 and nr <= Isles.COUNT else []

## Unbewohnte Insel, auf der ein Anfang möglich ist: groß genug für eine Quelle und noch nie betreten
func _wild() -> int:
	for nr in range(1, Isles.COUNT + 1):
		var f: Dictionary = isles[nr].form
		if owner_of(nr) == 0 and not isles[nr].known and f.radius > 41.0 and f.kind != 3:
			return nr
	return -1

## Insel eines Bündnisses, von dem niemand da ist und dem auf der ganzen Welt nichts gehört. Es löst sich auf, wer
## zurückkommt, behält seinen Rucksack und beginnt auf einer anderen Insel
func _idle() -> int:
	var busy := {}
	for list in [things.values().map(func(t): return t.crew), waiting.values().map(func(d): return d[7])] + isles.map(func(t): return t.stored.map(func(d): return d[7])):
		for c in list:
			busy[c] = true
	for c in crews.keys():
		if not busy.has(c) and crews[c].get("also", {}).is_empty() and not true in _members(c).values():
			var nr: int = crews[c].isle
			crews.erase(c)
			return nr
	return -1

## Ist jemand Teil eines Bündnisses, also nicht allein auf seiner Insel?
func allied(crew: int) -> bool:
	return crew_list().get(crew, {}).get("count", 0) > 1

@rpc("any_peer", "call_local", "reliable")
func srv_invite(who: int, cname: String) -> void:
	var id := _acting()
	if id == 0 or not stats.has(who) or who == id or stats[who].crew == stats[id].crew:
		return
	var crew: int = stats[id].crew
	var alone := _members(crew).size() < 2
	var n: String = roster[who].name
	var called: String = crews[crew].name
	if alone:
		called = _clean(cname, 24, called if crews[crew].get("titled", false) else _free_name("Bündnis von " + roster[id].name, crew))
	if name_taken(called, crew):
		_answer(id, "„%s“ heißt schon ein anderes Bündnis." % called)
	elif _members(crew).size() >= CREW_MAX:
		_answer(id, "Euer Bündnis ist voll.")
	elif invites.has(who):
		_answer(id, "%s überlegt gerade noch." % n)
	elif clock - refused.get([stats[id].pid, stats[who].pid], -1e9) < 30.0:
		_answer(id, "%s hat gerade abgelehnt. Warte einen Moment." % n)
	else:
		invites[who] = {"from": id, "crew": crew, "name": called, "until": clock + PATIENCE}
		_share_invites()
		_answer(id, "%s ist eingeladen." % n)

func _answer(id: int, text: String) -> void:
	_one(id, "cl_answer", [text])

## Jeder erfährt, wer ihn einlädt und wen das eigene Bündnis gerade eingeladen hat
func _share_invites() -> void:
	for id in stats:
		var mine: Dictionary = invites.get(id, {})
		var sent := invites.keys().filter(func(w): return invites[w].crew == stats[id].crew)
		_one(id, "cl_invites", [{} if mine.is_empty() else {"by": roster[mine.from].name, "name": mine.name}, sent])

## Einladungen verfallen mit der Zeit, oder wenn sich die Lage geändert hat
func _tidy_invites() -> void:
	var stale := invites.keys().filter(func(w):
		var i: Dictionary = invites[w]
		return clock > i.until or not stats.has(w) or not stats.has(i.from) or stats[i.from].crew != i.crew or stats[w].crew == i.crew)
	for w in stale:
		if clock > invites[w].until and stats.has(invites[w].from) and stats.has(w):
			_answer(invites[w].from, "%s hat nicht geantwortet." % roster[w].name)
		invites.erase(w)
	if not stale.is_empty():
		_share_invites()

@rpc("any_peer", "call_local", "reliable")
func srv_accept(yes: bool) -> void:
	var id := _acting()
	_tidy_invites()
	if id == 0 or not invites.has(id):
		return
	var i: Dictionary = invites[id]
	invites.erase(id)
	if not yes:
		refused[[stats[i.from].pid, stats[id].pid]] = clock
		_answer(i.from, "%s hat abgelehnt." % roster[id].name)
	elif _members(i.crew).size() >= CREW_MAX:
		_answer(id, "Dieses Bündnis ist inzwischen voll.")
	else:
		if _members(i.crew).size() < 2:
			crews[i.crew].name = _free_name(i.name, i.crew)
			crews[i.crew].titled = true
		var old: int = stats[id].crew
		if _members(old).size() < 2:
			_merge(old, i.crew, stats[id].pid)
		_move(id, i.crew)
		_say("%s gehört jetzt zum Bündnis „%s“." % [roster[id].name, crews[i.crew].name], Color(0.6, 1, 0.7))
		_answer(i.from, "%s hat angenommen." % roster[id].name)
	_tidy_invites()
	_share_invites()

## Benennt das Bündnis um, das darf jeder darin und auch, wer allein ist. Alles andere hängt an der Nummer, nicht am Namen
@rpc("any_peer", "call_local", "reliable")
func srv_rename(cname: String) -> void:
	var id := _acting()
	if id == 0:
		return
	var crew: int = stats[id].crew
	var c: Dictionary = crews[crew]
	cname = _clean(cname, 24, c.name)
	if cname == c.name:
		return
	if name_taken(cname, crew):
		_answer(id, "„%s“ heißt schon ein anderes Bündnis." % cname)
		return
	c.name = cname
	c.titled = true
	for w in invites:   # wer gerade überlegt, soll den neuen Namen sehen
		if invites[w].crew == crew:
			invites[w].name = cname
	_share_invites()
	_share_crews()
	_hoist()
	_all("cl_roster", [roster])
	_say_crew(crew, "%s hat euer Bündnis umbenannt. Es heißt jetzt „%s“." % [roster[id].name, cname] if allied(crew) else "Dein Bündnis heißt jetzt „%s“." % cname, Color(0.7, 1, 0.8))
	save()

## Verlassen: Wer eine eigene Insel mitgebracht hat, bekommt sie samt Schiff zurück, sonst gibt es eine neue
@rpc("any_peer", "call_local", "reliable")
func srv_quit() -> void:
	var id := _acting()
	if id == 0 or _members(stats[id].crew).size() < 2:
		return
	var old: int = stats[id].crew
	var c := _take_back(old, stats[id].pid, roster[id].name)
	if c == 0:
		c = _found(roster[id].name)
	if c == 0:
		_answer(id, "Gerade ist keine Insel frei. Versuch es später noch einmal.")
		return
	for nr in crews[old].seen + [crews[old].isle]:   # was man gesehen hat, bleibt auf der Karte
		if not nr in crews[c].seen and nr != crews[c].isle:
			crews[c].seen.append(nr)
	var was: String = crews[old].name
	_move(id, c)
	_say("%s hat das Bündnis „%s“ verlassen." % [roster[id].name, was], Color(1, 0.8, 0.5))
	_tidy_invites()

## Zieht mit dem Rucksack zu einem anderen Bündnis um
func _move(id: int, crew: int) -> void:
	_leave_boat(id)
	_leave_ship(id)
	stats[id].crew = crew
	stats[id].bed = 0
	roster[id].crew = crew
	_send_base(id)
	treasure.send(id)
	_remember(id)
	_share_crews()
	_all("cl_roster", [roster])
	for o in stats:
		if stats[o].crew == crew:
			_one(o, "cl_chart", [crews[crew].seen])
	_put(id, spawn_point(id))
	save()

## Wer allein war, bringt seine Insel und sein Schiff mit. also merkt sich, wem was gehört hat
func _merge(old: int, crew: int, pid: String) -> void:
	var o: Dictionary = crews[old]
	var c: Dictionary = crews[crew]
	var ship := crew_ship(old)
	var also: Dictionary = c.get_or_add("also", {})
	also[o.isle] = {"pid": pid, "camp": o.camp, "ship": ship.id if ship else 0, "flag": o.get("flag", {})}
	if o.get("titled", false):
		also[o.isle].name = o.name   # wer wieder geht, bekommt auch den Namen zurück
	for k in ["flag", "map"]:   # eine eigene Flagge und die Suche nach einem Schatz gehen weiter, wenn das neue Bündnis noch nichts davon hat
		if c.get(k, {}).is_empty():
			c[k] = o.get(k, {})
	also.merge(o.get("also", {}))
	c.get_or_add("posts", {}).merge(o.get("posts", {}))   # versetzte Flaggen bleiben stehen
	for nr in o.seen + [o.isle]:
		if not nr in c.seen and nr != c.isle:
			c.seen.append(nr)
	_hand(old, crew, -1)
	crews.erase(old)

func _take_back(crew: int, pid: String, cname: String) -> int:
	var c: Dictionary = crews[crew]
	var also: Dictionary = c.get("also", {})
	var mine := also.keys().filter(func(nr): return also[nr].pid == pid)
	if mine.is_empty():
		return 0
	var n := next_crew
	next_crew += 1
	var rest := {}
	for nr in mine:
		rest[nr] = also[nr]
		also.erase(nr)
	var first: Dictionary = rest[mine[0]]
	rest.erase(mine[0])
	crews[n] = {"name": _free_name(first.get("name", cname)), "isle": mine[0], "camp": first.camp, "seen": _counted(mine[0]), "also": rest, "flag": first.get("flag", {}), "titled": first.has("name")}
	for nr in mine:
		_hand(crew, n, nr)
		if c.get("posts", {}).has(nr):
			crews[n].get_or_add("posts", {})[nr] = c.posts[nr]
			c.posts.erase(nr)
	for e in [first] + rest.values():
		if things.has(e.ship) and things[e.ship].crew == crew:
			_all("cl_hand_one", [e.ship, n])
	return n

## Übergibt, was ein Bündnis gebaut hat, einem anderen: alles (nr -1) oder nur, was auf einer Insel steht. Schiffe nur mit allem
func _hand(from: int, to: int, nr: int) -> void:
	for i in isles.size():
		if nr < 0 or i == nr:
			for d in isles[i].stored:
				if d[7] == from:
					d[7] = to
	_all("cl_hand", [from, to, nr])

@rpc("authority", "reliable")
func cl_hand(from: int, to: int, nr: int) -> void:
	var here := func(p: Vector3, type: String) -> bool: return nr < 0 or (type != "ship" and isle_of(p) == isles[nr])
	for t in things.values():
		if t.crew == from and here.call(t.position, t.type):
			t.crew = to
	for d in waiting.values():
		if d[7] == from and here.call(d[2], d[1]):
			d[7] = to

@rpc("authority", "reliable")
func cl_hand_one(nr: int, to: int) -> void:
	if things.has(nr):
		things[nr].crew = to

func _say_crew(crew: int, text: String, col := Color.WHITE) -> void:
	for id in stats:
		if stats[id].crew == crew:
			_tell(id, text, col)

## Warnt die Besitzer, höchstens einmal in der Minute
func _alarm(crew: int) -> void:
	if crews.has(crew) and clock - alarm.get(crew, -1e9) > 60.0:
		alarm[crew] = clock
		_say_crew(crew, "Alarm! Jemand plündert, was euch gehört.", Color(1, 0.4, 0.3))

## Ort der Hängematte, in der jemand zuletzt geschlafen hat, mit Drehung. Leer, wenn sie weg ist
func _bed(id: int) -> Array:
	if stats[id].bed == 0:
		return []
	var list := _thing_list()
	for t in isles:   # sie kann auch auf einer Insel hängen, die gerade schläft
		list += t.stored
	for d in list:
		if d[0] == stats[id].bed and d[1] == "hammock":
			return [d[2], d[3]]
	return []

func _send_base(id: int) -> void:
	var b := _bed(id)
	_one(id, "cl_base", [b[0] if not b.is_empty() else Vector3.INF])

var base := Vector3.INF   # die eigene Basis auf der Seekarte, INF: noch nirgends geschlafen

@rpc("authority", "reliable")
func cl_base(at_: Vector3) -> void:
	base = at_

## Wo man nach dem Tod aufwacht: neben der Hängematte, in der man zuletzt geschlafen hat, sonst am Strand
func _wake_up(id: int) -> Vector3:
	var s: Dictionary = stats[id]
	if s.bed != 0:
		var b := _bed(id)
		if not b.is_empty():
			return b[0] + Vector3(0, 0.1 - Catalog.HANG_H, 0.75).rotated(Vector3.UP, b[1])
		s.bed = 0
		_send_base(id)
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
	_prank_visual_tick(dt)
	if not roster.is_empty():
		clock += dt
		watch_t -= dt
		if watch_t <= 0.0 and Net.dedicated and Account.needed:
			_check_accounts()
	if terrain:
		Waves.tick(self, dt)
		_tend()
	if env:
		env.update(self)
	flag_t -= dt
	if flag_t <= 0.0 and terrain:
		flag_t = 1.0
		_hoist()
	if visual and terrain:
		var list := []
		var eye := get_viewport().get_camera_3d()
		for b in boats.values():
			if list.size() < 8 and (eye == null or eye.global_position.distance_to(b.position) < 150.0):
				list.append(b.global_transform)
		var hulls := []
		var crests := []
		for s in ships.values():
			if hulls.size() < 4 and s.data.stage >= 2 and (eye == null or eye.global_position.distance_to(s.position) < 200.0):
				hulls.append(s.model.global_transform if s.model else s.global_transform)
			if s.surge and s.surge.crest.size() > 0:
				crests.append(s.surge.crest)
		for r in battle.raiders.values():
			if hulls.size() < 4 and r.sinking <= 0.0:
				hulls.append(r.model.global_transform if r.model else r.global_transform)
		if eye:
			sea.update(eye.global_position, list, hulls)
			sea.crash(crests)
	var p: Player = players.get(me)
	if visual and p and terrain:
		var t := isle_of(p.position)
		Sfx.surf_at(t.shore(t.angle_of(p.position)) - t.from_mid(p.position) if t.state == Terrain.AWAKE else -30.0)
		_gulls(dt, p, t)

var gull_t := 12.0

## Ab und zu ruft bei Tag irgendwo über dem Strand eine Möwe
func _gulls(dt: float, p: Player, t: Terrain) -> void:
	gull_t -= dt
	if gull_t > 0.0:
		return
	gull_t = randf_range(20.0, 55.0)
	if daytime() > 0.52 or t.from_mid(p.position) > 170.0 or p.position.y < Terrain.WATER - 1.5:
		return
	var d := Vector2.from_angle(randf() * TAU) * randf_range(12.0, 34.0)
	Sfx.at("gull", p.position + Vector3(d.x, randf_range(9.0, 18.0), d.y), self, -4.0)

func _physics_process(dt: float) -> void:
	if not is_server:
		return
	_prank_tick(dt)
	second_t -= dt
	if second_t <= 0.0:
		second_t = 1.0
		_write_status()
		if not roster.is_empty():
			_all("cl_time", [clock])
			_grow()
			_dismiss()
			_watch()
			_send_crab_pots()
			_night_skeletons()
			_salt_giants()
			_discover()
			_tidy_invites()
	if roster.is_empty():
		return
	poker.tick()
	save_t -= dt
	if save_t <= 0.0:
		save_t = 60.0
		save()
	_drift(dt)
	_players_tick(dt)
	_fires(dt)
	for c in crabs.values():
		c.think(dt)
	for f in fishes.values():
		f.think(dt)
	trap_t-=dt
	if trap_t<=0.0:
		trap_t=.1
		_trap_tick()
	sync_t -= dt
	if sync_t <= 0.0:
		sync_t = 0.05
		_send_state()

# Map records include sleeping islands; clients only receive their crew's markers.
func _send_crab_pots()->void:
	if not is_server:return
	var by_crew:Dictionary={}
	for t:Thing in things.values():
		if t.type=="crab_pot":
			by_crew.get_or_add(t.crew,[]).append([t.id,t.position,float(t.data.get("laid",clock))])
	var records:Array=waiting.values()
	for island in isles:records.append_array(island.stored)
	for d in records:
		if d[1]=="crab_pot" and not things.has(d[0]):
			var list:Array=by_crew.get_or_add(d[7],[])
			if not list.any(func(e):return e[0]==d[0]):list.append([d[0],d[2],float(d[6].get("laid",clock))])
	for id in _pot_sent.keys():
		if not stats.has(id):_pot_sent.erase(id)
	for id in stats:
		var list:Array=by_crew.get(stats[id].crew,[])
		if not _pot_sent.has(id) or _pot_sent[id]!=list:
			_pot_sent[id]=list.duplicate(true)
			_one(id,"cl_crab_pots",[list])

@rpc("authority","reliable")
func cl_crab_pots(list:Array)->void:
	crab_pot_markers=list

static func pot_roll(random:RandomNumberGenerator)->int:
	return random.randi_range(1,Catalog.POT_MAX) if random.randf()<Catalog.POT_CHANCE else 0

func _collect_pot(id:int,t:Thing)->void:
	if t.crew!=stats[id].crew:
		_tell(id,"Diese Krabbenfalle gehört einem anderen Bündnis.")
		return
	if clock<float(t.data.get("laid",clock))+Catalog.DAY:
		_tell(id,"Die Krabbenfalle ist noch nicht bereit. Warte einen Spieltag.")
		return
	# Roll just once, even if the player needs to free inventory space.
	var count:int=int(t.data.get("catch",-1))
	if count<0:
		count=pot_roll(rng)
		var state:Dictionary=t.data.duplicate()
		state["catch"]=count
		_set_data(t.id,state)
		save()
	var inv:Inv=stats[id].inv
	var before:=inv.slots.duplicate(true)
	if inv.add("crab_pot",1)>0 or (count>0 and inv.add("crab_raw",count)>0):
		inv.slots=before
		_tell(id,"Mach Platz für Falle und Fang im Rucksack.")
		return
	_all("cl_gone",[t.id,false])
	_send_inv(id)
	_one(id,"cl_got",["crab_pot",1])
	if count>0:_one(id,"cl_got",["crab_raw",count])
	_tell(id,"Krabbenfalle eingeholt: %d Krabben. Du kannst sie erneut auslegen."%count)
	_send_crab_pots()
	save()

func _trap_tick()->void:
	if not is_server:return
	for t:Thing in traps.values():
		if not crews.has(t.crew) or neutral_at(t.position) or navy_at(t.position):continue
		for key in t.trap_contacts.keys():
			if float(t.trap_contacts[key])<=clock:t.trap_contacts.erase(key)
		for id:int in players:
			if not stats.has(id) or not stats[id].alive or stats[id].crew==t.crew or _animal_invulnerable(id):continue
			var p:Vector3=players[id].net_pos
			if t.position.distance_squared_to(p)>9.0 or aboard(id) or boat_of(id)!=null or neutral_at(p) or navy_at(p):continue
			if t.trap_hit(p,Vector2i(0,id),clock):hurt_player(id,Catalog.TRAP_DAMAGE,t.position,"ist in eine Stachelfalle geraten")
		for c:Crab in crabs.values():
			if c.hp<=0 or (c is Beast and c.kind=="goat"):continue
			if t.trap_hit(c.position,Vector2i(1,c.id),clock):_hurt_crab(c,Catalog.TRAP_DAMAGE,t.position)
		for g:NavyGuard in battle.guards.values():
			if g.ship_id!=0 or g.hp<=0:continue
			if t.trap_hit(g.position,Vector2i(2,g.id),clock):battle.trap_hurt_guard(g.id,Catalog.TRAP_DAMAGE)

@rpc("authority", "unreliable_ordered")
func cl_time(t: float) -> void:
	clock = t

## Wer eine fremde Insel betritt, entdeckt sie für alle
func _discover() -> void:
	for id in players:
		var t := isle_of(players[id].net_pos)
		var nr := isles.find(t)
		var c: Dictionary = crews[stats[id].crew]
		if nr != c.isle and not nr in c.seen and t.state == Terrain.AWAKE and not aboard(id) and t.height(players[id].net_pos.x, players[id].net_pos.z) > -0.3:
			c.seen.append(nr)
			for o in stats:
				if stats[o].crew == stats[id].crew:
					_one(o, "cl_seen", [nr])

func _grow() -> void:
	for i in range(regrow.size() - 1, -1, -1):
		var r: Array = regrow[i]
		if r[0] > clock or isle_of(r[2]).state != Terrain.AWAKE:
			continue
		var free := true
		for p in players.values():
			free = free and p.net_pos.distance_to(r[2]) > 6.0
		for t in things.values():
			if t.def.kind in ["build", "ship", "fire", "desk", "furnace", "box","trap"] and t.position.distance_to(r[2]) < (13.0 if t.type == "ship" else 2.6):
				free = false
		regrow.remove_at(i)
		if r[1] != "powder":   # inzwischen kann dort ein Loch sein
			r[2].y = height(r[2].x, r[2].z)
		if free:
			_spawn(r[1], r[2], r[3])
		else:
			regrow.append([clock + 30.0, r[1], r[2], r[3]])
	# Geplünderte Truhen verschwinden, irgendwo auf der Insel taucht später eine neue auf
	for t in things.values():
		if t.def.kind == "chest" and t.data != null and clock - float(t.data) > 150.0:
			_all("cl_gone", [t.id, false])
	for c in crews.values():
		if isles[c.isle].state == Terrain.AWAKE:
			_refill(isles[c.isle])
	for isle in isles:
		if isle.state == Terrain.AWAKE:
			if rng.randf() < 0.03 and crabs.values().filter(func(c): return c.isle == isle and not c is Beast).size() < _crabs(isle):
				_spawn_crab(isle)
			if rng.randf() < 0.03:
				_stock(isle)
			if rng.randf() < 0.005:
				_prowl(isle)
			if rng.randf() < 0.01:
				_sow(isle, 1)

func _refill(isle: Terrain) -> void:
	if things.values().filter(func(t): return t.type == "chest" and isle_of(t.position) == isle).size() < Catalog.CHESTS and rng.randf() < 0.003:
		_hide_chest(isle)
	# Lose Steine spült es nach. Ohne sie käme man nach dem Verlust der Spitzhacke nie mehr an eine neue
	if things.values().filter(func(t): return t.type == "p_stone" and isle_of(t.position) == isle).size() < 15 and rng.randf() < 0.1:
		var spot := isle.coast_at(rng.randf() * TAU, -rng.randf_range(3.0, 9.0))
		if things.values().all(func(t): return t.position.distance_to(spot) > (3.0 if t.def.kind in ["build", "ship"] else 1.2)):
			_spawn("p_stone", spot, rng.randf() * TAU)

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
		var h := height(p.x, p.z)
		if h > top:
			top = h
			best = Vector3(p.x, maxf(h + 0.1, water(p) - 1.2), p.z)
	_put(id, best)

## Wasser unter dem Kiel. Unter 0 sitzt das Boot auf.
func boat_room(p: Vector3, yaw: float) -> float:
	var room := 1e9
	for z in [-1.9, 0.0, 1.9]:
		var q := p + Vector3(0, 0, z).rotated(Vector3.UP, yaw)
		room = minf(room, Terrain.WATER - 0.2 - height(q.x, q.z))
	for s in ships.values():
		room = minf(room, ShipDeck.gap(s.position, s.rotation.y, p) - 1.6)
	var z := zones.near(p)   # ein Fischerboot hat in der Seemonster-Zone nichts verloren
	return room if z.is_empty() else minf(room, Zones.edge(z, p) - 4.0)

## Das Fischerboot bleibt an der Küste. Nur wenn der eigene Einmaster woanders liegt, darf es hinaus, um ihn zu holen.
func boat_free(p: Vector3, crew: int) -> bool:
	var s := crew_ship(crew)
	if s == null or s.data.stage < Catalog.SHIP.size() or Vector2(p.x, p.z).length() > Isles.EDGE:
		return false
	var isle := isle_of(p)
	return isle_of(s.position) != isle or isle.from_mid(s.position) > Catalog.BOAT_LIMIT + 30.0

## Wer rudert, meldet den Weg des Boots. Der Server prüft Platz und Tempo und gibt ihn weiter.
@rpc("any_peer", "call_local", "unreliable_ordered")
func srv_boat(pos: Vector3, yaw: float) -> void:
	var id := _acting()
	var b := boat_of(id) if id != 0 else null
	if b == null or b.data[0] != id or not pos.is_finite() or not is_finite(yaw):
		return
	pos.y = Catalog.BOAT_Y
	if id != 1 and (pos.distance_to(b.rest()) > 4.0 or (isle_of(pos).from_mid(pos) > maxf(Catalog.BOAT_LIMIT + 1.0, isle_of(pos).from_mid(b.position) + 0.1) and not boat_free(pos, stats[id].crew)) or boat_room(pos, yaw) < minf(boat_room(b.position, b.rotation.y), 0.0) - 0.3):
		return
	b.position = Vector3(pos.x, b.position.y, pos.z)
	b.level = pos.y
	b.rotation.y = yaw
	for r in roster:
		if r != 1 and r != id:
			cl_boat.rpc_id(r, b.id, pos, yaw)

@rpc("authority", "unreliable_ordered")
func cl_boat(tid: int, pos: Vector3, yaw: float) -> void:
	if boats.has(tid):
		boats[tid].net_pos = pos
		boats[tid].net_yaw = yaw

# --- Einmaster auf See --------------------------------------------------------------

## Höhe des Wassers an einem Ort, mit Seegang
func water(p: Vector3) -> float:
	return Terrain.WATER + Waves.at(p.x, p.z)

## Ist jemand mit dem Kopf unter Wasser? An Bord nur, wenn das Schiff untergeht
func under(p: Vector3) -> bool:
	return p.y < water(p) - 0.05 and (big == null or big.data.has("sinking") or not aboard(me) or not ShipDeck.gap(big.position, big.rotation.y, p) < 0.1)

## Das Schiff, auf dem jemand steht
func ship_of(id: int) -> Thing:
	for s in ships.values():
		if id in s.data.get("aboard", []):
			return s
	return null

func crew_ship(crew: int) -> Thing:
	var best: Thing = null
	for s in ships.values():   # zwei, wenn jemand seines in das Bündnis mitgebracht hat: das weiter gebaute zählt
		if s.crew == crew and (best == null or [s.data.stage, -s.id] > [best.data.stage, -best.id]):
			best = s
	return best

func aboard(id: int) -> bool:
	return ship_of(id) != null

func helmsman(s: Thing = null) -> int:
	if s == null:
		s = big
	return s.data.get("helm", 0) if s else 0

func _man(s: Thing, list: Array, helm: int) -> void:
	var d: Dictionary = s.data.duplicate(true)
	d.aboard = list
	d.helm = helm
	_set_data(s.id, d)

func _board(id: int, s: Thing) -> void:
	if aboard(id):
		return
	_leave_boat(id)
	var list: Array = s.data.get("aboard", []) + [id]
	var p: Player = players[id]
	p.deck = ShipDeck.BOARD
	if s.to_local(p.net_pos).x < 0.0:   # auf der Seite, von der man kommt
		p.deck.x = -p.deck.x
	p.deck.z += (list.size() - 1) * 0.8
	p.net_pos = s.to_global(p.deck)
	_one(id, "cl_deck", [p.deck, s.id])
	_man(s, list, helmsman(s))

@rpc("authority", "reliable")
func cl_deck(at_: Vector3, tid: int) -> void:
	if players.has(me):
		players[me].deck = at_
		players[me].velocity = Vector3.ZERO
		if ships.has(tid):   # Blick zum Bug
			players[me].rotation.y = ships[tid].rotation.y + PI
			players[me].ship_yaw = ships[tid].rotation.y

func _leave_ship(id: int) -> void:
	var s := ship_of(id)
	if s:
		_man(s, s.data.aboard.filter(func(e): return e != id), 0 if helmsman(s) == id else helmsman(s))
		if s.data.aboard.is_empty():
			_halt(s)

## Ohne jemanden an Bord bleibt das Schiff liegen
func _halt(s: Thing) -> void:
	_all("cl_halt", [s.id, s.net_pos, s.net_yaw])

## Von Bord gehen: neben das Schiff, möglichst zum Ufer hin
@rpc("any_peer", "call_local", "reliable")
func srv_ashore() -> void:
	var id := _acting()
	if id == 0 or not aboard(id):
		return
	var s := ship_of(id)
	_leave_ship(id)
	var best := Vector3.ZERO
	var top := -1e9
	for v in [Vector3(4.4, 0, 0), Vector3(-4.4, 0, 0), Vector3(4.4, 0, 6.0), Vector3(-4.4, 0, 6.0), Vector3(0, 0, 11.5), Vector3(0, 0, -11.5)]:
		var p: Vector3 = s.position + v.rotated(Vector3.UP, s.rotation.y)
		var h := height(p.x, p.z)
		if h > top:
			top = h
			best = Vector3(p.x, maxf(h + 0.1, water(p) - 1.2), p.z)
	_put(id, best)

@rpc("any_peer", "call_local", "reliable")
func srv_helm(take: bool) -> void:
	var id := _acting()
	if id == 0 or not aboard(id):
		return
	var s := ship_of(id)
	if take and s.data.get("boarding_hp",0.0)>0.0:
		_tell(id,"Besiege erst den Verteidiger an Deck.")
		return
	if take and players[id].deck.distance_to(ShipDeck.HELM) > 3.0:
		_tell(id, "Das Steuerrad steht hinten auf dem Achterdeck.")
	elif take and helmsman(s) == 0:
		_man(s, s.data.aboard, id)
	elif not take and helmsman(s) == id:
		_man(s, s.data.aboard, 0)   # das Schiff hält Kurs, siehe _drift
	elif take:
		_tell(id, "%s steht am Steuer." % roster[helmsman(s)].name)

func _set_ship(s: Thing, key: String, v: bool) -> void:
	var d: Dictionary = s.data.duplicate(true)
	d[key] = v
	_set_data(s.id, d)

## Anker werfen oder einholen, vorn am Bug
@rpc("any_peer", "call_local", "reliable")
func srv_anchor() -> void:
	var id := _acting()
	var s := ship_of(id) if id != 0 else null
	if s == null or players[id].deck.distance_to(ShipDeck.ANCHOR) > 2.5:
		return
	var down: bool = not s.data.get("anchor", false)
	_set_ship(s, "anchor", down)
	_all("cl_sound", ["splash" if down else "build", s.to_global(ShipDeck.ANCHOR)])
	for o in s.data.aboard:
		_tell(o, "%s hat den Anker %s." % [roster[id].name, "geworfen" if down else "eingeholt"], Color(0.7, 0.9, 1))

## Segel einholen oder setzen, oben im Ausguck
@rpc("any_peer", "call_local", "reliable")
func srv_sails() -> void:
	var id := _acting()
	var s := ship_of(id) if id != 0 else null
	if s == null or players[id].deck.y < 11.5:
		return
	var up: bool = not s.data.get("sails", true)
	_set_ship(s, "sails", up)
	_all("cl_sound", ["rustle", s.to_global(ShipDeck.NEST)])
	for o in s.data.aboard:
		_tell(o, "%s hat die Segel %s." % [roster[id].name, "gesetzt" if up else "eingeholt"], Color(0.7, 0.9, 1))

## Wie schnell das Schiff höchstens fährt: mit Anker gar nicht, ohne Segel treibt es nur, voll Wasser schleicht es
func ship_limit(s: Thing) -> float:
	return 0.0 if s.data.get("anchor", false) or s.data.has("sinking") or zones.gripped(s) else (Catalog.SHIP_SPEED if s.data.get("sails", true) else 1.5) * (1.0 - 0.85 * s.data.get("water", 0.0))

var drift_t := 0.0

## Lässt der Steuermann das Rad los, hält das Schiff Kurs und Fahrt, bis jemand bremst oder es aufläuft
func _drift(dt: float) -> void:
	drift_t -= dt
	for s in ships.values():
		if helmsman(s) != 0 or s.net_speed == 0.0 or s.data.get("aboard", []).is_empty():
			continue
		var top := ship_limit(s)
		s.net_speed = move_toward(s.net_speed, clampf(s.net_speed, -top, top), dt * (4.0 if top == 0.0 else 1.5))
		s.net_turn = move_toward(s.net_turn, 0.0, dt * 2.0)
		var to: Vector3 = s.net_pos + Vector3(sin(s.net_yaw), 0, cos(s.net_yaw)) * s.net_speed * dt
		if zones.hold(s, s.net_pos, to) != to:   # an der roten Linie wartet das Schiff auf eine Antwort
			_halt(s)
			for o in s.data.aboard:
				_tell(o, "Vor der Seemonster-Zone hält das Schiff an.")
			continue
		var room := ship_room(to, s.net_yaw, s)
		var ground := room < 0.0 and room < ship_room(s.net_pos, s.net_yaw, s)
		if ground or s.net_speed == 0.0 or Vector2(to.x, to.z).length() > Isles.EDGE:
			if s.net_speed != 0.0:
				for o in s.data.aboard:
					_tell(o, "Das Schiff ist auf flachem Grund stehen geblieben." if ground else "Hier endet eure Seekarte.")
			_halt(s)
			continue
		s.net_pos = to
		s.heard_at = Time.get_ticks_msec()
		if drift_t <= 0.0:
			for r in roster:
				if r != 1:
					cl_ship.rpc_id(r, s.id, to, s.net_yaw, s.net_speed, s.net_turn)
	if drift_t <= 0.0:
		drift_t = 0.1

## Wasser unter dem Kiel des Einmasters. Unter 0 sitzt er auf.
func ship_room(p: Vector3, yaw: float, me_: Thing = null) -> float:
	var room := 1e9
	for v in [Vector3(0, 0, -7.6), Vector3(0, 0, 0), Vector3(0, 0, 8.4), Vector3(2.4, 0, 4.5), Vector3(-2.4, 0, 4.5), Vector3(2.2, 0, -4.0), Vector3(-2.2, 0, -4.0)]:
		var q: Vector3 = p + v.rotated(Vector3.UP, yaw)
		room = minf(room, Terrain.WATER - ShipDeck.DRAUGHT - 0.1 - height(q.x, q.z))
	for b in boats.values():
		room = minf(room, ShipDeck.gap(p, yaw, b.position) - 1.2)
	if me_ == null:
		me_ = big
	for s in ships.values():
		if s != me_:
			for z in [-9.0, -3.0, 3.0, 9.0]:
				room = minf(room, ShipDeck.gap(s.position, s.rotation.y, p + Vector3(0, 0, z).rotated(Vector3.UP, yaw)) - 3.6)
	for r in battle.raiders.values():
		if r.sinking <= 0.0:
			for z in [-9.0, 0.0, 9.0]:
				room = minf(room, ShipDeck.gap(r.net_pos, r.net_yaw, p + Vector3(0, 0, z).rotated(Vector3.UP, yaw)) - 3.4)
	return room

## Wer steuert, meldet den Weg des Schiffs. Der Server prüft Platz und Tempo und gibt ihn weiter.
@rpc("any_peer", "call_local", "unreliable_ordered")
func srv_ship(pos: Vector3, yaw: float, speed: float, turn: float) -> void:
	var id := _acting()
	var s := ship_of(id) if id != 0 else null
	if s == null or helmsman(s) != id or not pos.is_finite() or not is_finite(yaw) or not is_finite(speed) or not is_finite(turn):
		return
	if id != 1:
		pos.y = clampf(pos.y, -1.7, -0.8)
		var since := minf((Time.get_ticks_msec() - s.heard_at) / 1000.0, 5.0)   # nach einem Aussetzer kommt der Weg in einem Stück
		if (s.data.get("anchor", false) and pos.distance_to(s.net_pos) > 6.0) or pos.distance_to(s.net_pos) > 4.0 + since * (Catalog.SHIP_SPEED + 2.0) or Vector2(pos.x, pos.z).length() > Isles.EDGE + 5.0 \
				or zones.hold(s, s.net_pos + (s.net_pos - pos).normalized() * 3.0, pos).distance_to(pos) > 4.0 \
				or ship_room(pos, yaw, s) < minf(ship_room(s.net_pos, s.net_yaw, s), 0.0) - 0.4:
			cl_halt.rpc_id(id, s.id, s.net_pos, s.net_yaw)
			return
	s.heard_at = Time.get_ticks_msec()
	speed = clampf(speed, -4.0, Catalog.SHIP_SPEED + 1.0)
	turn = clampf(turn, -1.0, 1.0)
	_sail_to(s, pos, yaw, speed, turn)
	for r in roster:
		if r != 1 and r != id:
			cl_ship.rpc_id(r, s.id, pos, yaw, speed, turn)

func _sail_to(s: Thing, pos: Vector3, yaw: float, speed: float, turn: float) -> void:
	s.net_pos = pos
	s.net_yaw = yaw
	s.net_speed = speed
	s.net_turn = turn
	s.heard = 0.0

@rpc("authority", "unreliable_ordered")
func cl_ship(tid: int, pos: Vector3, yaw: float, speed: float, turn: float) -> void:
	if ships.has(tid):
		_sail_to(ships[tid], pos, yaw, speed, turn)

## Das Schiff liegt still, auch bei dem, der gerade noch gesteuert hat
@rpc("authority", "reliable")
func cl_halt(tid: int, pos: Vector3, yaw: float) -> void:
	if ships.has(tid):
		_sail_to(ships[tid], pos, yaw, 0.0, 0.0)
		ships[tid].position = pos
		ships[tid].level = pos.y
		ships[tid].rotation.y = yaw

func _hide_chest(isle: Terrain) -> void:
	for tries in 60:
		var q := isle.mid + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 74.0
		var at := isle.at(q.x, q.y)
		var free := at.y > 1.0 and isle.pits.at(q.x - isle.mid.x, q.y - isle.mid.y) == 0.0 and absf(isle.height(q.x + 1, q.y) - at.y) < 0.6 and absf(isle.height(q.x, q.y + 1) - at.y) < 0.6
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
				var ship_ := crew_ship(s.crew)
				if ship_ and ship_.data.stage >= Catalog.SHIP.size() and ship_.position.distance_to(players[id].net_pos) > 150.0:
					var isle := isle_of(ship_.position)
					_tell(id, "Euer Schiff liegt noch %s. Die Seekarte (M) zeigt es, mit dem Fischerboot kommt ihr hin." % ("bei „%s“" % isle_name(isle) if isle.from_mid(ship_.position) < Isles.DOZE else "auf See"), Color(1, 0.75, 0.5))
			continue
		# All active administrators are protected. Keep normal vitals unchanged.
		if _animal_invulnerable(id):
			var kind:=_animal_kind(id)
			if AdminAnimals.sea(kind):
				var at:Vector3=players[id].net_pos
				var safe:=AdminAnimals.sea_position(self,kind,at)
				if not safe.is_finite():
					_set_animal_form(id,"")
					_land_admin(id)
				elif absf(safe.y-at.y)>.15:_put(id,safe)
			continue
		# Luft reicht beim Tauchen für 35 Sekunden
		if players[id].net_pos.y + Player.EYE < water(players[id].net_pos) - 0.05:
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
	if _animal_invulnerable(id):return
	poker.leave(id)
	if stats[id].get("admin_mode",false):_set_admin(id,false)
	_leave_boat(id)
	_leave_ship(id)
	stats[id].hp = 0.0
	stats[id].alive = false
	stats[id].respawn = 8.0
	_say_crew(stats[id].crew, "%s %s." % [roster[id].name, how], Color(1, 0.5, 0.4))

func hurt_player(id: int, dmg: float, from: Vector3, how := "wurde von einer Krabbe besiegt") -> void:
	if _animal_invulnerable(id):return
	if players.has(id) and (neutral_at(players[id].net_pos) or neutral_at(from)):
		return
	var s: Dictionary = stats.get(id, {})
	if s.is_empty() or not s.alive:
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
		if t.type=="ship":
			var boxes:Array=t.data.get("boxes",[])
			var changed:=false
			for b in boxes:
				if Crate.kind(b)==Crate.STOVE:
					changed=Crate.stove_tick(b,dt) or changed
			if changed:
				battle._change(t,{"boxes":boxes})
				_all("cl_sound",["done",t.position])
			continue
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
	if not is_server or p == null or not pos.is_finite() or not is_finite(yaw) or not is_finite(pitch):
		return
	if poker.seated(p.peer):
		var seat:Array=poker.seats[p.peer]
		p.net_pos=poker.seat_at(seat[0],seat[1])
		p.net_yaw=poker.face(seat[0],seat[1])
		return
	if aboard(p.peer):
		if flags & 1:   # an Deck zählt der Ort im Schiff
			p.deck = pos.clamp(Vector3(-3.4, 0, -10.4), Vector3(3.4, 16, 10.4))
		p.net_pos = ship_of(p.peer).to_global(p.deck)
	elif not flags & 1:
		var kind:=_animal_kind(p.peer)
		if AdminAnimals.sea(kind):
			var at:=AdminAnimals.sea_position(self,kind,pos.clamp(Vector3(-3300,-20,-3300),Vector3(3300,0,3300)))
			if not at.is_finite():
				_put(p.peer,p.net_pos)
				return
			# The client predicts these same boundaries. Also reject a path across
			# dry ground even if a forged endpoint is in water on the other side.
			var jump:=p.net_pos.distance_to(at)
			if jump>6.0:
				_put(p.peer,p.net_pos)
				return
			for i in range(1,ceili(jump)+1):
				if not AdminAnimals.sea_position(self,kind,p.net_pos.lerp(at,float(i)/maxf(1.0,ceilf(jump)))).is_finite():
					_put(p.peer,p.net_pos)
					return
			if pos.distance_to(at)>.2:_put(p.peer,at)
			pos=at
		elif kind=="snake" and height(pos.x,pos.z)<-.2:
			_put(p.peer,p.net_pos)
			return
		p.net_pos = pos.clamp(Vector3(-3300, -20, -3300), Vector3(3300, 180 if stats[p.peer].get("admin_flight",false) and can_edit_harbor(p.peer) else 60, 3300))
	p.net_yaw = yaw
	p.net_pitch = pitch
	p.sel = sel if Inv.selectable(sel) else 0
	p.flags = flags

func _send_state() -> void:
	var pl := []
	for id in players:
		var p: Player = players[id]
		var s: Dictionary = stats.get(id, {})
		if not s.is_empty():
			pl.append([id, p.deck if aboard(id) else p.net_pos, p.net_yaw, p.net_pitch, int(aboard(id)) | (2 if _held(id, p.sel) == "harpoon" else 0) | (4 if s.get("admin_flight",false) and can_edit_harbor(id) else 0) | (8 if s.get("admin_parrot",false) and can_edit_harbor(id) else 0), s.hp if s.alive else -maxf(s.respawn, 0.1), s.hunger, s.thirst, s.air, _animal_kind(id), s.inv.has_backpack()])
	for id in roster:
		if id != 1:
			cl_state.rpc_id(id, pl, _creatures(players[id].net_pos))
	cl_state(pl, PackedByteArray())

## Krabben und Fische im Umkreis eines Spielers
func _creatures(near: Vector3) -> PackedByteArray:
	var list := []
	for all in [crabs, fishes]:
		for c in all.values():
			if absf(c.position.x - near.x) < 170.0 and absf(c.position.z - near.z) < 170.0:
				list.append(c)
	var buf := PackedByteArray()
	buf.resize(list.size() * 15)
	var o := 0
	for c in list:
		buf.encode_u16(o, c.id)
		buf.encode_s32(o + 2, int(c.position.x * 100))
		buf.encode_s16(o + 6, int(c.position.y * 100))
		buf.encode_s32(o + 8, int(c.position.z * 100))
		buf.encode_u8(o + 12, int(fposmod(c.rotation.y, TAU) / TAU * 255))
		buf.encode_u8(o + 13, Fish.KINDS.find(c.kind) + 1 if c is Fish else (Beast.KINDS.find(c.kind) + 10 if c is Beast else 0))
		buf.encode_u8(o + 14, clampi(roundi(c.hp), 0, 255) if c is NightSkeleton else clampi(roundi(255.0*c.hp/c.max_hp()),0,255))
		o += 15
	return buf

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
		if e.size()>10 and e[0]!=me and visual:Figure.set_backpack(p.model,p.figure,bool(e[10]))
		if not is_server and e[0] != me:
			if e[4] & 1:
				p.deck = e[1]
			else:
				p.net_pos = e[1]
			p.net_yaw = e[2]
			p.net_pitch = e[3]
			p.flags = e[4]
			p.set_animal_form(str(e[9]) if e.size()>9 else ("parrot" if e[4]&8 else ""),bool(e[4]&4))
	if is_server or terrain == null:
		return
	var seen := {}
	for o in range(0, buf.size() - 14, 15):
		var id := buf.decode_u16(o)
		if dead_crabs.has(id):
			continue
		seen[id] = true
		var pos := Vector3(buf.decode_s32(o + 2), buf.decode_s16(o + 6), buf.decode_s32(o + 8)) / 100.0
		var k := buf.decode_u8(o + 13)
		var all := fishes if k > 0 and k < 10 else crabs   # ab 10 Schlange und Krokodil
		if not all.has(id):
			if k >= 10:
				_make_beast(id, Beast.KINDS[mini(k - 10, Beast.KINDS.size() - 1)], pos)
			elif k > 0:
				_make_fish(id, Fish.KINDS[k - 1], pos)
			else:
				_make_crab(id, pos)
		all[id].net_pos = pos
		all[id].net_yaw = buf.decode_u8(o + 12) / 255.0 * TAU
		if all[id] is NightSkeleton:
			all[id].hp = float(buf.decode_u8(o + 14))
		else:
			all[id].hp=all[id].max_hp()*float(buf.decode_u8(o+14))/255.0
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
	f.store_string(JSON.stringify({"version": Net.version, "name": Net.server_name, "phase": state_name(), "laeuft": not names.is_empty(),
		"tag": day(), "abschnitt": best_stage(), "buendnisse": crews.values().map(func(c): return c.name), "abschnitte": Catalog.SHIP.size(), "spieler": names, "max": Net.max_players, "zeit": int(Time.get_unix_time_from_system())}))
	f.close()
	DirAccess.rename_absolute(tmp, Net.status_file)

# --- Wünsche der Spieler -----------------------------------------------------------

## Only a player standing at the front of a real, loaded counter can trade.
func tavern_near(pos:Vector3)->bool:
	if not neutral_at(pos):return false
	for counter in bar_counters.values():
		if not is_instance_valid(counter):continue
		var q:Vector3=counter.to_local(pos)
		if absf(q.x)<2.25 and q.z>.44 and q.z<2.05 and absf(q.y)<1.25:return true
	return false

@rpc("any_peer","call_local","reliable")
func srv_tavern_buy(item:String)->void:
	var id:=_acting()
	if id==0 or not PiratesHarbor.DRINKS.has(item) or aboard(id) or boat_of(id) or not tavern_near(players[id].net_pos) or _animal_kind(id)!="":return
	var s:Dictionary=stats[id]
	if s.get("admin_mode",false):return
	var price:int=PiratesHarbor.DRINKS[item][0]
	if s.inv.count("gold")<price:
		_tell(id,"Dafür fehlt dir Gold.")
		return
	var next:=Inv.new()
	next.slots=s.inv.slots.duplicate(true)
	next.gold=s.inv.gold
	next.take("gold",price)
	if next.add(item,1)!=0:
		_tell(id,"Dein Rucksack ist voll.")
		return
	s.inv.slots=next.slots
	s.inv.gold=next.gold
	_send_inv(id)
	_one(id,"cl_got",[item,1])
	_tell(id,"Martha: Zum Wohl!")

func _sender() -> int:
	var s := multiplayer.get_remote_sender_id()
	return s if s != 0 else 1

## Nummer des Absenders, wenn er gerade handeln darf, sonst 0
func _acting() -> int:
	var id := _sender()
	return id if is_server and stats.has(id) and stats[id].alive and not poker.seated(id) else 0

func _send_inv(id: int) -> void:
	var s: Dictionary = stats[id]
	for e in s.inv.spill:
		_drop(id, e[0], e[1])
	s.inv.spill.clear()
	_one(id, "cl_inv", [s.inv.slots.duplicate(true), s.loaded, s.inv.gold])

@rpc("authority", "reliable")
func cl_inv(list: Array, has_shot: bool, wallet: int) -> void:
	bag.slots = list
	bag.gold = wallet
	loaded = has_shot
	inv_changed.emit()

## Funds found in the world belong to the entire current crew. Poker winnings,
## bar purchases and saved personal balances never go through this path.
func _share_gold(crew: int, n: int, finder := 0) -> void:
	if not is_server or n <= 0:
		return
	var members := _members(crew) if crew > 0 else {}
	if members.is_empty() and stats.has(finder):
		members[stats[finder].pid] = true
	if members.is_empty():
		push_warning("Goldfund ohne Bündnis: %d" % n)
		return
	var ids := members.keys()
	ids.sort()
	var base := n / ids.size()
	var remainder := n % ids.size()
	var cursor := int(crews.get(crew, {}).get("gold_remainder", 0)) % ids.size()
	var live := {}
	for id in stats:
		live[stats[id].pid] = id
	for i in ids.size():
		var pid = ids[i]
		var share := base + int(posmod(i - cursor, ids.size()) < remainder)
		if share <= 0:
			continue
		if live.has(pid):
			var id: int = live[pid]
			stats[id].inv.add("gold", share)
			stats[id].gold += share
			_send_inv(id)
			_one(id, "cl_got", ["gold", share])
		elif known.has(pid):
			known[pid].wallet = int(known[pid].get("wallet", 0)) + share
			known[pid].gold = int(known[pid].get("gold", 0)) + share
	if crews.has(crew):
		crews[crew].gold_remainder = (cursor + remainder) % ids.size()
	if ids.size() > 1:
		_say_crew(crew, "%d Gold auf %d Bündnismitglieder verteilt." % [n, ids.size()], Color(1,.85,.45))

## Legacy or orphaned coin stacks are rewards, never carried in the hand.
func _take_found_gold(id: int, slots: Array, op: String, i: int) -> bool:
	if op not in ["swap", "out"] or i < 0 or i >= slots.size() or slots[i] == null or slots[i][0] != "gold":
		return false
	var n := int(slots[i][1])
	slots[i] = null
	_share_gold(stats[id].crew, n, id)
	return true

func _give(id: int, item: String, n: int) -> void:
	if item == "gold":
		_share_gold(stats[id].crew, n, id)
		return
	var over: int = stats[id].inv.add(item, n)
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
		Sfx.effort()

## Fallengelassenes darf nicht in einem Felsen, Baum oder Fass verschwinden: sucht rund um from einen freien Platz
func _free(from: Vector3, to: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = 0.25
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.collision_mask = Catalog.L_PROP
	for i in 24:
		var way := (to - from).rotated(Vector3.UP, (i + 1) / 2 * (0.45 if i % 2 else -0.45)) * (1.0 if i < 14 else 0.6)
		var p := from + way
		var wall := PhysicsRayQueryParameters3D.create(from, p, Catalog.SOLID)
		wall.hit_from_inside = false
		if i > 0 and not space.intersect_ray(wall).is_empty():
			continue
		q.transform.origin = Vector3(p.x, _surface(p) + 0.35, p.z)
		if isle_of(p).inside_mine(p) or space.intersect_shape(q, 1).is_empty():
			return p
	return to

## An Bord bliebe nichts liegen, das Schiff fährt weiter: dort kommt alles in die Vorratskiste. Liefert, was nicht hineinpasst.
func _stow(id: int, item: String, n: int) -> int:
	var s := ship_of(id)
	var store: Array = s.data.get("store", []).duplicate(true)
	store.resize(Battle.STORE)
	var rest:=n
	if Crate.food(item):
		var boxes:Array=s.data.get("boxes",[]).duplicate(true)
		for b in boxes:
			if Crate.kind(b)==Crate.BRINE:
				b[3].resize(Crate.BRINE_SLOTS)
				rest=Crate.put(b[3],item,rest)
		if rest<n:
			battle._change(s,{"boxes":boxes})
			_tell(id,"%s liegt jetzt im Salzlakefass." % Catalog.ITEMS[item].name)
		return rest
	rest=Crate.put(store,item,n)
	if rest < n:
		battle._change(s, {"store": store})
		_tell(id, "%s liegt jetzt in der Vorratskiste unter Deck." % Catalog.ITEMS[item].name)
	return rest

func _drop(id: int, item: String, n: int) -> void:
	if item == "gold":
		stats[id].inv.add("gold", n)
		return
	if aboard(id):
		n = _stow(id, item, n)
		if n == 0:
			return
	var p: Player = players[id]
	var a := p.net_yaw + rng.randf_range(-0.5, 0.5)
	var dir := Vector3(-sin(a), 0, -cos(a))
	# Nicht durch eine Wand werfen, und im Haus auf den Boden statt darunter
	var chest := p.net_pos + Vector3.UP
	var q := PhysicsRayQueryParameters3D.create(chest, chest + dir * 1.5, Catalog.SOLID)
	var b := boat_of(id)
	if b:
		q.exclude = [b.get_rid()]
	elif aboard(id):
		q.exclude = [ship_of(id).get_rid()]
	var wall := get_world_3d().direct_space_state.intersect_ray(q)
	var at := chest + dir * (1.3 if wall.is_empty() else maxf(chest.distance_to(wall.position) - 0.25, 0.0))
	at = _free(chest, at)
	at.y = maxf(_surface(at), Terrain.WATER - 1.2)   # im tiefen Wasser treibt es in Reichweite
	_spawn("p_" + item, at, rng.randf() * TAU, 0, n)

## Höhe der nächsten Fläche unter einem Punkt: Hausboden, Treppe oder Insel
func _surface(from: Vector3, without: Thing = null) -> float:
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 30.0, Catalog.L_STRUCT | (Catalog.L_PROP if isle_of(from).inside_mine(from) else Catalog.L_TERRAIN))
	if without:
		q.exclude = [without.get_rid()]
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	return h.position.y if not h.is_empty() else height(from.x, from.z)

## Fundstücke im Grundriss eines Hausbodens, deren Höhe über dem Boden zwischen lo und hi liegt
func _on_floor(f: Thing, lo: float, hi: float) -> Array:
	return things.values().filter(func(t):
		var d: Vector3 = (t.position - f.position).rotated(Vector3.UP, -f.rotation.y)
		return t.def.kind == "pickup" and absf(d.x) < 1.5 and absf(d.z) < 1.5 and d.y > lo and d.y < hi and Fit.holds(Fit.outline(f), Vector2(d.x, d.z)))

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
	if op in ["left","right","quick","equip","drop","dropall"]:
		if not inv.available(i):return
		if i == Inv.BACKPACK and inv.extra_occupied():
			_tell(id,"Leere zuerst die zehn Zusatzplätze des Rucksacks.")
			return
	match op:
		"left", "right":
			var item:=inv.item_at(Inv.HAND)
			if (Inv.gear_slot(i) or i == Inv.BACKPACK) and item!="" and not Inv.accepts(i,item):
				_tell(id,"Das passt nicht in diesen Ausrüstungsplatz.")
			else:
				inv.click(i,op=="right")
		"quick": inv.quick(i)
		"equip": inv.equip_quick(i)
		"craft", "craftall":
			if i < 0 or i >= Catalog.RECIPES.size():
				return
			var place: String = Catalog.RECIPES[i].get("at", "")
			if place != "" and not beside(id, place):
				_tell(id, "Das geht nur neben einem %s." % Catalog.THINGS[place].name)
				return
			var lack := inv.missing(i)
			var made := inv.craft(i, op == "craftall")
			if made > 0:
				_one(id, "cl_made", [Catalog.RECIPES[i].out])
				if Catalog.RECIPES[i].out == "map":
					treasure.ensure(id)
			elif lack.is_empty():
				_tell(id, "Dein Rucksack ist voll.")
			else:
				_tell(id, "Dir fehlt noch: %s." % Catalog.cost_text(lack))
		"close": inv.close()
		"drop", "dropall":
			if i >= 0 and i < Inv.SIZE and inv.slots[i] != null:
				var s = inv.slots[i]
				if Inv.stuck(s[0]):
					_tell(id, "%s wirst du nicht mehr los." % Catalog.ITEMS[s[0]].name)
					return
				var n: int = s[1] if op == "dropall" else 1
				if aboard(id):   # was nicht in die Vorratskiste passt, bleibt im Rucksack
					n -= _stow(id, s[0], n)
					if n == 0:
						_tell(id, "Die Vorratskiste ist voll. Über Bord wäre es verloren.")
						return
				else:
					_drop(id, s[0], n)
				inv.use_slot(i, n)
	_send_inv(id)

## Steht jemand neben so einem Ding?
func beside(id: int, type: String) -> bool:
	return players.has(id) and things.values().any(func(t): return t.type == type and t.position.distance_to(players[id].position if id == me else players[id].net_pos) < 4.5)

## Mit dem Spaten Erde aus dem Grasboden stechen
@rpc("any_peer", "call_local", "reliable")
func srv_dig(pos: Vector3, sel: int) -> void:
	var id := _acting()
	if id == 0 or not pos.is_finite() or stats[id].hit_t > 0.0 or _held(id, sel) != "shovel" or players[id].net_pos.distance_to(pos) > 5.0 or aboard(id):
		return
	if navy_at(pos) and not can_edit_harbor(id):return
	if (neutral_at(players[id].net_pos) or neutral_at(pos)) and not (can_edit_harbor(id) and neutral_at(players[id].net_pos) and neutral_at(pos)):
		_tell(id, "Im neutralen Hafen ist das nicht erlaubt.")
		return
	stats[id].hit_t = 0.45
	if treasure.dig(id, pos):
		return
	var why := no_dirt(pos)
	if why != "":
		_tell(id, why)
		return
	var isle := isle_of(pos)
	var q := Vector2(pos.x - isle.mid.x, pos.z - isle.mid.y)
	var before := isle.pits.at(q.x, q.y)
	var cut := isle.pits.stab(isle, q, rooted(pos))
	if cut.why != "":
		_tell(id, cut.why)
		return
	for t in things.values():   # Gras geht mit der Erde weg
		if t.type == "tuft" and Vector2(t.position.x - pos.x, t.position.z - pos.z).length() < 0.6:
			regrow.append([clock + t.def.regrow * rng.randf_range(0.9, 1.3), t.type, t.position, t.rotation.y])
			_all("cl_gone", [t.id, true])
	_carve(isle, cut)
	_give(id, "earth", 1)
	_all("cl_dug", [pos])
	treasure.discover_buried(id, isle, pos, before)

## Mit einer Erde ein Loch wieder ein Stück zuschütten
@rpc("any_peer", "call_local", "reliable")
func srv_fill(pos: Vector3, sel: int) -> void:
	var id := _acting()
	if id == 0 or not pos.is_finite() or stats[id].hit_t > 0.0 or _held(id, sel) != "earth" or players[id].net_pos.distance_to(pos) > 5.0 or aboard(id):
		return
	if navy_at(pos) and not can_edit_harbor(id):return
	if (neutral_at(players[id].net_pos) or neutral_at(pos)) and not (can_edit_harbor(id) and neutral_at(players[id].net_pos) and neutral_at(pos)):
		_tell(id, "Im neutralen Hafen ist das nicht erlaubt.")
		return
	stats[id].hit_t = 0.3
	var isle := isle_of(pos)
	if isle.state != Terrain.AWAKE or absf(pos.y - height(pos.x, pos.z)) > 1.5:
		return
	var heap := isle.pits.fill(Vector2(pos.x - isle.mid.x, pos.z - isle.mid.y), rooted(pos))
	if heap.why != "":
		_tell(id, heap.why)
		return
	stats[id].inv.use_slot(sel)
	_send_inv(id)
	_carve(isle, heap)
	_all("cl_dug", [pos])

## Was rund um einen Ort stehen bleibt und deshalb nicht untergraben wird, siehe Pits.gap
const FIRM := {"palm": 0.55, "bamboo": 0.5, "pile": 1.2, "ore_pile": 1.0, "spring": 2.3, "chest": 0.75, "treasure": 0.6, "fire": 0.9, "desk": 1.1, "furnace": 1.2, "box": 0.7, "brine_barrel":.7,
	"barrel": 0.6, "crate": 0.7, "anchor": 1.0, "bones": 1.2, "bones_tree": 1.1}

func rooted(p: Vector3) -> Array:
	var isle := isle_of(p)
	var out := []
	for t in things.values():
		var q: Vector3 = t.position
		if absf(q.x - p.x) > 12.0 or absf(q.z - p.z) > 12.0:
			continue
		var at_ := Vector2(q.x - isle.mid.x, q.z - isle.mid.y)
		if t.type == "h_floor" and q.y - isle.ground(q.x, q.z) < 2.2:
			out.append([at_, Vector2(1.5, 1.5), t.rotation.y, 0.8, "das Haus"])
		elif t.type == "ship":
			out.append([at_, Vector2(ShipDeck.HALF_WIDE, ShipDeck.HALF_LONG), t.rotation.y, 0.5, t.def.name])
		elif FIRM.has(t.type):
			out.append([at_, Vector2.ZERO, 0.0, FIRM[t.type], t.def.name])
	for c in crews.values():   # Landeplatz und Flagge
		for e in [c] + c.get("also", {}).values():
			if e.has("camp") and isle_of(e.camp) == isle:
				out.append([Vector2(e.camp.x - isle.mid.x, e.camp.z - isle.mid.y), Vector2.ZERO, 0.0, 4.2, "der Landeplatz"])
	return out + shaft(isle)

## Der Stollen samt Vorplatz, darüber und daneben wird nicht gegraben
static func shaft(isle: Terrain) -> Array:
	var out := []
	if not isle.mine.is_empty():
		var at_ := Vector2(isle.mine.at.x, isle.mine.at.z)
		for r in Mine.TUNNEL + [Rect2(-3.4, -2.6, 6.8, Mine.PAD + 3.6)]:
			out.append([at_ + r.get_center().rotated(-isle.mine.yaw), r.size / 2.0, isle.mine.yaw, 1.0, "der Stollen"])
	return out

func _carve(isle: Terrain, cut: Dictionary) -> void:
	_all("cl_pit", [isles.find(isle), cut.x, cut.z, cut.w, cut.depths])

## Der Boden hat sich verändert. Was darauf lag, liegt danach wieder auf ihm, und wer darin stand, auch
@rpc("authority", "reliable")
func cl_pit(nr: int, x: int, z: int, w: int, depths: PackedByteArray) -> void:
	var t := isles[nr]
	if t.state == Terrain.LOADING:
		t.late.append([x, z, w, depths])
	if t.state != Terrain.AWAKE:
		return
	var zone := Rect2(t.mid + Vector2(x, z) * Pits.D - Vector2.ONE * Terrain.HALF, Vector2(w, depths.size() / w) * Pits.D)
	var lying := func(p: Vector3) -> bool: return zone.has_point(Vector2(p.x, p.z)) and absf(p.y - t.height(p.x, p.z)) < 0.3
	var loose: Array = things.values().filter(func(o): return (o.def.kind == "pickup" or o.type == "tuft") and lying.call(o.rest()))
	var soon: Array = waiting.values().filter(func(d): return (d[1].begins_with("p_") or d[1] == "tuft") and lying.call(d[2]))
	var self_: Player = players.get(me)
	var before := t.height(self_.position.x, self_.position.z) if self_ else 0.0
	t.carve(x, z, w, depths)
	for o in loose:
		var y := t.height(o.position.x, o.position.z)
		if absf(y - o.level) > 0.01:
			_free_thing(o.id)
			_add([o.id, o.type, Vector3(o.position.x, y, o.position.z), o.rotation.y, o.hp, o.parent_id, o.data, o.crew])
	for d in soon:
		d[2].y = t.height(d[2].x, d[2].z)
	if self_ and not aboard(me) and isle_of(self_.position) == t:   # niemand steckt danach in der Erde
		var y := t.height(self_.position.x, self_.position.z)
		if y > before and self_.position.y < y and self_.position.y > before - 0.5:
			self_.position.y = y + 0.02

var _hint := [Vector3.INF, 0, "", ""]

## Was beim Spaten (oder mit Erde in der Hand) an diesem Ort steht. Rechnet nur neu, wenn sich etwas geändert haben kann
func dig_hint(p: Vector3, item: String) -> String:
	if _hint[3] == item and _hint[0].distance_to(p) < 0.05 and Time.get_ticks_msec() - _hint[1] < 250:
		return _hint[2]
	var isle := isle_of(p)
	var q := Vector2(p.x - isle.mid.x, p.z - isle.mid.y)
	var text := ""
	if isle.state == Terrain.AWAKE:
		if item == "earth":
			text = "Rechts klicken: Loch zuschütten" if isle.pits.at(q.x, q.y) > 0.03 and isle.pits.fill(q, rooted(p)).why == "" else ""
		else:
			text = no_dirt(p)
			if text == "":
				text = isle.pits.stab(isle, q, rooted(p)).why
			else:
				text = "Erde gibt es weiter oben, wo Gras wächst"
			if text == "":
				text = "Links klicken: Erde stechen (%.2f m tief)" % isle.pits.at(q.x, q.y)
	_hint = [p, Time.get_ticks_msec(), text, item]
	return text

## Eine Schatzkarte ansehen. Erst dann steht fest, wohin sie führt, falls das Bündnis nicht schon sucht
@rpc("any_peer", "call_local", "reliable")
func srv_map() -> void:
	var id := _acting()
	if id != 0 and stats[id].inv.count("map") > 0:
		treasure.ensure(id)

@rpc("authority", "reliable")
func cl_treasure(m: Dictionary) -> void:
	treasure.here = m
	treasure.arrived.emit()

## Leer, wenn man hier Erde stechen kann, sonst der Grund
func no_dirt(p: Vector3) -> String:
	if absf(p.y - height(p.x, p.z)) > 1.5 or isle_of(p).inside_mine(p) or isle_of(p).state != Terrain.AWAKE:
		return "Hier kannst du nicht graben."
	return "Hier ist nur Sand. Erde gibt es weiter oben, wo Gras wächst." if isle_of(p).ground(p.x, p.z) < Catalog.DIRT else ""

@rpc("authority", "unreliable")
func cl_dug(p: Vector3) -> void:
	fx.sound("grass", p)
	fx.puff(p + Vector3.UP * 0.1, Color(0.24, 0.15, 0.08), 14)

@rpc("authority", "reliable")
func cl_made(item: String) -> void:
	if visual:
		Sfx.play("craft", 0.05)
		message.emit("%s hergestellt%s" % [Catalog.ITEMS[item].name, ". Nimm ihn in die Hand und klicke eine Holzwand an" if item == "clay" else ""], Color(0.7, 1, 0.8))

func _reach(id: int, t: Thing) -> bool:
	return t != null and players[id].net_pos.distance_to(t.position) < (18.0 if t.type == "ship" else (8.5 if t.type=="abandoned_house" else 6.5))

func _held(id: int, sel: int) -> String:
	return stats[id].inv.item_at(sel) if Inv.selectable(sel) else ""

## Linke Maustaste auf etwas zum Ernten
@rpc("any_peer", "call_local", "reliable")
func srv_hit(tid: int, sel: int) -> void:
	var id := _acting()
	var t: Thing = things.get(tid)
	if id == 0 or not _reach(id, t) or stats[id].hit_t > 0.0 or not (t.def.kind in ["node", "build"] or t.type in PLACED + FLOTSAM):
		return
	if navy_at(t.position) and t.def.kind=="build" and not can_edit_harbor(id):return
	if neutral_at(players[id].net_pos) or neutral_at(t.position):
		_tell(id, "Im neutralen Hafen ist das nicht erlaubt.")
		return
	stats[id].hit_t = 0.3
	if t.def.kind != "node":
		_raid(id, Building.target(self, t) if t.def.kind == "build" else t, sel)
		return
	var pick := _held(id, sel) == "pick"
	match t.type:
		"abandoned_house":
			if not pick:
				_tell(id,"Zum Abreißen der Ruine brauchst du eine Spitzhacke.")
				return
			_give(id,"wood",3)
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
		"powder":   # fünf Schläge, erst der letzte löst es heraus
			if not pick:
				_tell(id, "Dafür brauchst du eine Spitzhacke.")
				return
			if t.hp <= 1.0:
				_give(id, "powder", Catalog.POWDER_ORE)
		"ore_pile":   # jeder dritte Schlag löst einen Brocken
			if not pick:
				_tell(id, "Dafür brauchst du eine Spitzhacke.")
				return
			if ceili(t.hp) % (6 / Catalog.ORE) == 1:
				_give(id, "ore", 1)
	if t.hp <= 1.0:
		if t.def.has("regrow"):
			regrow.append([clock + t.def.regrow * rng.randf_range(0.9, 1.3), t.type, t.position, t.rotation.y])
		var ruin_removed:=t.type=="abandoned_house"
		_all("cl_gone", [tid, true])
		if ruin_removed:save()
	else:
		_all("cl_hp", [tid, t.hp - 1.0])

## Auf etwas Gebautes einschlagen, ob eigen oder fremd, siehe TOUGH. Die Hälfte der Rohstoffe bleibt übrig.
func _raid(id: int, t: Thing, sel: int) -> void:
	var soft := "stone" if t.type in Catalog.STONES else ("clay" if t.def.has("clay") else ("wood" if t.def.kind == "build" else t.type))
	if soft in HARD and _held(id, sel) != "pick":
		_tell(id, "Dagegen hilft nur die Spitzhacke.")
		return
	if t.type == "boat" and not t.data.is_empty():
		_tell(id, "Es sitzt noch jemand im Boot.")
		return
	if foreign(t, stats[id].crew):
		_alarm(t.crew)
	var worn := _wear(t.id, soft, _held(id, sel))
	_all("cl_thud", [t.id, worn])
	if worn < 1.0:
		return
	raids.erase(t.id)
	if t.type in FLOTSAM:
		var list := Catalog.FLOTSAM.duplicate()
		var found := []
		for i in 2:
			var e: Array = list.pop_at(rng.randi() % list.size())
			found.append([e[0], rng.randi_range(e[1], e[2])])
		if rng.randf() < Catalog.FLOTSAM_POWDER:
			found.append(["powder", 1])
		if t.type == "crate" and rng.randf() < Catalog.RUM_CHANCE:
			found.append(["rum", 1])
		_all("cl_gone", [t.id, true])
		for e in found:
			if e[0] == "gold":
				_give(id, "gold", int(e[1]))
		_spill(found.filter(func(e): return e[0] != "gold"), t.position)
		_tell(id, "Darin war: %s." % ", ".join(found.map(func(e): return "%d %s" % [e[1], Catalog.ITEMS[e[0]].name])), Color(1, 0.85, 0.45))
		return
	var back := {}
	if t.def.kind == "build":
		back = _tear(t.id)
	else:
		if Crate.container(t.type):
			_spill(t.data, t.position)
		var item: String = Catalog.PLACE.find_key(t.type)
		back = _cost(item)
		for e in _pack_up(t):
			if e != item:   # was über dem Feuer hing
				_give(id, e, 1)
	_loot(id, back)
	if t.type=="crab_pot":_send_crab_pots()
	if t.type in ["spike_trap","crab_pot"]:save()

func _cost(item: String) -> Dictionary:
	for r in Catalog.RECIPES:
		if r.out == item:
			return r.need.duplicate()
	return {}

func _loot(id: int, back: Dictionary) -> void:
	for k in back.keys():
		back[k] /= 2
		if back[k] == 0:
			back.erase(k)
		else:
			_give(id, k, back[k])
	_tell(id, "Kaputt." if back.is_empty() else "Kaputt, übrig bleiben: %s." % Catalog.cost_text(back))

## Zählt einen Schlag und liefert, wie weit es schon kaputt ist, 1 heißt ganz
func _wear(key, soft: String, tool: String) -> float:
	var had: Array = raids.get(key, [0.0, clock])
	if clock - had[1] > HEAL:
		had = [0.0, clock]
	raids[key] = [had[0] + (1.0 if tool == "pick" else 0.334), clock]
	return minf(raids[key][0] / TOUGH[soft], 1.0) if raids[key][0] < TOUGH[soft] - 0.01 else 1.0

## Der Inhalt einer Kiste fällt ringsum zu Boden
func _spill(slots, pos: Vector3) -> void:
	if not slots is Array:
		return
	for s in slots:
		if s != null:
			var p := pos + Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(0.3, 1.1)
			p = _free(pos + Vector3.UP * 0.8, p + Vector3.UP * 0.8)
			_spawn("p_" + s[0], Vector3(p.x, maxf(_surface(p), Terrain.WATER - 1.2), p.z), rng.randf() * TAU, 0, float(s[1]))

@rpc("authority", "reliable")
func cl_thud(id: int, worn: float) -> void:
	_fetch(id)
	var t: Thing = things.get(id)
	if t:
		var stone := t.type in Catalog.STONES + Catalog.CLAYS + ["furnace"]
		t.punch()
		t.crack(worn)
		fx.sound("stone" if stone else ("rustle" if t.type == "hammock" else "hack"), t.position + Vector3.UP)
		fx.puff(t.position + Vector3.UP * (1.2 if t.def.kind == "build" else 0.5), Color(0.55, 0.52, 0.48) if stone else Color(0.5, 0.36, 0.2), 8)

# --- Holzkiste -----------------------------------------------------------------------

## Holzkiste füllen und leeren. nr: an Land die Nummer des Dings, unter Deck die der Kiste mit Minus davor
@rpc("any_peer", "call_local", "reliable")
func srv_box(nr: int, op: String, i: int) -> void:
	var id := _acting()
	if id == 0:
		return
	var inv: Inv = stats[id].inv
	var mine_: String = inv.item_at(Inv.HAND if op == "swap" else i) if op in ["swap", "in"] else ""
	if mine_ == "gold":
		_tell(id,"Gold bleibt in deinem persönlichen Goldkonto.")
		return
	if mine_ != "" and Inv.stuck(mine_):
		_tell(id, "%s wirst du nicht mehr los." % Catalog.ITEMS[mine_].name)
		return
	if nr > 0:
		var t: Thing = things.get(nr)
		if not _reach(id, t) or not Crate.container(t.type) or aboard(id):
			return
		var slots: Array = t.data.duplicate(true) if t.data is Array else []
		slots.resize(Crate.capacity(t.type))
		if not Crate.accepts(t.type,mine_):
			_tell(id,"Lebensmittel gehören ins Salzlakefass." if Crate.food(mine_) else "Ins Salzlakefass passen nur Lebensmittel.")
			return
		if _take_found_gold(id, slots, op, i) or Crate.move(inv, slots, op, i,t.type):
			_set_data(nr, slots)
			_send_inv(id)
		return
	var s := ship_of(id)
	var k := Crate.find(s, -nr) if s else -1
	if k < 0 or players[id].deck.distance_to(s.data.boxes[k][1]) > 2.6:
		return
	var boxes: Array = s.data.boxes.duplicate(true)
	var type:=Crate.kind(boxes[k])
	if boxes[k][1].y>3.0 and not Crate.cabin(players[id].deck):return
	boxes[k][3].resize(Crate.capacity(type))
	if type==Crate.STOVE:
		if not Crate.stove_move(inv,boxes[k][3],op,i):
			_tell(id,"Holz in das erste Fach, rohe Lebensmittel in das zweite Fach.")
			return
		# Changing the raw food restarts its cooking cycle.
		if boxes[k][3][1]!=s.data.boxes[k][3][1]:boxes[k][5]=0.0
		battle._change(s,{"boxes":boxes})
		_send_inv(id)
		return
	if not Crate.accepts(type,mine_):
		_tell(id,"Lebensmittel gehören ins Salzlakefass." if Crate.food(mine_) else "Ins Salzlakefass passen nur Lebensmittel.")
		return
	if _take_found_gold(id, boxes[k][3], op, i) or Crate.move(inv, boxes[k][3], op, i,type):
		battle._change(s, {"boxes": boxes})
		_send_inv(id)

## Holzkiste unter Deck abstellen
@rpc("any_peer", "call_local", "reliable")
func srv_box_down(pos: Vector3, yaw: float, sel: int) -> void:
	var id := _acting()
	var s := ship_of(id) if id != 0 else null
	if s == null or not pos.is_finite() or not is_finite(yaw):
		return
	var type:=_held(id,sel)
	var deck: Vector3 = players[id].deck
	if not Crate.can_place_on_deck(type,deck) or deck.distance_to(pos)>3.0:
		return
	if Crate.cabin(deck):
		var socket:=Crate.cabin_spot(pos,type)
		if pos.distance_to(socket)>.15 or deck.distance_to(socket)>3.0:return
		pos=socket
	else:
		pos.y = ShipDeck.HOLD
	yaw = 0.0 if type==Crate.STOVE else snappedf(yaw, PI / 2)
	var why := Crate.room(s, pos, yaw,type)
	if why != "":
		_tell(id, why)
		return
	stats[id].inv.use_slot(sel)
	_send_inv(id)
	var boxes: Array = s.data.get("boxes", []).duplicate(true)
	var nr := 1
	for b in boxes:
		nr = maxi(nr, b[0] + 1)
	var slots:=[]
	slots.resize(Crate.capacity(type))
	var entry:=[nr,pos,yaw,slots]
	if type in [Crate.BRINE,Crate.STOVE]:entry.append(type)
	if type==Crate.STOVE:entry.append(0.0)
	boxes.append(entry)
	battle._change(s, {"boxes": boxes})
	_all("cl_sound", ["build", s.to_global(pos)])

## Kiste unter Deck einpacken oder darauf einschlagen
@rpc("any_peer", "call_local", "reliable")
func srv_box_up(nr: int, smash: bool, sel: int) -> void:
	var id := _acting()
	var s := ship_of(id) if id != 0 else null
	var k := Crate.find(s, nr) if s else -1
	if k < 0 or players[id].deck.distance_to(s.data.boxes[k][1]) > 2.6 or (smash and stats[id].hit_t > 0.0):
		return
	var boxes: Array = s.data.boxes.duplicate(true)
	var pos: Vector3 = boxes[k][1]
	if pos.y>3.0 and not Crate.cabin(players[id].deck):return
	var type:=Crate.kind(boxes[k])
	if not smash:
		if not Crate.empty(boxes[k][3]):
			_tell(id, "Räum die Kiste zuerst aus.")
			return
		boxes.remove_at(k)
		battle._change(s, {"boxes": boxes})
		_give(id, type, 1)
		return
	stats[id].hit_t = 0.3
	var key := "%d/%d" % [s.id, nr]
	var worn := _wear(key, type, _held(id, sel))
	_all("cl_box_thud", [s.id, nr, worn])
	if worn < 1.0:
		return
	raids.erase(key)
	# Der Inhalt wandert in den Rucksack und in die Vorratskiste. Was nirgends passt, bleibt in der Kiste
	var store: Array = s.data.get("store", []).duplicate(true)
	store.resize(Battle.STORE)
	var left := false
	for i in boxes[k][3].size():
		var e = boxes[k][3][i]
		if e != null:
			if e[0] == "gold":
				_share_gold(stats[id].crew, int(e[1]), id)
				boxes[k][3][i] = null
				continue
			var rest: int = stats[id].inv.add(e[0],e[1])
			if Crate.food(e[0]):
				for j in boxes.size():
					if j!=k and Crate.kind(boxes[j])==Crate.BRINE:
						boxes[j][3].resize(Crate.BRINE_SLOTS)
						rest=Crate.put(boxes[j][3],e[0],rest)
			else:
				rest=Crate.put(store,e[0],rest)
			boxes[k][3][i] = [e[0], rest] if rest > 0 else null
			left = left or rest > 0
	if not left:
		boxes.remove_at(k)
	battle._change(s, {"boxes": boxes, "store": store})
	_send_inv(id)
	if left:
		_tell(id, "Rucksack und Vorratskiste sind voll, der Rest bleibt in der Kiste.")
	else:
		_all("cl_sound", ["break", s.to_global(pos)])
		_loot(id, _cost(type))

@rpc("authority", "reliable")
func cl_box_thud(ship_id: int, nr: int, worn: float) -> void:
	var s: Thing = things.get(ship_id)
	var k := Crate.find(s, nr) if s else -1
	if k < 0:
		return
	var p := s.to_global(s.data.boxes[k][1] + Vector3.UP * 0.4)
	fx.sound("hack", p)
	fx.puff(p, Color(0.5, 0.36, 0.2), 8)
	if s.inside:
		Thing.wear(s.inside.get_node_or_null("Box%d" % nr), worn)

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
	_spawn("p_coconut", at(p.x, p.z), rng.randf() * TAU)

@rpc("any_peer", "call_local", "reliable")
func srv_stab(cid: int, sel: int) -> void:
	var id := _acting()
	if id != 0 and neutral_at(players[id].net_pos):
		return
	if id != 0 and cid < 0:
		if stats[id].hit_t <= 0.0:
			var item := _held(id,sel)
			stats[id].hit_t = float(Catalog.WEAPON_STATS.get(item,{}).get("cooldown",.3))+.25
			battle.hurt_guard(id,cid,Catalog.weapon_damage(item,rng,Catalog.ITEMS.get(item,{}).get("dmg",5.0)) if item not in ["pistol","harpoon"] else 5.0,4.0)
		return
	var c: Node3D = crabs.get(cid, fishes.get(cid))
	if id == 0 or c == null or stats[id].hit_t > 0.0 or players[id].net_pos.distance_to(c.position) > 6.0:
		return
	var item := _held(id, sel)
	stats[id].hit_t = float(Catalog.WEAPON_STATS.get(item,{}).get("cooldown",.3))
	var dmg:float=Catalog.weapon_damage(item,rng,Catalog.ITEMS.get(item,{}).get("dmg",5.0)) if item not in ["pistol","harpoon"] else 5.0
	if c is Fish:
		_hurt_fish(id, c, dmg if item == "spear" else 0.0)   # Fische erwischt man nur mit dem Speer
	else:
		_hurt_crab(c, dmg, players[id].net_pos)

func _hurt_fish(id: int, f: Fish, dmg: float, harpoon := false) -> void:
	if f.kind == "shark" and not harpoon:
		_tell(id, "Haie tötet nur die Harpune. So vertreibst du ihn bloß.")
	elif dmg <= 0.0:
		_tell(id, "Dafür brauchst du einen Speer.")
	f.hurt(dmg, players[id].net_pos, harpoon)
	var dead := f.hp <= 0.0
	_all("cl_crab_hit", [f.id, f.position, dead])
	if dead and f.kind == "kraken":
		slain[-1 - isles.find(f.isle)] = clock
		_give(id, "ink", 1)
		_say_crew(stats[id].crew, "%s hat einen Kraken erlegt und Tinte gewonnen." % roster[id].name, Color(0.7, 1, 0.8))
	elif dead:
		_give(id, f.kind + "_raw", 1)
		if f.kind == "shark":
			slain[1000 + isles.find(f.isle)] = clock
			_say_crew(stats[id].crew, "%s hat einen Hai erlegt und ein Haifischsteak am Seil eingeholt." % roster[id].name, Color(0.7, 1, 0.8))
	elif f.kind == "shark" and harpoon:
		_tell(id, "Getroffen! Noch ein Treffer, dann ist er erlegt.", Color(0.7, 1, 0.8))
	elif f.kind == "shark" and f.tired > 100.0:
		_say_crew(stats[id].crew, "%s hat den Hai verjagt." % roster[id].name, Color(0.7, 1, 0.8))

func _hurt_crab(c: Crab, dmg: float, by: Vector3) -> void:
	if c.hp <= 0.0 or not crabs.has(c.id):
		return
	c.hurt(dmg, by)
	_all("cl_crab_hit", [c.id, c.position, c.hp <= 0.0])
	if c.hp <= 0.0 and c is Beast:
		if c.kind == "salt_giant":
			slain["salt_giant:%d" % isles.find(c.isle)] = clock
			if rng.randf()<Catalog.CRYSTAL_DROP_CHANCE:
				_spawn("p_crystal_sword",c.position+Vector3(.9,.2,0),c.rotation.y)
			for i in rng.randi_range(10, 16):
				_spawn("p_gold", at(c.position.x + rng.randf_range(-1.0, 1.0), c.position.z + rng.randf_range(-1.0, 1.0)) + Vector3.UP * .1, c.rotation.y)
			for item in ["ore", "powder"]:
				_spawn("p_" + item, c.position + Vector3(.65, .1, .5 if item == "ore" else -.5), c.rotation.y, 0, 3.0)
		elif c.kind == "skeleton":
			for i in rng.randi_range(2, 5):
				_spawn("p_gold", c.position + Vector3(rng.randf_range(-.5,.5), .1, rng.randf_range(-.5,.5)), c.rotation.y)
			_spawn("p_powder" if rng.randf() < .5 else "p_ore", c.position + Vector3(.65,.1,0), c.rotation.y)
		elif c.kind == "crocodile":
			slain[isles.find(c.isle)] = clock
		elif c.kind in ["goat","komodo","doberman"]:
			var key:String="dog" if c.kind=="doberman" else c.kind
			slain["%s:%d"%[key,isles.find(c.isle)]]=clock
			var loot:String="goat_raw" if c.kind=="goat" else ("leather" if c.kind=="komodo" else "")
			if loot!="":
				for i in (3 if c.kind=="goat" else 2):
					_spawn("p_"+loot,c.position+Vector3((i-1)*.35,.04,0),c.rotation.y)

	elif c.hp <= 0.0:
		_spawn("p_crab_raw", c.position, c.rotation.y)

@rpc("authority", "reliable")
func cl_crab_hit(cid: int, p: Vector3, dead: bool) -> void:
	var c: Node3D = crabs.get(cid, fishes.get(cid))
	fx.sound("splash" if c is Fish else "crack", p)
	fx.puff(p + Vector3.UP * 0.2, Color(0.35, 0.5, 0.62) if c is Crab and not c is Beast else Color(0.6, 0.12, 0.1), 8)
	if c:
		c.flash = 1.0
		if dead:
			c.hp=0.0
			dead_crabs[cid] = true
			crabs.erase(cid)
			fishes.erase(cid)
			if c is Beast or (c is Fish and c.kind in ["kraken", "shark"]):
				c.die()
			else:
				c.queue_free()

## Der eine Schuss der Pistole
@rpc("any_peer", "call_local", "reliable")
func srv_shot(sel: int, from: Vector3, to: Vector3, cid: int) -> void:
	var id := _acting()
	if id == 0 or _held(id, sel) != "pistol" or not stats[id].loaded or not from.is_finite() or not to.is_finite():
		return
	if neutral_at(players[id].net_pos) or neutral_at(to):
		_tell(id, "Im neutralen Hafen ist das nicht erlaubt.")
		return
	stats[id].loaded = false
	stats[id].shot_at = clock
	_send_inv(id)
	_all("cl_shot", [id, from, to])
	if cid < 0:
		var g: NavyGuard = battle.guards.get(cid)
		if g and from.distance_to(players[id].net_pos)<3.0 and to.distance_to(g.position+Vector3.UP)<2.0:
			battle.hurt_guard(id,cid,90.0,80.0)
		return
	var c: Node3D = crabs.get(cid, fishes.get(cid))
	if c and (c.position.distance_to(to) < 3.0 or (c is SaltGiant and (c.position + Vector3.UP * 1.6).distance_to(to) < 2.4)):
		if c is Fish:
			_hurt_fish(id, c, 200.0)
		else:
			_hurt_crab(c, 200.0, from)

## Schuss mit der Harpune. Der Pfeil braucht seine Zeit, erst dann zählt der Treffer. Munition kostet er nicht, er hängt am Seil
@rpc("any_peer", "call_local", "reliable")
func srv_harpoon(sel: int, from: Vector3, to: Vector3, cid: int) -> void:
	var id := _acting()
	if id == 0 or _held(id, sel) != "harpoon" or not from.is_finite() or not to.is_finite() or clock - stats[id].get("harpoon_at", -99.0) < Catalog.HARPOON_LOAD - 0.5 \
			or from.distance_to(players[id].net_pos) > 8.0 or from.distance_to(to) > Catalog.HARPOON_RANGE + 1.0:
		return
	if neutral_at(players[id].net_pos) or neutral_at(to):
		_tell(id, "Im neutralen Hafen ist das nicht erlaubt.")
		return
	stats[id].harpoon_at = clock
	var c: Node3D = crabs.get(cid, fishes.get(cid))
	if c == null or c.position.distance_to(to) > 4.0:
		cid = 0
	_all("cl_harpoon", [id, from, to, cid])
	if cid == 0:
		return
	await get_tree().create_timer(Bolt.flight(from, to), true, true).timeout
	c = crabs.get(cid, fishes.get(cid))
	if c == null or not stats.has(id):
		return
	if c is Fish:
		_hurt_fish(id, c, Catalog.HARPOON, true)
	else:
		_hurt_crab(c, Catalog.HARPOON, from)

@rpc("authority", "reliable")
func cl_harpoon(id: int, from: Vector3, to: Vector3, cid: int) -> void:
	fx.sound("harpoon", from)
	if not visual or not players.has(id):
		return
	var b := Bolt.new()
	b.by = players[id]
	b.from = b.by.muzzle()
	b.to = to
	b.prey = crabs.get(cid, fishes.get(cid))
	add_child(b)
	var level := water(to)
	if from.y > level and to.y < level:   # hier taucht der Pfeil ein
		var p := from.lerp(to, (from.y - level) / (from.y - to.y))
		fx.sound("splash", p)
		fx.puff(p, Color(0.85, 0.93, 0.96), 10)
	elif cid == 0 and from.distance_to(to) < Catalog.HARPOON_RANGE - 0.5:
		fx.puff(to, Color(0.6, 0.55, 0.45), 6)

## Eine Patrone in die leere Pistole laden. Die Wartezeit läuft beim Spieler, hier wird sie nur nachgeprüft
@rpc("any_peer", "call_local", "reliable")
func srv_load(sel: int) -> void:
	var id := _acting()
	if id == 0 or _held(id, sel) != "pistol" or stats[id].loaded or clock - stats[id].get("shot_at", -99.0) < Catalog.RELOAD - 0.5 or stats[id].inv.count("cartridge") < 1:
		return
	stats[id].inv.take("cartridge", 1)
	stats[id].loaded = true
	_send_inv(id)

@rpc("authority", "reliable")
func cl_drunk(duration:float=Catalog.DRUNK) -> void:
	var p:Player=players[me]
	if duration>=p.drunk:
		p.drunk=duration
		p.drunk_total=duration

@rpc("authority", "reliable")
func cl_shot(id: int, from: Vector3, to: Vector3) -> void:
	fx.sound("shot", from)
	if parrots:
		parrots.scare(from, 45.0)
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
	if item == "":
		return
	var s: Dictionary = stats[id]
	var d: Dictionary = Catalog.ITEMS[item]
	if d.get("salt", false):
		s.inv.slots[sel] = [d.leaves, 1]
		_send_inv(id)
		_tell(id, "Salzwasser ist nicht trinkbar. Du hast das Gefäß ausgegossen.")
		return
	if not d.has("food"):
		return
	if (d.food[0] == 0.0 or s.hunger > 99.0) and s.thirst > 99.0 and not d.has("drunk"):
		_tell(id, "Du bist satt.")
		return
	s.hunger = minf(100.0, s.hunger + d.food[0])
	s.thirst = minf(100.0, s.thirst + d.food[1])
	s.inv.use_slot(sel)
	if d.has("leaves"):
		s.inv.slots[sel] = [d.leaves, 1]
	_send_inv(id)
	if d.has("drunk"):
		_one(id, "cl_drunk", [float(d.drunk)])
	_all("cl_sound", ["eat" if d.food[0] > 10.0 else "drink", players[id].net_pos + Vector3.UP * 1.5])

## Füllt den leeren Eimer oder Krug in der Hand, sonst einen aus dem Rucksack
func _fill(id: int, sel: int, salty := false) -> bool:
	var inv: Inv = stats[id].inv
	var i := inv.empty_vessel(sel)
	if i >= 0:
		inv.slots[i] = [inv.item_at(i) + ("_salt" if salty else "_full"), 1]
		_send_inv(id)
	return i >= 0

## Wasser aus dem Meer schöpfen
@rpc("any_peer", "call_local", "reliable")
func srv_scoop(pos: Vector3, sel: int) -> void:
	var id := _acting()
	if id == 0 or not pos.is_finite() or aboard(id) or players[id].net_pos.distance_to(pos) > 8.0 \
			or absf(pos.y - water(pos)) > 0.6 or height(pos.x, pos.z) >= Terrain.WATER:
		return
	if _fill(id, sel, true):
		_all("cl_sound", ["splash", pos])

## Taste E
@rpc("any_peer", "call_local", "reliable")
func srv_use(tid: int, sel: int) -> void:
	var id := _acting()
	var t: Thing = things.get(tid)
	if id == 0 or _animal_kind(id)!="" or not _reach(id, t):
		return
	var s: Dictionary = stats[id]
	var item := _held(id, sel)
	match t.def.kind:
		"crab_pot":
			_collect_pot(id,t)
		"pickup":
			_all("cl_gone", [tid, false])
			_give(id, t.def.item, int(t.hp))
		"build":
			if t.def.has("door") and foreign(t, s.crew):
				_tell(id, "Abgeschlossen. Mit der Spitzhacke kommst du hinein.")
			elif t.def.has("door"):
				if t.data is Dictionary:
					var state:Dictionary=t.data.duplicate()
					state["open"]=not t.door_open()
					_set_data(tid,state)
				else:
					_set_data(tid,not t.door_open())
				_all("cl_sound", ["build", t.position])
		"spring":
			if not _fill(id, sel):
				s.thirst = minf(100.0, s.thirst + 25.0)
			_all("cl_sound", ["drink", t.position])
		"chest":
			if t.type == "admin_chest":
				var feet:Vector3=players[id].net_pos
				if feet.distance_to(t.position)>3.3:return
				var ray:=PhysicsRayQueryParameters3D.create(feet+Vector3.UP*1.35,t.position+Vector3.UP*.4,Catalog.SOLID)
				var obstruction:=get_world_3d().direct_space_state.intersect_ray(ray)
				if not obstruction.is_empty() and obstruction.collider!=t:return
				if t.data.get("opened",false):return
				var contents:Dictionary=t.data.get("contents",{}).duplicate()
				var gold_reward:=int(t.data.get("gold_reward",0))+int(contents.get("gold",0))
				contents.erase("gold")
				_set_data(tid,{"opened":true,"contents":{}})
				for k in contents:_give(id,k,int(contents[k]))
				if gold_reward>0:_give(id,"gold",gold_reward)
				_tell(id,"Schatztruhe geplündert.")
				return
			if t.type == "navy_chest":
				var feet: Vector3 = players[id].net_pos
				if feet.distance_to(t.position) > 3.3 or absf(feet.y-t.position.y) > 1.6:
					return
				var ray := PhysicsRayQueryParameters3D.create(feet + Vector3.UP*1.35, t.position + Vector3.UP*.4, Catalog.SOLID)
				var obstruction := get_world_3d().direct_space_state.intersect_ray(ray)
				if not obstruction.is_empty() and obstruction.collider != t:
					return
			if t.data == null:
				_set_data(tid, clock)
				_all("cl_sound", ["build", t.position])
				var loot := _hoard(s.inv) if t.type == "treasure" else _navy_loot() if t.type == "navy_chest" else _finds(s.inv)
				var found := []
				for l in loot:
					var n := rng.randi_range(l[1], l[2])
					_give(id, l[0], n)
					found.append("%d %s" % [n, Catalog.ITEMS[l[0]].name])
				if not s.inv.owns("finger") and rng.randf() < Catalog.FINGER_CHANCE and s.inv.add("finger", 1) == 0:   # bei vollem Rucksack wartet er in der nächsten Truhe
					_send_inv(id)
					_one(id, "cl_got", ["finger", 1])
					found.append(Catalog.ITEMS.finger.name)
				_tell(id, "In der Truhe: " + ", ".join(found), Color(1, 0.85, 0.45))
		"deco":   # jedes Skelett lässt sich einmal durchsuchen
			if t.def.has("lean") and t.data == null:
				_set_data(tid, true)
				_all("cl_sound", ["rustle", t.position])
				if rng.randf() < Catalog.BONES_SABER:
					_give(id, "saber", 1)
					_tell(id, "Das Skelett hält noch einen Säbel fest. Jetzt gehört er dir.", Color(1, 0.85, 0.45))
				else:
					var coins := rng.randi_range(3, 10)
					_give(id, "gold", coins)
					_tell(id, "Beim Skelett liegen nur %d Goldmünzen." % coins, Color(1, 0.85, 0.45))
		"boat":
			if boat_of(id) == null and t.data.size() < Catalog.SEATS.size():
				_set_data(tid, t.data + [id])
		"hammock":
			s.bed = tid
			_send_base(id)
			_all("cl_sound", ["rustle", t.position])
			_one(id, "cl_sleep", [])
		"fire":
			_use_fire(id, t, sel, item)
		"desk":
			_use_desk(id, t, item)
		"ship":
			_use_ship(id, t)

func _navy_loot() -> Array:
	var loot := [["gold", 8, 24], ["powder", 3, 8]]
	loot.append([["ball", 2, 5], ["rope", 3, 7], ["cartridge", 2, 4], ["rum", 1, 2]][rng.randi_range(0,3)])
	return loot

## Inhalt einer gewöhnlichen Schatztruhe: [Gegenstand, von, bis]
func _finds(inv: Inv) -> Array:
	var loot := Catalog.LOOT.duplicate()
	if rng.randf() < Catalog.EXTRA_CHANCE:
		loot.append(Catalog.LOOT_EXTRA[rng.randi() % Catalog.LOOT_EXTRA.size()])
	if rng.randf() < Catalog.POWDER_CHANCE:
		loot.append(Catalog.POWDER)
	if rng.randf() < Catalog.SPYGLASS_CHANCE and inv.count("spyglass") == 0:
		loot.append(["spyglass", 1, 1])
	if rng.randf() < Catalog.SABER_CHANCE and inv.count("saber") == 0:
		loot.append(["saber", 1, 1])
	if rng.randf() < Catalog.RUM_CHANCE:
		loot.append(["rum", 1, 1])
	return loot

## Inhalt der vergrabenen Truhe: dazu Säbel oder Fernglas, was noch fehlt, sonst mehr Gold
func _hoard(inv: Inv) -> Array:
	var loot := Catalog.HOARD.duplicate()
	var lack := ["saber", "spyglass"].filter(func(k): return not inv.owns(k))
	loot.append(["gold", 25, 40] if lack.is_empty() else [lack[rng.randi() % lack.size()], 1, 1])
	return loot

@rpc("authority", "reliable")
func cl_sleep() -> void:
	if visual:
		slept.emit()
	message.emit("Gut geschlafen! Hier wachst du ab jetzt wieder auf, wenn du stirbst.", Color(0.7, 1, 0.8))

## Auf dem Tisch liegt die Blaupause, ohne sie geht der Schiffsbau nicht
func _use_desk(id: int, t: Thing, held := "") -> void:
	if t.data != true:
		if stats[id].inv.count("blueprint") == 0:
			_tell(id, "Du hast keine Blaupause dabei.")
			return
		_set_data(t.id, true)
		_all("cl_sound", ["rustle", t.position])
		_say_crew(stats[id].crew, "%s hat die Blaupause ausgebreitet. Jetzt könnt ihr am Strand das Schiff bauen." % roster[id].name, Color(0.7, 1, 0.8))
		return
	var c:int=stats[id].crew
	var ship_:Thing=crew_ship(c)
	if held=="blueprint" and crews[c].get("megalodon_blueprint_unlocked",false):
		var why:=apply_voc_plan(id,t)
		if why!="":_tell(id,why)
		return
	var n := ship_stage(c)
	if n < Catalog.SHIP.size():
		var design:Dictionary=ship_.data if ship_ else {"variant":crews[c].get("ship_variant_plan",ShipVariant.START)}
		_tell(id, "Als Nächstes: %s (%s)" % [Catalog.SHIP[n].name, Catalog.cost_text(ShipVariant.cost(n,design))], Color(0.7, 0.9, 1))
	elif crews[c].get("megalodon_blueprint_unlocked",false) and ShipVariant.kind(ship_.data)!=ShipVariant.REWARD:
		_tell(id,"VOC-Blaupause freigeschaltet: Blaupause in die Hand nehmen und E am eigenen Tisch. Umbau: "+Catalog.cost_text(ShipVariant.UPGRADE_COST))

## Authorized crew-level reward. A deliberate interaction with the held
## blueprint upgrades only an empty, repaired ship close to its own table.
## The existing ship ID, cargo, cannons, cabin furnishings and save data survive.
func apply_voc_plan(id:int,t:Thing)->String:
	if not is_server or not stats.has(id) or not players.has(id):
		return "Nur im Spiel verfügbar."
	var c:int=stats[id].crew
	if not crews.has(c) or not crews[c].get("megalodon_blueprint_unlocked",false):
		return "Besiegt zuerst den Megalodon."
	if t==null or t.type!="desk" or t.data!=true or t.crew!=c or not _reach(id,t) or aboard(id) or boat_of(id)!=null:
		return "Nur am eigenen Bauplantisch an Land."
	var s:=crew_ship(c)
	if s==null:
		crews[c]["ship_variant_plan"]=ShipVariant.REWARD
		_share_crews()
		save()
		_tell(id,"VOC-Blaupause ausgewählt. Steckt den neuen Bauplatz mit der Blaupause am Strand ab.")
		return ""
	if ShipVariant.kind(s.data)==ShipVariant.REWARD:
		return "Ihr habt bereits einen VOC-Ostindienfahrer."
	if s.data.stage<Catalog.SHIP.size():
		return "Stellt zuerst die Pinnace fertig."
	if not s.data.get("aboard",[]).is_empty() or absf(s.net_speed)>.1 or s.data.has("sinking") or float(s.data.get("boarding_hp",0.0))>0.0:
		return "Das Schiff muss stillliegen, vollständig verlassen und außer Gefahr sein."
	if s.net_pos.distance_to(t.position)>120.0 or Waves.open(s.net_pos.x,s.net_pos.z)>0.0:
		return "Bringt das Schiff in ruhiges Küstenwasser nahe dem Bauplantisch."
	if Battle.hull(s)<Battle.HULL or not s.data.get("leaks",[]).is_empty() or float(s.data.get("water",0.0))>.01:
		return "Repariert und entwässert das Schiff zuerst."
	var inv:Inv=stats[id].inv
	if not inv.has_all(ShipVariant.UPGRADE_COST):
		return "Für den Umbau benötigt ihr "+Catalog.cost_text(ShipVariant.UPGRADE_COST)+"."
	for key in ShipVariant.UPGRADE_COST:
		inv.take(key,ShipVariant.UPGRADE_COST[key])
	var d:Dictionary=s.data.duplicate(true)
	d["variant"]=ShipVariant.REWARD
	crews[c]["ship_variant_plan"]=ShipVariant.REWARD
	_set_data(s.id,d)
	_send_inv(id)
	_share_crews()
	save()
	_say_crew(c,"Euer VOC-Ostindienfahrer ist fertig. Vorräte, Kanonen und Kajüte bleiben erhalten.",Color(1,.9,.5))
	return ""

func has_plan(crew := 0) -> bool:
	for t in things.values():
		if t.type == "desk" and t.data == true and not foreign(t, crew):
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

## Der Einmaster des eigenen Bündnisses
func ship() -> Thing:
	return crew_ship(crew_of(me))

func ship_stage(crew := 0) -> int:
	var s := crew_ship(crew if crew != 0 else crew_of(me))
	return s.data.stage if s and s.data is Dictionary else 0

## Liegeplatz am Ufer in der Richtung, in der der Spieler steht: Bug zum Meer
func ship_spot(p: Vector3) -> Dictionary:
	var isle := isle_of(p)
	var a := isle.angle_of(p)
	var d := isle.coast_at(a, 9.0)
	return {"pos": Vector3(d.x, Terrain.WATER + Catalog.SHIP_LAND, d.z), "yaw": PI / 2 - a, "parent": 0}

func check_place(type: String, pos: Vector3, yaw: float, parent: int, who: Vector3, crew := 0, fit := PackedVector2Array(), actor:=0) -> String:
	if type in ["spike_trap","crab_pot"] and (navy_at(pos) or navy_at(who) or neutral_at(pos) or neutral_at(who)):
		return "In geschützten Gebieten sind Fallen nicht erlaubt."
	if (navy_at(pos) or navy_at(who)) and not (navy_at(pos) and navy_at(who) and can_edit_harbor(actor)):
		return "Nur Administratoren dürfen Marineinseln umbauen."
	if (neutral_at(pos) or neutral_at(who)) and not (neutral_at(pos) and neutral_at(who) and can_edit_harbor(actor)):
		return "Im neutralen Hafen darf nicht gebaut werden."
	if things.has(parent) and foreign(things[parent], crew) and not can_edit_harbor(actor):
		return "Das gehört „%s“." % crews[things[parent].crew].name
	# Palisaden dürfen den Vorplatz einschließen. Ihre eigene Bodenprüfung
	# verlangt weiterhin festen, trockenen Boden an der Oberfläche.
	if type not in Palisade.TYPES and (isle_of(pos).inside_mine(pos) or isle_of(pos).at_mouth(pos.x, pos.z, 0.0 if type in PLACED else 1.5)):
		return "Der Eingang zum Stollen muss frei bleiben."
	if type=="crab_pot":
		if pos.distance_to(who)>6.0:return "Zu weit weg."
		var bottom:=height(pos.x,pos.z)
		var depth:=Terrain.WATER-bottom
		if depth<.65 or depth>2.8 or absf(pos.y-bottom)>.3:return "Krabbenfallen brauchen 0,65 bis 2,8 m tiefes Küstenwasser."
		for x in [-.42,.42]:
			for z in [-.28,.28]:
				var q:=pos+Vector3(x,0,z).rotated(Vector3.UP,yaw)
				if absf(height(q.x,q.z)-bottom)>.25:return "Der Meeresboden ist zu steil."
		for t:Thing in things.values():
			if t.type=="crab_pot" and Vector2(t.position.x-pos.x,t.position.z-pos.z).length()<1.25:return "Hier steht schon eine Krabbenfalle."
		var shape:=BoxShape3D.new()
		shape.size=Vector3(.9,.5,.66)
		var query:=PhysicsShapeQueryParameters3D.new()
		query.shape=shape
		query.transform=Transform3D(Basis(Vector3.UP,yaw),pos+Vector3.UP*.3)
		query.collision_mask=Catalog.L_PROP|Catalog.L_STRUCT
		if not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():return "Hier steht etwas im Weg."
		return ""
	if type=="spike_trap":
		if pos.distance_to(who)>6.0:return "Zu weit weg."
		var ground:=height(pos.x,pos.z)
		if absf(pos.y-ground)>.3 or ground<Terrain.WATER+.15:return "Nur auf trockenem Boden."
		for x in [-.8,.8]:
			for z in [-.72,.72]:
				var corner:=pos+Vector3(x,0,z).rotated(Vector3.UP,yaw)
				var h:=height(corner.x,corner.z)
				if h<Terrain.WATER+.15 or absf(h-ground)>.6:return "Der Boden ist zu steil oder nass."
		for t:Thing in traps.values():
			if Vector2(t.position.x-pos.x,t.position.z-pos.z).length()<2.1:return "Hier steht schon eine Falle."
		var shape:=BoxShape3D.new()
		shape.size=Vector3(1.8,1.1,1.65)
		var query:=PhysicsShapeQueryParameters3D.new()
		query.shape=shape
		query.transform=Transform3D(Basis(Vector3.UP,yaw),Vector3(pos.x,ground+.6,pos.z))
		query.collision_mask=Catalog.L_PROP|Catalog.L_STRUCT
		if not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():return "Hier steht etwas im Weg."
		return ""
	if type == "ship":
		if not has_plan(crew):
			return "Stellt zuerst einen Tisch auf und breitet die Blaupause darauf aus."
		if crew_ship(crew if crew != 0 else crew_of(me)):
			return "Ihr habt schon einen Einmaster."
		if pos.distance_to(who) > 30.0:
			return "Geh zum Strand, dort kannst du das Schiff bauen."
		for t in things.values():
			if t.def.kind in ["build", "fire", "desk", "furnace", "box", "spring", "ship"] and ShipDeck.gap(pos, yaw, t.position) < 2.0:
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
			if t.def.kind in ["node", "fire", "desk", "furnace", "box", "chest", "spring"] and not t.def.has("soft") and t.position.distance_to(pos) < (0.75 if Crate.container(type) and t.def.kind == "box" else 1.4):
				return "%s steht im Weg." % t.def.name
		return ""
	return Building.check(self, type, pos, yaw, parent, who, fit)

## Free placement is intentionally admin/solo-only, independent of crafting.
func test_build_why(type:String,pos:Vector3,yaw:float,who:Vector3,actor:int)->String:
	if not is_admin(actor):return "Testbau ist nur im Solospiel oder als Administrator verfügbar."
	if not TestBuild.has(type) or not pos.is_finite() or not is_finite(yaw):return "Ungültiges Bauteil."
	if aboard(actor) or boat_of(actor)!=null:return "Testbau nur an Land."
	if pos.distance_to(who)>10.0:return "Zu weit weg."
	if neutral_at(pos) or navy_at(pos) or neutral_at(who) or navy_at(who):return "Testbau außerhalb geschützter Inseln."
	if height(pos.x,pos.z)<Terrain.WATER-.5:return "Testbau nur an Land."
	if isle_of(pos).inside_mine(pos) or isle_of(pos).at_mouth(pos.x,pos.z,1.0):return "Stolleneingang freihalten."
	var count:=0
	for t:Thing in things.values():
		if t.def.kind!="test_build":continue
		count+=1
		if t.type==type and t.position.distance_to(pos)<.08 and absf(angle_difference(t.rotation.y,yaw))<.035:return "Dieses Bauteil steht bereits hier."
	for d in waiting.values():
		if TestBuild.has(d[1]):count+=1
	for island in isles:
		for d in island.stored:
			if TestBuild.has(d[1]):count+=1
	if count>=TestBuild.LIMIT:return "Testbau-Limit erreicht. Entferne Teile mit X."
	return ""

@rpc("any_peer","call_local","reliable")
func srv_test_build(type:String,pos:Vector3,yaw:float)->void:
	var id:=_acting()
	if id==0 or not players.has(id):return
	var why:=test_build_why(type,pos,yaw,players[id].net_pos,id)
	if why!="":
		_tell(id,why)
		return
	_spawn(type,pos,wrapf(yaw,-PI,PI),0,1.0,{},stats[id].crew)
	save()

@rpc("any_peer","call_local","reliable")
func srv_test_remove(tid:int)->void:
	var id:=_acting()
	var t:Thing=things.get(tid)
	if id==0 or not is_admin(id) or not players.has(id) or not is_instance_valid(t) or not TestBuild.has(t.type):return
	if t.position.distance_to(players[id].net_pos)>10.0:return
	_all("cl_gone",[tid,false])
	save()

@rpc("any_peer", "call_local", "reliable")
func srv_place(type: String, pos: Vector3, yaw: float, parent: int, sel: int, gap := Vector3.INF) -> void:   # gap: ein Punkt in der Lücke
	var id := _acting()
	if id == 0 or not pos.is_finite() or not is_finite(yaw) or not (type in Catalog.BUILD_BAR or type in Catalog.STONES + Catalog.CLAYS or type in PLACED + ["ship"]):
		return
	if type=="crab_pot":
		if aboard(id) or not crews.has(stats[id].crew):return
		parent=0
	if type=="spike_trap":
		if aboard(id) or boat_of(id)!=null or not crews.has(stats[id].crew):return
		parent=0
	var inv: Inv = stats[id].inv
	var why := ""
	var fit := PackedVector2Array()
	var cost := {}
	if type == "ship":
		var spot := ship_spot(players[id].net_pos)
		pos = spot.pos
		yaw = spot.yaw
		if _held(id, sel) != "blueprint":
			why = "Dafür brauchst du die Blaupause."
	elif type in PLACED and Catalog.PLACE.get(_held(id, sel), "") != type:
		why = "Das hast du nicht in der Hand."
	elif Catalog.THINGS[type].kind == "build":
		if gap.is_finite() and Fit.bends(type) == type:
			var r := Fit.again(things, type, pos, yaw, parent, gap)
			if r.is_empty():
				why = "Hier ist keine Lücke mehr."
			else:
				fit = r.fit
				if parent == 0:
					parent = r.on[0]
				if r.on.any(func(i): return foreign(things[i], stats[id].crew)):
					why = "Daneben steht ein fremdes Haus."
		elif Catalog.THINGS[type].slot == "stone" and things.has(parent) and Fit.fitted(things[parent]):
			fit = Building.layer(things[parent], yaw)
		cost = Fit.cost(type, fit)
		if why == "" and not inv.has_all(cost):
			why = "Dir fehlt %s." % Catalog.stuff(type)
	if why == "":
		why = check_place(type, pos, yaw, parent, players[id].net_pos, stats[id].crew, fit, id)
	if why != "":
		_tell(id, why)
		return
	var data = {"stage": 0, "have": {}, "aboard": [], "helm": 0, "variant": crews[stats[id].crew].get("ship_variant_plan",ShipVariant.START)} if type == "ship" else ([] if type in ["fire", "boat", "box", "brine_barrel"] else null)
	if Crate.container(type):
		data.resize(Crate.capacity(type))
	if type == "hammock":
		var h := Building.hang(self, pos, yaw)
		pos = h.pos
		yaw = h.yaw
		parent = 0
		data = h.data
	if not fit.is_empty():
		data = {"fit": fit}
	if type in Palisade.TYPES:
		pos.y=Palisade.ground(self,pos,yaw).y
		var faces:=Palisade.foundation(self,pos,yaw,type)
		if not faces.is_empty():data={"earth_fill":faces}
	if type=="crab_pot":
		pos.y=height(pos.x,pos.z)
		data={"laid":clock}
	if type=="spike_trap":pos.y=height(pos.x,pos.z)
	if type == "boat":
		pos.y = Catalog.BOAT_Y
	if type in PLACED:
		inv.use_slot(sel)
	elif type != "ship":
		for k in cost:
			inv.take(k, cost[k])
	_send_inv(id)
	# Gras und Fundstücke unter dem neuen Teil wegräumen
	for t in things.values():
		var flat := Vector2(t.position.x - pos.x, t.position.z - pos.z).length()
		if (t.def.has("soft") and flat < 2.0) or (type == "ship" and t.def.kind in ["node", "deco"] and ShipDeck.gap(pos, yaw, t.position) < 1.0):
			_all("cl_gone", [t.id, false])
	_spawn(type, pos, yaw, parent, 1.0, data, 0 if neutral_at(pos) else stats[id].crew)
	if type=="crab_pot":_send_crab_pots()
	if neutral_at(pos) or type in Palisade.TYPES or type in ["spike_trap","crab_pot"]:save()
	if type == "h_floor":
		_unearth()
	if type == "ship":
		_say_crew(stats[id].crew, "%s hat den Bauplatz für den Einmaster abgesteckt." % roster[id].name, Color(0.7, 1, 0.8))

@rpc("any_peer", "call_local", "reliable")
func srv_demolish(tid: int) -> void:
	var id := _acting()
	var t: Thing = things.get(tid)
	if id == 0 or not _reach(id, t) or not (t.def.kind in ["build","node"] or t.type in PLACED):
		return
	if navy_at(t.position) and not can_edit_harbor(id):
		_tell(id,"Nur Administratoren dürfen Marineinseln umbauen.")
		return
	if neutral_at(players[id].net_pos) or neutral_at(t.position):
		if not (can_edit_harbor(id) and neutral_at(players[id].net_pos) and neutral_at(t.position)):
			_tell(id,"Nur Administratoren dürfen den neutralen Hafen umbauen.")
			return
		if t.def.kind=="build":
			_tear(Building.target(self,t).id)
		elif t.def.kind=="node":
			_all("cl_gone",[t.id,true])
		else:
			if t.type in ["boat","box","brine_barrel","ship"]:return
			_all("cl_gone",[t.id,true])
		# Public materials are not a source of private inventory.
		save()
		return
	if t.def.kind=="node":return
	if t.type=="crab_pot":
		_collect_pot(id,t)
		return
	if t.type=="spike_trap" and t.crew!=stats[id].crew and not can_edit_harbor(id):
		_tell(id,"Fremde Fallen schlägst du mit der Spitzhacke ein.")
		return
	if t.type == "boat" and not t.data.is_empty():
		_tell(id, "Es sitzt noch jemand im Boot.")
		return
	if Crate.container(t.type) and not Crate.empty(t.data):
		_tell(id, "Räum die Kiste zuerst aus.")
		return
	if t.def.kind == "build" and foreign(t, stats[id].crew):
		_tell(id, "Fremde Bauteile schlägst du mit der Spitzhacke ein.")
	elif t.def.kind != "build":
		if foreign(t, stats[id].crew):
			_alarm(t.crew)
		for e in _pack_up(t):
			_give(id, e, 1)
		if t.type=="spike_trap":save()
	else:
		var back := _tear(Building.target(self, t).id)
		for k in back:
			_give(id, k, back[k])
		_tell(id, "Abgerissen, zurück im Rucksack: %s." % Catalog.cost_text(back))

## Reisst ein Teil samt allem ab, was daran hängt, und nennt das Material, das übrig bleibt.
func _tear(tid: int) -> Dictionary:
	var f := Building.fall(self, tid)
	var back := Building.refund(self, f[0])
	var gone: Array = f[0].map(func(i): return things[i])
	for id in f[1]:
		things[id].parent_id = f[1][id]
	for t in gone:
		_all("cl_gone", [t.id, true])
		_shed(t)
	return back

## Was an einem abgerissenen Teil hing oder darauf stand, liegt danach am Boden
func _shed(t: Thing) -> void:
	if t.type == "h_wall":
		for k in things.values():
			if k.type == "hammock" and t.id in k.data.walls:
				for e in _pack_up(k):
					_spawn("p_" + e, k.position + Vector3.DOWN * (Catalog.HANG_H - 0.05), k.rotation.y)
	if t.type in ["h_floor","h_pier"]:
		for k in things.values():
			if k.def.kind in ["fire", "desk", "furnace", "box"] and absf(k.position.y - t.position.y) < 0.4 and absf(k.position.x - t.position.x) < 2.0 and absf(k.position.z - t.position.z) < 2.0:
				_spill(k.data if Crate.container(k.type) else [], at(k.position.x, k.position.z))
				for e in _pack_up(k):
					_spawn("p_" + e, at(k.position.x, k.position.z), k.rotation.y)
		for k in _on_floor(t, 0.05, 0.5):
			_move_pickup(k, _surface(k.position, t))

## Feuer oder Tisch wegräumen, liefert die Gegenstände
func _pack_up(t: Thing) -> Array:
	var out := [Catalog.PLACE.find_key(t.type)]
	for c in (t.data if t.type == "fire" else []):
		out.append(c[0] if c[1] > 0.0 else Catalog.ITEMS[c[0]].cooks)
	_all("cl_gone", [t.id, true])
	return out

func _use_ship(id: int, t: Thing) -> void:
	var d: Dictionary = t.data.duplicate(true)
	if foreign(t, stats[id].crew):
		_tell(id, "Dieser Einmaster gehört „%s“." % crews[t.crew].name)
		return
	if d.stage >= Catalog.SHIP.size():
		_board(id, t)
		return
	if not has_plan(stats[id].crew):
		_tell(id, "Ohne ausgebreitete Blaupause auf dem Tisch geht es nicht weiter.")
		return
	var inv: Inv = stats[id].inv
	var gave := {}
	while d.stage < Catalog.SHIP.size():
		var cost: Dictionary = ShipVariant.cost(d.stage,d)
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
		_say_crew(stats[id].crew, "%s fertig!" % Catalog.SHIP[d.stage].name, Color(0.7, 1, 0.8))
		_all("cl_sound", ["stage", t.position])
		d.stage += 1
		d.have = {}
		if d.stage == Catalog.SHIP.size():
			_say_crew(stats[id].crew, "Das Schiff ist fertig! Geht an Bord und segelt los, das Radar zeigt euch die anderen Inseln.", Color(1, 0.9, 0.5))
	if gave.is_empty():
		_tell(id, "Es fehlt noch: %s" % Catalog.cost_text(ShipVariant.cost(d.stage,d), {"": 0} if d.have.is_empty() else d.have))
		return
	_send_inv(id)
	_all("cl_sound", ["build", t.position])
	_set_data(t.id, d)


func navy_place_why(type:String,pos:Vector3,yaw:float,who:Vector3,actor:int=0)->String:
	if not can_edit_harbor(actor) or type not in NavyOutpost.PARTS:return "Nur Administratoren."
	if not pos.is_finite() or not is_finite(yaw) or not navy_at(pos) or not navy_at(who) or isle_of(pos)!=isle_of(who):return "Nur auf der Marineinsel."
	if pos.distance_to(who)>26.0:return "Zu weit weg."
	if absf(pos.y-height(pos.x,pos.z))>0.6:return "Das Bauteil braucht Boden."
	var poly:=NavyOutpost.footprint(type,pos,yaw)
	for v in poly:
		if not navy_at(Vector3(v.x,pos.y,v.y)):return "Außerhalb der Marineinsel."
		if type!="navy_pier" and absf(height(v.x,v.y)-pos.y)>1.4:return "Hier ist das Gelände zu uneben."
	for t in things.values():
		if t.def.kind=="navy_build":
			if t.position.distance_to(pos)>45.0:continue
			for r in Geometry2D.intersect_polygons(poly,NavyOutpost.footprint(t.type,t.position,t.rotation.y,float(t.data.get("width",6.0)))):
				if absf(Fit.area(r))>.1:return "Dort steht bereits ein Marinegebäude."
		elif t.def.kind in ["build","ship"] and Geometry2D.is_point_in_polygon(Vector2(t.position.x,t.position.z),poly):
			return "Dort steht bereits ein Bauwerk."
	return ""

@rpc("any_peer","call_local","reliable")
func srv_navy_place(type:String,pos:Vector3,yaw:float)->void:
	var id:=_acting()
	if id==0 or not can_edit_harbor(id) or aboard(id):return
	var why:=navy_place_why(type,pos,yaw,players[id].net_pos,id)
	if why!="":
		_tell(id,why)
		return
	var poly:=NavyOutpost.footprint(type,pos,yaw)
	for t in things.values():
		if t.def.kind=="node" and Geometry2D.is_point_in_polygon(Vector2(t.position.x,t.position.z),poly):
			_all("cl_gone",[t.id,false])
	_spawn(type,pos,yaw,0,1.0,{"width":6.0},0)
	save()

@rpc("any_peer","call_local","reliable")
func srv_navy_remove(tid:int)->void:
	var id:=_acting()
	var t:Thing=things.get(tid)
	if id==0 or not can_edit_harbor(id) or t==null or t.def.kind!="navy_build" or not navy_at(t.position) or not navy_at(players[id].net_pos) or t.position.distance_to(players[id].net_pos)>26.0:return
	var poly:=NavyOutpost.footprint(t.type,t.position,t.rotation.y,float(t.data.get("width",6.0)))
	for o in things.values():
		if o.type=="navy_chest" and Geometry2D.is_point_in_polygon(Vector2(o.position.x,o.position.z),poly):
			_all("cl_gone",[o.id,false])
	_all("cl_gone",[tid,false])
	save()


# Admin catalog actions; the server decides every target and quantity.
const ADMIN_FLORA := ["palm","bamboo","tuft","admin_fern","admin_bush","admin_grass","admin_parrot","pile","ore_pile","powder","spring"]
const ADMIN_ANIMALS := ["crab","snake","crocodile","fish","tuna","shark","kraken","goat","komodo","doberman"]
@rpc("any_peer","call_local","reliable")
func srv_admin_build(type:String,pos:Vector3,yaw:float,parent:int,gap:=Vector3.INF)->void:
	var id:=_acting()
	if id==0 or not can_edit_harbor(id) or aboard(id) or not pos.is_finite() or not is_finite(yaw):return
	if not type in Catalog.BUILD_BAR+Catalog.STONES+Catalog.CLAYS:return
	var fit:=PackedVector2Array()
	if gap.is_finite() and Fit.bends(type)==type:
		var r:=Fit.again(things,type,pos,yaw,parent,gap)
		if r.is_empty():return
		fit=r.fit
		if parent==0:parent=r.on[0]
	elif Catalog.THINGS[type].slot=="stone" and things.has(parent) and Fit.fitted(things[parent]):
		fit=Building.layer(things[parent],yaw)
	var why:=check_place(type,pos,yaw,parent,players[id].net_pos,stats[id].crew,fit,id)
	if why!="":
		_tell(id,why)
		return
	var data=null if fit.is_empty() else {"fit":fit}
	if type in Palisade.TYPES:
		pos.y=Palisade.ground(self,pos,yaw).y
		var faces:=Palisade.foundation(self,pos,yaw,type)
		if not faces.is_empty():data={"earth_fill":faces}
	_spawn(type,pos,yaw,parent,1.0,data,0 if neutral_at(pos) or navy_at(pos) else stats[id].crew)
	save()

@rpc("any_peer","call_local","reliable")
func srv_admin_spawn(kind:String,at_:Vector3,yaw:float,contents:Dictionary={})->void:
	var id:=_acting()
	if id==0 or not can_edit_harbor(id) or not at_.is_finite() or not is_finite(yaw) or players[id].net_pos.distance_to(at_)>100.0:return
	var t:=isle_of(at_)
	if t.state!=Terrain.AWAKE:return
	var p:=at_
	var ground:=t.height(p.x,p.z)
	if kind in NavyOutpost.PARTS:
		srv_navy_place(kind,Vector3(p.x,ground,p.z),yaw)
		return
	if kind in PiratesHarbor.FURNITURE:
		if not t.form.has("harbor") or not neutral_at(players[id].net_pos):return
		if p.y<3.0 or p.y>20.0 or t.from_mid(p)>22.0:return
		if things.values().any(func(o):return o.def.kind=="harbor_furniture" and o.position.distance_to(p)<.7):return
		var data:={}
		if kind in ["bar_table","bar_poker"]:
			if kind=="bar_poker":
				if poker.table_thing(4)!=null:return
				data.slot=4
			else:
				for slot in range(16):
					if slot!=4 and poker.table_thing(slot)==null:
						data.slot=slot
						break
				if not data.has("slot"):return
			# A complete table and chairs need a clear level area to sit in.
			for o in things.values():
				if o.type in ["bar_table","bar_poker"] and o.position.distance_to(p)<3.3:return
		_spawn(kind,p,yaw,0,1.0,data,0)
		save()
		return
	# Placeable game objects use the same persistent Thing records and data
	# shapes as their survival counterparts, without spending player items.
	if kind.begins_with("p_") and Catalog.ITEMS.has(kind.trim_prefix("p_")):
		if ground<.1 or neutral_at(p):return
		p.y=ground+.15
		_spawn(kind,p,yaw,0,1.0,null,0)
		save()
		return
	if kind in ["box","brine_barrel","fire","desk","furnace","boat","barrel","crate","anchor","bones","bones_tree"]:
		var data=null
		if kind=="boat":
			p.y=Catalog.BOAT_Y
			if boat_room(p,yaw)<0.0 or boats.values().any(func(o):return o.position.distance_to(p)<3.5):return
			data=[]
		else:
			if ground<.1:return
			p.y=ground
			if things.values().any(func(o):return not o.def.has("soft") and o.position.distance_to(p)<.80):return
			if Crate.container(kind):
				data=[]
				data.resize(Crate.capacity(kind))
			elif kind=="fire":data=[]
		_spawn(kind,p,yaw,0,1.0,data,0 if neutral_at(p) or navy_at(p) else stats[id].crew)
		save()
		return
	if kind in ADMIN_FLORA or kind=="admin_chest":
		if ground<.1:return
		p.y=ground
		if things.values().any(func(o):return o.position.distance_to(p)<.7):return
		var data=null
		if kind=="admin_chest":
			if contents.size()>24:return
			var clean:={}
			for k in contents:
				if not k is String or not Catalog.ITEMS.has(k) or not (contents[k] is int) or contents[k]<1 or contents[k]>999:return
				clean[k]=contents[k]
			var reward:=int(clean.get("gold",0))
			clean.erase("gold")
			data={"opened":false,"contents":clean,"gold_reward":reward}
		_spawn(kind,p,yaw,0,1.0 if kind.begins_with("admin_") else float(Catalog.thing(kind).get("hp",1)),data,0)
		save()
		return
	if neutral_at(p):return # preserve the peaceful bar
	if kind in ADMIN_ANIMALS:
		if kind=="doberman" and not t.form.has("navy"):return
		if crabs.size()+fishes.size()>400:return
		var cid:=next_crab
		next_crab=next_crab%60000+1
		if crabs.has(cid) or fishes.has(cid):return
		if kind in ["fish","tuna","shark","kraken"]:
			if ground>-.8:return
			p.y=-.5
			_make_fish(cid,kind,p).roam()
		else:
			if ground<.1:return
			p.y=ground
			if kind=="crab":_make_crab(cid,p)
			else:_make_beast(cid,kind,p).home=p
	elif kind=="navy_soldier":
		if ground<.1 or battle.guards.size()>100:return
		var cid:= -100000-int(next_id)
		next_id+=1
		p.y=ground
		var g:=battle._make_guard(cid,isles.find(t),0,p)
		g.admin_home=p
	elif kind=="navy_ship":
		if ground> -3.0 or not battle.open_sea(Vector3(p.x,Catalog.SHIP_Y,p.z)) or battle.raiders.size()>60:return
		p.y=Catalog.SHIP_Y
		var nr:=isles.find(t)
		var r:=battle._add(battle.next_raider,p,yaw,nr)
		battle.next_raider+=1
		r.admin_anchor=Vector2(p.x,p.z)

@rpc("any_peer","call_local","reliable")
func srv_admin_remove(kind:String,tid:int)->void:
	var id:=_acting()
	if id==0 or not can_edit_harbor(id):return
	var o:Node3D=null
	match kind:
		"thing":o=things.get(tid)
		"animal":o=crabs.get(tid,fishes.get(tid))
		"soldier":o=battle.guards.get(tid)
		"ship":o=battle.raiders.get(tid)
	if o==null or players[id].net_pos.distance_to(o.position)>100.0:return
	match kind:
		"thing":
			if o.def.kind=="harbor_furniture":
				if o.type in ["bar_table","bar_poker"] and poker.seats.values().any(func(s):return s[0]==o.data.slot):return
				_all("cl_gone",[tid,false])
			elif o.def.kind=="navy_build":srv_navy_remove(tid)
			elif o.def.kind=="build":_tear(tid)
			elif o.def.kind in ["node","chest","deco","spring","fire","desk","furnace","box","pickup","boat","trap","crab_pot"]:
				if o.type=="boat" and not o.data.is_empty():return
				_all("cl_gone",[tid,false])
			save()
		"animal":
			crabs.erase(tid)
			fishes.erase(tid)
			o.queue_free()
		"soldier":
			slain["navy:%d"%tid]=clock
			battle._remove_guard(tid)
		"ship":battle._drop(tid)

# --- Tavern seats and poker: authoritative RPC boundary -------------------
func _poker_actor()->int:
	var id:=_sender()
	return id if is_server and stats.has(id) and stats[id].alive else 0

@rpc("any_peer","call_local","reliable")
func srv_poker_seat(table:int,seat:int=-1)->void:
	var id:=_poker_actor()
	if id!=0 and _animal_kind(id)=="":poker.sit(id,table,seat)

@rpc("any_peer","call_local","reliable")
func srv_poker_leave()->void:
	var id:=_poker_actor()
	if id!=0:poker.leave(id)

@rpc("any_peer","call_local","reliable")
func srv_poker_invite(stake:int)->void:
	var id:=_poker_actor()
	if id!=0:poker.invite(id,stake)

@rpc("any_peer","call_local","reliable")
func srv_poker_answer(round_:int,yes:bool)->void:
	var id:=_poker_actor()
	if id!=0:poker.answer(id,round_,yes)

@rpc("any_peer","call_local","reliable")
func srv_poker_act(round_:int,turn_:int,action:String)->void:
	var id:=_poker_actor()
	if id!=0:poker.act(id,round_,turn_,action)

@rpc("any_peer","call_local","reliable")
func srv_poker_collect()->void:
	var id:=_poker_actor()
	if id==0 or not poker.seated(id):return
	var s:Dictionary=stats[id]
	if poker.hand.get("phase","")=="play":return
	s.inv.add("gold",int(s.get("poker_credit",0)))
	s.erase("poker_credit")
	_send_inv(id)
	save()
	poker._publish()

@rpc("authority","reliable")
func cl_poker_seats(list:Dictionary)->void:
	poker_seats=list
	if players.has(me):
		var p:Player=players[me]
		var seat:Array=list.get(me,[])
		p.set_tavern_seat(seat)
	poker_changed.emit()

@rpc("authority","reliable")
func cl_poker_view(info:Dictionary)->void:
	poker_view=info
	poker_changed.emit()

# --- Parrot prank: a strictly cosmetic, server-authoritative falling projectile.
const PRANK_COOLDOWN:=3.0
const PRANK_GRAVITY:=12.0
const PRANK_TTL:=7.0
var prank_next:=1
var prank_drops:={}
var prank_visuals:={}
var prank_last:={}
var prank_target_last:={}
var prank_screen_until:=0.0

@rpc("any_peer","call_local","reliable")
func srv_parrot_prank()->void:
	var id:=_acting()
	if id==0 or not can_edit_harbor(id) or _animal_kind(id)!="parrot" or not stats[id].get("admin_flight",false):return
	var now:=Time.get_ticks_msec()/1000.0
	if now-float(prank_last.get(id,-100.0))<PRANK_COOLDOWN or prank_drops.size()>=24:return
	var p:Vector3=players[id].net_pos
	if not p.is_finite():return
	prank_last[id]=now
	var n:=prank_next
	prank_next+=1
	var at:=p+Vector3.UP*.60
	prank_drops[n]={"owner":id,"pos":at,"velocity":Vector3.DOWN*1.5,"age":0.0}
	_all("cl_prank_drop",[n,at])

func _prank_tick(dt:float)->void:
	for n in prank_drops.keys():
		var d:Dictionary=prank_drops[n]
		var before:Vector3=d.pos
		d.age+=dt
		d.velocity+=Vector3.DOWN*PRANK_GRAVITY*dt
		var after:Vector3=d.pos+d.velocity*dt
		var ray:=PhysicsRayQueryParameters3D.create(before,after,Catalog.SOLID)
		var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
		var distance:=before.distance_to(after)
		var at:=after
		var impact:=false
		if not hit.is_empty():
			at=hit.position
			distance=before.distance_to(at)
			impact=true
		var water_y:=water(after)
		if before.y>=water_y and after.y<=water_y:
			var surface:=Vector3(after.x,water_y,after.z)
			if before.distance_to(surface)<distance:
				at=surface
				distance=before.distance_to(surface)
				impact=true
		var victim:=0
		for id in stats:
			if id==d.owner or not stats[id].alive or not players.has(id):continue
			var target:Vector3=players[id].net_pos+Vector3.UP*1.35
			if poker.seated(id):target.y-=.40
			var q:=Geometry3D.get_closest_point_to_segment(target,before,after)
			if q.distance_to(target)<.63 and before.distance_to(q)<=distance:
				victim=id
				at=q
				distance=before.distance_to(q)
				impact=true
		if impact:
			prank_drops.erase(n)
			var now:=Time.get_ticks_msec()/1000.0
			if victim!=0 and now-float(prank_target_last.get(victim,-100.0))<6.0:victim=0
			if victim!=0:prank_target_last[victim]=now
			_all("cl_prank_impact",[n,at,victim])
			if victim!=0 and stats.has(d.owner):_tell(d.owner,"Volltreffer! Papageienpost zugestellt.",Style.GLOW)
		elif d.age>=PRANK_TTL or after.y<-5:
			prank_drops.erase(n)
			_all("cl_prank_impact",[n,after,0])
		else:d.pos=after

@rpc("authority","reliable")
func cl_prank_drop(n:int,at:Vector3)->void:
	if not visual:return
	var node:=Node3D.new()
	node.position=at
	var mesh:=MeshInstance3D.new()
	var shape:=SphereMesh.new()
	shape.radius=.11
	shape.height=.27
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("#e7e4c4")
	mat.roughness=.85
	shape.material=mat
	mesh.mesh=shape
	node.add_child(mesh)
	add_child(node)
	prank_visuals[n]={"node":node,"v":Vector3.DOWN*1.5,"age":0.0}

func _prank_visual_tick(dt:float)->void:
	for n in prank_visuals.keys():
		var v:Dictionary=prank_visuals[n]
		v.age+=dt
		v.v+=Vector3.DOWN*PRANK_GRAVITY*dt
		if not is_instance_valid(v.node) or v.age>PRANK_TTL+1:
			if is_instance_valid(v.node):v.node.queue_free()
			prank_visuals.erase(n)
		else:v.node.position+=v.v*dt

@rpc("authority","reliable")
func cl_prank_impact(n:int,at:Vector3,victim:int)->void:
	if prank_visuals.has(n):
		var node:Node3D=prank_visuals[n].node
		prank_visuals.erase(n)
		if is_instance_valid(node):node.queue_free()
	if not visual:return
	fx.puff(at,Color("#dfdcc0"),12)
	if victim==me:
		prank_screen_until=Time.get_ticks_msec()/1000.0+2.6
		message.emit("Ein Papagei hat dir einen Gruß hinterlassen!",Style.GLOW)
	elif victim!=0 and players.has(victim):
		var target:Player=players[victim]
		var stain:=MeshInstance3D.new()
		var shape:=SphereMesh.new()
		shape.radius=.19
		shape.height=.05
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color("#e0ddbd")
		shape.material=mat
		stain.mesh=shape
		stain.position=Vector3(0,1.55 if not poker_seats.has(victim) else 1.15,.06)
		target.add_child(stain)
		var ref:WeakRef=weakref(stain)
		get_tree().create_timer(4.0).timeout.connect(func():
			var mark=ref.get_ref()
			if is_instance_valid(mark):mark.queue_free())
