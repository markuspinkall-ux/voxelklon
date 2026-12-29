extends "res://tests/netz.gd"
## Drei Mitspieler, jeder beginnt allein auf seiner Insel. A lädt C ein, C lehnt ab, baut, nimmt später an und bringt Insel und Schiff mit.
## Danach bricht A bei B ein, C verlässt das Bündnis und bekommt alles zurück, kommt wieder, und zuletzt geht A.

var who := {}

func mine() -> Dictionary:
	return g.crews.get(g.crew_of(g.me), {})

## Lädt so lange ein, bis jemand dazugehört. Nach einer Absage muss man etwas warten
func fetch(n: String, cname: String) -> bool:
	for i in 60:
		if not who[n] in g.sent:
			g.srv_invite.rpc_id(1, who[n], cname)
		if await until(func(): return g.crew_of(who[n]) == g.crew_of(g.me), 1.0):
			return true
	return false

func _ready() -> void:
	main = get_node("/root/Main")
	Cfg.pid = "test-" + Cfg.player_name
	var n := Cfg.player_name
	check(await until(func(): return main.game and main.game.ready_to_play and main.game.roster.size() == 3 and main.game.players.has(main.game.me), 40), "spielt sofort, ohne Auswahl")
	g = main.game
	p = g.players[g.me]
	p.frozen = true
	p.set_physics_process(false)
	for id in g.roster:
		who[g.roster[id].name] = id
	check(g.crews.size() == 3 and mine().name == n and mine().count == 1 and g.crews.values().all(func(c): return c.isle != mine().isle or c == mine()), "beginnt allein auf „%s“" % g.home.form.get("name", "der Insel in der Mitte"))
	check(await until(func(): return g.home.state == Terrain.AWAKE and g.waiting.is_empty() and (n != "C" or g.ship() != null), 20) and p.position.distance_to(g.camp) < 4.0, "steht am eigenen Strand")
	check(g.flags.is_empty(), "allein weht keine Flagge")
	var tick := Timer.new()
	tick.timeout.connect(func(): g.srv_state.rpc_id(1, p.position, 0.0, 0.0, 0, 0))
	add_child(tick)
	tick.start(0.05)
	var said := []
	g.answered.connect(func(t): said.append(t))
	await call("_" + n.to_lower(), said)
	print("ERGEBNIS %s: %d Fehler" % [n, fails])
	get_tree().quit(mini(fails, 1))

## Sammelt Holz und legt einen Boden auf die eigene Insel
func build_floor() -> void:
	var own := g.home
	for t in things("p_wood").filter(func(o): return g.isle_of(o.position) == own):
		if g.bag.count("wood") >= 5:
			break
		await go(t.position)
		g.srv_use.rpc_id(1, t.id, 0)
		await wait(0.2)
	var done := false
	for r in [15.0, 25.0, 35.0]:
		for k in 24:
			var q: Vector2 = own.mid + Vector2.from_angle(k * TAU / 24) * r
			var at := Vector3(q.x, own.height(q.x, q.y) + 0.4, q.y)
			if not done and g.check_place("h_floor", at, 0.0, 0, at + Vector3(2.4, 0, 0)) == "":
				done = true
				await go(at + Vector3(2.4, 0, 0))
				g.srv_place.rpc_id(1, "h_floor", at, 0.0, 0, 0)

func _a(said: Array) -> void:
	var panel: CrewPanel = main.hud.crews
	main.hud.show_crews(true)
	await wait(0.2)
	check(panel.list.visible and panel.list.item_count == 2 and panel.invite.disabled and not panel.own.visible, "sieht zwei Mitspieler zur Auswahl")
	for i in 2:
		if panel.list.get_item_metadata(i) == who.C:
			panel.list.select(i)
	panel._ready_to_ask()
	panel.new_name.text = "Rote Segel"
	panel.invite.pressed.emit()
	check(await until(func(): return said.any(func(t): return "abgelehnt" in t), 30) and mine().count == 1 and mine().name == "A", "erfährt von der Absage, nichts ändert sich")
	main.hud.show_crews(false)
	check(await fetch("C", "Rote Segel") and mine().name == "Rote Segel" and mine().count == 2, "C gehört dazu, das Bündnis heißt „%s“" % mine().name)
	check(await until(func(): return g.flags.has(mine().isle) and not g.flags[mine().isle].foe, 5), "über der eigenen Insel weht die Flagge")
	check(g.home.mid == Vector2.ZERO or g.home == g.isles[mine().isle], "bleibt auf der eigenen Insel")
	check(await until(func(): return mine().count == 1, 60), "C ist wieder gegangen")
	check(await until(func(): return g.flags.is_empty(), 5), "die Flagge ist eingeholt")
	check(await fetch("C", "Noch einmal"), "C kommt zurück")
	var old: int = mine().isle
	await wait(1.0)
	g.srv_quit.rpc_id(1)
	check(await until(func(): return mine().get("count", 0) == 1 and mine().isle != old, 10) and g.home != g.isles[old], "geht selbst und beginnt auf „%s“" % g.home.form.get("name", ""))
	await wait(4.0)

