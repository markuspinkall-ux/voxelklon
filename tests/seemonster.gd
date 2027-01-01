extends "res://tests/runden.gd"
## Seemonster-Zone: Lage, Linie, Frage, Kampf gegen den Riesenkraken, Sieg, Untergang, Wartezeiten, alte Spielstände.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/seemonster.gd

var b: Battle
var s: Thing
var z: Dictionary
var zs: Zones

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.big):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	b = g.battle
	zs = g.zones
	await wait(0.5)
	g.save_path = ""
	b.calm = 1e9
	s = g.big
	z = zs.list[0]
	_places()
	await _border()
	await _fight()
	await _win()
	await _away()
	await _sink()
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))

func _places() -> void:
	for n in 12:
		var world := 1000 + n * 77
		var isles := [[Vector2.ZERO, 70.0]] + Isles.plan(world).map(func(f): return [f.mid, f.radius])
		var list := Zones.plan(world, isles)
		var room: float = isles.map(func(e): return e[0].distance_to(list[0].mid) - e[1] - list[0].r).min() if list.size() == 2 else -1.0
		if room < Zones.SHORE or list[0].mid.length() + list[0].r > Isles.EDGE:
			check(false, "Welt %d hat keinen guten Platz" % world)
	check(zs.list.size() == Zones.KINDS.size() and Zones.plan(g.world, Waves.isles)[0].mid == z.mid, "Jede Welt hat ihre Zone, immer am selben Ort")
	var q := Vector3(z.mid.x + 20, -1, z.mid.y)
	check(Zones.edge(z, zs.outside(q)) > Zones.OUT and zs.outside(Vector3.ZERO) == Vector3.ZERO, "Schiffe aus alten Ständen landen vor der Zone")
	check(not b.open_sea(q) and g.boat_room(q, 0.0) < 0.0, "Kein Piratenschiff und kein Fischerboot in der Zone")

func at(out: float) -> Vector3:
	return Vector3(z.mid.x + z.r + out, Catalog.SHIP_Y, z.mid.y)

func arm(balls: int) -> void:
	var d: Dictionary = s.data.duplicate(true)
	d.merge({"guns": {0: true, 1: true, 2: true, 3: true, 4: true, 5: true}, "store": [["ball", balls], ["wood", 60]], "leaks": [], "water": 0.0}, true)
	g._set_data(s.id, d)

func _border() -> void:
	g._board(1, s)
	g.cl_halt(s.id, at(60.0), -PI / 2)   # Bug zur Zone
	await wait(0.2)
	p.deck = ShipDeck.HELM
	await wait(0.2)
	g.srv_helm(true)
	check(zs.asking().is_empty(), "Weit davor fragt niemand")
	p.bot_wish = Vector3(0, 0, -1)
	await wait(16.0)
	var d := Zones.edge(z, s.position)
	check(d > Zones.BOW - 0.5 and d < Zones.ASK, "Ohne Kanonen hält das Schiff vor der Linie (%.1f m)" % d)
	check("Ohne Kanonen" in zs.asking().get("why", ""), "Der Grund steht da")
	zs.answer(true)
	zs.srv_enter(0)
	check(zs.state[0].crew == 0, "Auch der Server lässt ohne Kanonen niemanden hinein")
	arm(200)
	no_()
	check(zs.asking().get("why", "x") == "", "Mit Kanonen kommt die Frage")
	zs.answer(false)
	await wait(3.0)
	check(zs.asking().is_empty() and Zones.edge(z, s.position) > Zones.BOW - 0.5, "Nein: Das Schiff bleibt draußen")
	no_()
	zs.state[0] = {"crew": 9, "free": 0.0, "won": false}
	check("besetzt" in zs.asking().why, "Kämpft ein anderes Bündnis, wartet man")
	zs.state[0] = {"crew": 0, "free": g.clock + 15.0, "won": false}
	check("wieder frei" in zs.asking().why, "Nach dem Kampf steht da, wann sie frei wird")
	zs.state[0] = {"crew": 0, "free": 0.0, "won": false}
	zs.answer(true)
	await wait(0.3)
	check(zs.state[0].crew == s.crew and zs.beasts.has(0), "Ja: Die Zone gehört dem Bündnis")
	await wait(8.0)
	check(Zones.edge(z, s.position) < 0.0, "Das Schiff fährt hinein")

