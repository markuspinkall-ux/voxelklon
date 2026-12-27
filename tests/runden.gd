extends Node
## Test ohne Grafik: prüft Karten, Bauen, Sammeln, Wellen, Sieg und Niederlage.
## godot --headless --path . --fixed-fps 60 -- --solo --bot=res://tests/runden.gd
var g: Game
var fails := 0
var args_trace: bool = Net.args.has("trace")

func check(ok: bool, what: String) -> void:
	print(("ok      " if ok else "FEHLER  ") + what)
	if not ok:
		fails += 1

func wait(s: float) -> void:
	for i in int(s * 60):
		await get_tree().physics_frame

## Spieler an den Kartenrand, damit alle Gegner zum Generator laufen
func away(p: Player) -> void:
	p.position = g.terrain.at(-90, -90) + Vector3.UP
	p.net_pos = p.position

func _ready() -> void:
	await wait(0.5)
	g = get_node("/root/Main").game
	var p: Player = g.players[1]
	# Karten: alles Wichtige erreichbar, Gegner finden zum Generator
	for i in int(Net.args.get("maps", "8")):
		g._new_match()
		await wait(0.1)
		var guns := 0
		var lost := 0
		for t in g.things.values():
			if t.def.kind == "pickup":
				if not g._is_reachable(t.position, 1):
					lost += 1
				if Catalog.WEAPONS.has(t.def.gives):
					guns += 1
		g._respawn(1)
		check(lost == 0 and guns >= 8, "%s: %d Dinge, %d Waffen, %d unerreichbar, %d%% begehbar" % [g.base, g.things.size(), guns, lost, 100 * g.reachable.size() / g.nav.region.get_area()])
		check(g._is_reachable(p.net_pos), "Startplatz frei")
	# Bauen
	g._set_phase(Game.BUILD, 100)
	for k in g.stash:
		g._give(k, 100)
	var before: int = g.stash.stone
	var at := g.terrain.at(p.position.x + 2, p.position.z)
	var made := false
	for a in 24:
		var q := p.position + Vector3.FORWARD.rotated(Vector3.UP, a * TAU / 24) * 2.6
		at = g.terrain.at(q.x, q.z)
		# Auch davor muss Platz sein, sonst lehnt das Spiel das Wandteil zu Recht ab
		var front := at + Vector3.BACK.rotated(Vector3.UP, a * TAU / 24) * 0.22
		if g.check_place("wood_wall", at, a * TAU / 24, 0, p.position) == "" and g.check_place("wall_a", front, a * TAU / 24, 0, p.position) == "":
			g.srv_build("wood_wall", at, a * TAU / 24, 0)
			made = true
			break
	await wait(0.1)
	var walls := g.things.values().filter(func(t): return t.type == "wood_wall")
	check(made and walls.size() == 1, "Holzwand gebaut")
	if walls.size() == 1:
		var w: Thing = walls[0]
		check(g.check_place("wood_wall", w.position, w.rotation.y, 0, p.position) != "", "Kein zweites Bauteil an derselben Stelle")
		var off := w.global_transform * Vector3(0, 0, 0.22)
		var why := g.check_place("wall_a", off, w.rotation.y, w.id, p.position)
		g.srv_build("wall_a", off, w.rotation.y, w.id)
		await wait(0.1)
		check(g.things.values().any(func(t): return t.parent_id == w.id), "Wandteil an der Wand angebracht " + why)
		g.damage_thing(w, 60)
		var h := w.hp
		g.srv_melee(w.id)
		check(w.hp > h, "Spitzhacke repariert")
		var wp := w.position
		g.damage_thing(w, 9999)
		await wait(0.1)
		check(not g.things.values().any(func(t): return t.type in ["wood_wall", "wall_a"]), "Zerstörte Wand nimmt Anbauten mit")
		check(g.things.values().any(func(t): return t.type == "p_wall_a" and t.position.distance_to(wp) < 3), "Wandteil liegt wieder am Boden")
	# Autowrack gibt Schrott und verschwindet, wenn es ausgeschlachtet ist
	var car: Thing = g.things.values().filter(func(t): return t.type.begins_with("car_"))[0]
	var scrap: int = g.stash.scrap
	var cid := car.id
	var car_at := car.position
	p.net_pos = car.position
	p.position = car.position + Vector3.UP * 2.5
	p.frozen = true
	for i in 10:
		g.stats[1].last_hit = 0
		if g.things.has(cid):
			g.srv_melee(cid)
	check(not g.things.has(cid) and g.stash.scrap == scrap + 20, "Autowrack ausgeschlachtet: %d Schrott" % (g.stash.scrap - scrap))
	for w in ["p_industrial", "p_cyborg", "p_scifi", "p_missile_turret"]:
		check(g.things.values().any(func(t): return t.type == w), "%s liegt auf der Karte" % Catalog.THINGS[w].name)
	# Raketenturm schießt von selbst, der Schaden trifft auch Nachbarn
	var tid := g._spawn("missile_turret", car_at, 0.0)
	g._set_phase(Game.WAVE, 100)
	g.wave = 1
	g.queue = []
	var goal := Vector3.INF
	for i in 48:
		var q := car_at + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 24) * (12 + i / 24 * 6)
		q = g.terrain.at(q.x, q.z) + Vector3.UP * 0.9
		if g.sees(car_at + Vector3.UP * 1.2, q, g.things[tid]):
			goal = q
			break
	check(goal != Vector3.INF, "Freies Schussfeld für den Raketenturm")
	for x in [0.0, 1.2]:
		g._spawn_alien("runner", g.terrain.at(goal.x + x, goal.z) + Vector3.UP * 0.2)
	var both: Array = g.aliens.values()
	for i in 300:
		if g.aliens.is_empty() or not g.missiles.is_empty():
			break
		await wait(0.05)
	check(not g.missiles.is_empty() or g.aliens.is_empty(), "Raketenturm feuert")
	await wait(2.0)
	check(both.all(func(a): return not is_instance_valid(a) or a.hp < a.def.hp), "Rakete trifft beide Gegner")
	for id in g.aliens.keys():
		g.hurt_alien(g.aliens[id], 9999, 0)
	g._remove(tid)
	p.frozen = false
	check(g.stash.stone == before, "Holzwand kostet keinen Stein")
	# Welle, die niemand abwehrt: Gegner müssen von selbst zum Generator kommen
	for round_nr in int(Net.args.get("rounds", "3")):
		g._new_match()
		await wait(0.1)
		away(p)
		g._start_wave()
		g.queue = ["runner", "runner", "shooter", "brute"]
		var t := 0.0
		var bad := 0
		while g.phase == Game.WAVE and t < 200:
			g.stats[1].hp = 100.0
			g.stats[1].hurt_t = 0.0
			await wait(1)
			t += 1
			for a in g.aliens.values():
				if a.still > 11.5:
					bad += 1
		check(g.phase == Game.LOST, "%s: Generator nach %d s zerstört, %d Gegner blieben hängen" % [g.base, t, bad])
	# Hinter Mauern: Tür mit Wand zu, Gegner müssen durchbrechen
	g._new_match()
	await wait(0.1)
	var door: Array = Catalog.BASES[g.base]
	var mid: Vector2 = door[0].lerp(door[1], 0.35)
	var dp := Vector3(mid.x, 0, mid.y).rotated(Vector3.UP, g.base_yaw)
	var dir := Vector3(door[0].x - door[1].x, 0, door[0].y - door[1].y).rotated(Vector3.UP, g.base_yaw)
	var id := g._spawn("stone_wall", g.terrain.at(dp.x, dp.z), atan2(dir.x, dir.z))
	away(p)
	g._start_wave()
	g.queue = ["runner", "runner", "runner", "brute"]
	var secs := 0.0
	while g.things.has(id) and secs < 200:
		g.stats[1].hp = 100.0
		await wait(1)
		secs += 1
		if args_trace and int(secs) % 15 == 0:
			for a in g.aliens.values():
				print("   ", a.type, " ", a.position.round(), " stuck ", snappedf(a.stuck, 0.1), " ziel ", a.target, " weg ", a.path.size() - a.step, " angriff ", a.attacking)
	check(not g.things.has(id), "Gegner brechen nach %d s durch die zugemauerte Tür" % secs)
	# Sieg
	g.wave = g.waves - 1
	for a in g.aliens.values():
		g.hurt_alien(a, 99999, 1)
	g._set_phase(Game.PAUSE, 0.1)
	await wait(1)
	g.queue = ["runner"]
	await wait(5)
	for a in g.aliens.values():
		g.hurt_alien(a, 99999, 1)
	await wait(0.5)
	check(g.phase == Game.WON, "Letzte Welle besiegt: gewonnen")
	await wait(26)
	check(g.phase == Game.LOBBY and g.wave == 0, "Danach neue Runde auf neuer Karte")
	# Niederlage durch Tod
	g._start_wave()
	g.hurt_player(1, 500, Vector3.ZERO)
	await wait(0.2)
	check(g.phase == Game.LOST, "Alle gefallen: verloren")
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))