func _b(_said: Array) -> void:
	check(await until(func(): return g.crews.values().any(func(c): return c.name == "Rote Segel" and c.count == 2), 90), "sieht das neue Bündnis")
	var c := g.crew_of(who.C)
	check(c == g.crew_of(who.A) and g.crews[c].also.size() == 1, "dem Bündnis gehören zwei Inseln")
	# mitten im Umzug nachsehen: das Haus auf der alten Insel von C gehört jetzt dem Bündnis
	var nr: int = g.crews[c].also.keys()[0]
	await go(g.crews[c].also[nr].camp + Vector3.UP * 0.3)
	check(await until(func(): return not things("h_floor").is_empty(), 20) and g.foreign(things("h_floor")[0]) and things("h_floor")[0].crew == c, "der Boden von C gehört dem Bündnis")
	check(await until(func(): return g.flags.has(nr) and g.flags[nr].foe and g.flags[nr].base == things("h_floor")[0].position, 5), "dort weht die fremde Flagge, neben dem Haus")
	check(await until(func(): return g.crew_of(who.A) != g.crew_of(who.C) and g.crews[g.crew_of(who.C)].isle == nr, 60) and things("h_floor").size() == 1 and things("h_floor")[0].crew == g.crew_of(who.C), "nach der Trennung gehört er wieder C")
	check(await until(func(): return g.crews[g.crew_of(who.C)].also.has(nr), 60), "C ist noch einmal umgezogen")
	check(await until(func(): return g.crew_of(who.A) != g.crew_of(who.C), 30), "A ist gegangen")
	await wait(3.0)

func _c(_said: Array) -> void:
	check(await until(func(): return not g.invited.is_empty(), 20) and g.invited.by == "A" and g.invited.name == "Rote Segel", "A lädt ein")
	main.hud.show_crews(true)
	await wait(0.2)
	var panel: CrewPanel = main.hud.crews
	check(panel.call_box.visible and "bekommst du beides zurück" in panel.call_text.text and not panel.ask_box.visible, "sieht, was sich ändert")
	g.srv_accept.rpc_id(1, false)
	check(await until(func(): return g.invited.is_empty(), 5) and mine().name == "C", "lehnt ab")
	main.hud.show_crews(false)
	var isle: int = mine().isle
	var ship := g.ship().id
	await build_floor()
	check(await until(func(): return not things("h_floor").is_empty(), 5), "baut auf der eigenen Insel")
	var wood := g.bag.count("wood")
	check(await until(func(): return not g.invited.is_empty(), 60), "wird noch einmal eingeladen")
	g.srv_accept.rpc_id(1, true)
	check(await until(func(): return mine().get("count", 0) == 2, 10) and mine().isle != isle and mine().also.has(isle), "nimmt an, die eigene Insel kommt mit")
	check(await until(func(): return p.position.distance_to(g.camp) < 5.0, 10) and g.bag.count("wood") == wood and g.bag.count("pistol") == 1, "steht mit dem Rucksack am Strand von A")
	check(g.things.has(ship) and g.things[ship].crew == g.crew_of(g.me) and not g.foreign(g.things[ship]), "das eigene Schiff gehört jetzt beiden")
	await wait(9.0)
	g.srv_quit.rpc_id(1)
	check(await until(func(): return mine().get("count", 0) == 1 and mine().isle == isle, 10) and g.ship() and g.ship().id == ship, "geht und hat Insel und Schiff zurück")
	check(await until(func(): return p.position.distance_to(g.camp) < 5.0 and not things("h_floor").is_empty() and not g.foreign(things("h_floor")[0]), 20), "das Gebaute auch")
	check(await until(func(): return not g.invited.is_empty(), 40), "wird wieder eingeladen")
	g.srv_accept.rpc_id(1, true)
	check(await until(func(): return mine().get("count", 0) == 2, 10), "nimmt wieder an")
	var there: int = mine().isle
	check(await until(func(): return mine().count == 1, 30) and mine().isle == there and mine().also.has(isle), "behält beide Inseln, als A geht")
	await wait(3.0)