func no_() -> void:
	zs.no = -1

func k() -> Giant:
	return zs.beasts.get(0)

func _fight() -> void:
	p.bot_wish = Vector3.ZERO
	var t := 0.0
	while k().mode != Giant.FIGHT and t < 30.0:
		await wait(0.5)
		t += 0.5
	check(k().mode == Giant.FIGHT and k().shown(), "Der Riesenkrake taucht nach %.1f s auf" % t)
	g.cl_halt(s.id, Vector3(z.mid.x + 40, Catalog.SHIP_Y, z.mid.y), 0.3)
	p.sail = 0.0
	p.way = 0.0
	await wait(6.0)
	check(k().net_pos.distance_to(s.net_pos * Vector3(1, 0, 1)) < 42.0, "Er kommt an das Schiff heran")
	# Breitseite
	var fired := 0
	var had := k().hp
	for r in 3:
		b.loading.clear()
		p.rotation.y = s.rotation.y - k().side * PI / 2
		b.srv_broadside((p.global_basis * Vector3.FORWARD).dot(s.global_basis.x) > 0.0)
		fired += b.shots.size()
		await wait(1.6)
	check(fired == 9 and had - k().hp >= 5, "Breitseiten treffen: %d von %d" % [had - k().hp, fired])
	# Fangarme
	t = 0.0
	while s.data.leaks.is_empty() and t < 60.0:
		await wait(0.5)
		t += 0.5
	check(not s.data.leaks.is_empty(), "Ein Fangarm schlägt nach %.0f s ein Leck" % t)
	k().acts.clear()
	k().hp = 17
	k()._set_mode(Giant.FIGHT)
	k().wait = 99.0
	await wait(0.2)
	for i in 3:
		k()._act(k()._nearest(s)[i], Giant.GRIP, i, Giant.HOLD)
	k().gripes = 0
	var w: float = s.data.water
	await wait(6.0)
	check(zs.gripped(s) and g.ship_limit(s) == 0.0 and s.data.water > w + 0.01 and absf(s.rotation.z) > 0.02, "Umklammert: Das Schiff sitzt fest, neigt sich und läuft voll")
	var a: int = k().acts.values()[0].arm
	var on := k().points(a)
	check(range(16).any(func(i): return absf(s.to_local(on[i]).x) < 3.0 and s.to_local(on[i]).y > 4.0 and s.to_local(on[i]).y < 11.0), "Der Arm liegt wirklich über dem Deck")
	for i in Giant.FREE:
		if k().mode == Giant.FIGHT:
			k().wound(on[9], s.id)
	await wait(0.2)
	check(not zs.gripped(s), "Drei Treffer, und er lässt los")
	# Treffer in den erhobenen Arm
	k().acts.clear()
	if k().mode != Giant.FIGHT:
		k()._set_mode(Giant.FIGHT)
	await wait(0.1)
	k().hp = 11
	k().wait = 99.0
	k()._act(k()._nearest(s)[0], Giant.SLAM, 4.0, 0.0)
	await wait(2.2)
	var leaks: int = s.data.leaks.size()
	k().wound(k().points(k().acts.values()[0].arm)[10], s.id)
	await wait(3.0)
	check(s.data.leaks.size() == leaks, "Ein Treffer in den erhobenen Arm wehrt den Schlag ab")
	k().hp = 7
	k().wound(k().net_pos, s.id)
	check(k().mode == Giant.DIVE, "Nach einem Viertel taucht er ab")
	await wait(5.0)
	check(not k().shown() and b._targets(s).is_empty(), "Abgetaucht ist er kein Ziel")
	await wait(22.0)
	check(k().mode in [Giant.RISE, Giant.FIGHT], "Danach kommt er wieder")

func _win() -> void:
	var gold_before: int = g.stats[1].inv.gold
	k().hp = 1
	if k().mode != Giant.FIGHT:
		await wait(Giant.UP)
	k().wound(k().net_pos, s.id)
	check(k().mode == Giant.DIE and zs.state[0].won, "Besiegt")
	var loot := {}
	for e in s.data.store:
		if e != null:
			loot[e[0]] = loot.get(e[0], 0) + e[1]
	check(g.stats[1].inv.gold - gold_before >= 80 and not loot.has("gold") and loot.get("ink", 0) >= 3, "Beute in der Kiste: %s" % loot)
	await wait(Giant.DEATH + 1.0)
	check(zs.beasts.is_empty() and zs.state[0].crew == s.crew, "Er ist versunken, bis zur Abfahrt gehört die Zone dem Sieger")
	g.cl_halt(s.id, at(28.0), PI / 2)
	await wait(1.5)
	check(zs.state[0].crew == 0 and zs.state[0].free > g.clock, "Draußen wird die Zone frei")
	zs.state[0].free = 0.0
	no_()
	check("besiegt" in zs.asking().get("why", ""), "Dasselbe Bündnis wartet einen Tag")
	var other := s.crew
	s.crew = 9
	check(zs.why(s, z) == "", "Andere dürfen sofort")
	s.crew = other

func _enter() -> void:
	zs.again.clear()
	zs.state[0].free = 0.0
	g.cl_halt(s.id, at(20.0), -PI / 2)
	arm(200)
	await wait(0.2)
	no_()
	zs.answer(true)
	await wait(0.2)
	g.cl_halt(s.id, at(-90.0), -PI / 2)
	await wait(3.0)

func _away() -> void:
	# Fliehen geht, danach wartet ein frischer Krake
	await _enter()
	await wait(8.0)
	check(k() != null and k().hp == k().top, "Ein frischer Krake")
	k().hp -= 3
	g.cl_halt(s.id, at(30.0), PI / 2)
	await wait(1.5)
	check(zs.beasts.is_empty() and zs.state[0].crew == 0, "Flucht beendet den Kampf")
	await _enter()
	check(k().hp == k().top, "Beim nächsten Mal ist er wieder gesund")
	# Alle von Bord: Nach einer Weile treibt das Schiff hinaus
	g._leave_ship(1)
	put(Vector3(g.camp.x, 3, g.camp.z))
	await wait(Zones.LONELY + 3.0)
	check(zs.state[0].crew == 0 and Zones.edge(z, s.net_pos) > 0.0, "Verlassen: Die Zone wird frei, das Schiff liegt davor")
	put(s.position + Vector3(6, 0, 0))
	g._board(1, s)
	await wait(0.2)

func _sink() -> void:
	# An jedes Leck kommt man heran, nie sitzt eines hinter einer Kanone
	var hidden := 0
	for i in 300:
		if i % Battle.LEAKS == 0:
			g._set_data(s.id, s.data.merged({"leaks": []}, true))
		g.battle.leak(s, Vector3([-2.7, 2.7][i % 4 / 2], 2.0, randf_range(-8, 9)), "")
		for l in s.data.leaks:
			for c in ShipDeck.GUNS:
				hidden += int(signf(c.x) == signf(l.x) and absf(c.z - l.z) < 0.85)
	check(hidden == 0 and s.data.leaks.size() == Battle.LEAKS, "Jedes Leck ist erreichbar")
	g._set_data(s.id, s.data.merged({"leaks": [], "water": 0.0}, true))
	await _enter()
	var nr := s.id
	var t := 0.0
	while g.things.has(nr) and t < 420.0:
		await wait(2.0)
		t += 2.0
	check(not g.things.has(nr), "Wer sich nicht wehrt, sinkt nach %.0f s" % t)
	await wait(2.0)
	check(zs.state[0].crew == 0 and zs.beasts.is_empty(), "Danach ist die Zone frei")
