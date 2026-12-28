extends "res://tests/netz.gd"
## Drei Mitspieler, zwei Bündnisse: A und B gründen je eines, C fragt bei A an, plündert mit A bei B und wechselt dann zu B.

func _ready() -> void:
	main = get_node("/root/Main")
	Cfg.pid = "test-" + Cfg.player_name
	var n := Cfg.player_name
	check(await until(func(): return main.game and main.game.lobby, 30), "wählt zuerst ein Bündnis")
	g = main.game
	if n == "C":
		await until(func(): return g.crews.size() == 2 and g.crews.values().all(func(c): return c.on == 1), 30)
		check(g.crews.size() == 2, "sieht zwei Bündnisse")
		var said := []
		g.answered.connect(func(t): said.append(t))
		g.srv_ask.rpc_id(1, _crew("Crew A"))
		await until(func(): return said.size() == 2, 20)
		check(said.size() == 2 and "abgelehnt" in said[1] and g.lobby, "erst abgelehnt")
		g.srv_ask.rpc_id(1, _crew("Crew A"))
	else:
		if n == "B":
			await until(func(): return g.crews.size() == 1, 20)
		g.srv_found.rpc_id(1, "Crew " + n)
	check(await until(func(): return g.ready_to_play and g.roster.size() == 3, 50 if n != "A" else 1) or n == "A", "spielt mit")
	if n == "A":
		for yes in [false, true]:
			await until(func(): return not g.asks.is_empty(), 30)
			check(g.asks.values() == ["C"], "C fragt an")
			g.srv_reply.rpc_id(1, g.asks.keys()[0], yes)
			await until(func(): return g.asks.is_empty(), 5)
		await until(func(): return g.roster.size() == 3, 20)
	p = g.players[g.me]
	p.frozen = true
	p.set_physics_process(false)
	var who := {}
	for id in g.roster:
		who[g.roster[id].name] = id
	check(g.crew_of(who.A) == g.crew_of(who.C) and g.crew_of(who.A) != g.crew_of(who.B), "A und C gehören zusammen, B nicht")
	check(g.crews[_crew("Crew A")].count == 2 and g.home == g.isles[g.crews[g.crew_of(g.me)].isle] and (n == "B") == (g.home != g.terrain), "Heimat ist „%s“" % g.isle_name(g.home))
	check(await until(func(): return g.home.state == Terrain.AWAKE and g.waiting.is_empty(), 20) and p.position.distance_to(g.camp) < 4.0 and p.position.y > g.height(p.position.x, p.position.z) - 0.1, "steht am eigenen Strand")
	var tick := Timer.new()
	tick.timeout.connect(func(): g.srv_state.rpc_id(1, p.position, 0.0, 0.0, 0, 0))
	add_child(tick)
	tick.start(0.05)
	await wait(2.0)
	var foe: Terrain = g.isles[g.crews[_crew("Crew B")].isle]
	if n == "B":
		var said := []
		g.message.connect(func(t, _c): said.append(t))
		# Boot aus dem Rucksack aufstellen kann B nicht so schnell, ein Boden aus Treibholz genügt
		for t in things("p_wood").filter(func(o): return g.isle_of(o.position) == foe):
			if g.bag.count("wood") >= 4:
				break
			await go(t.position)
			g.srv_use.rpc_id(1, t.id, 0)
			await wait(0.2)
		var done := false
		for r in [15.0, 25.0, 35.0]:
			for k in 24:
				var q: Vector2 = foe.mid + Vector2.from_angle(k * TAU / 24) * r
				var at := Vector3(q.x, foe.height(q.x, q.y) + 0.4, q.y)
				if not done and g.check_place("h_floor", at, 0.0, 0, at + Vector3(2.4, 0, 0)) == "":
					done = true
					await go(at + Vector3(2.4, 0, 0))
					g.srv_place.rpc_id(1, "h_floor", at, 0.0, 0, 0)
		check(await until(func(): return not things("h_floor").is_empty(), 5), "baut auf der eigenen Insel")
		check(await until(func(): return things("h_floor").is_empty(), 60), "der Boden wird eingeschlagen")
		check(said.any(func(t): return t.begins_with("Alarm")), "wird gewarnt")
		await until(func(): return not g.asks.is_empty(), 40)
		g.srv_reply.rpc_id(1, g.asks.keys()[0] if not g.asks.is_empty() else 0, true)
		check(await until(func(): return g.crew_of(who.C) == g.crew_of(who.B), 10), "nimmt C auf")
	elif n == "C":
		check(await harvest("tuft", "grass", 6, 5) and await harvest("bamboo", "bamboo", 1, 5), "Gras und Bambus")
		for t in things("p_stone"):
			if g.bag.count("stone") >= 2:
				break
			await go(t.position)
			g.srv_use.rpc_id(1, t.id, 0)
			await wait(0.2)
		for out in ["rope", "rope", "pick"]:
			for r in Catalog.RECIPES.size():
				if Catalog.RECIPES[r].out == out:
					g.srv_inv.rpc_id(1, "craft", r)
			await wait(0.3)
		check(g.bag.count("pick") == 1, "Spitzhacke gemacht")
		await go(g.crews[_crew("Crew B")].camp + Vector3.UP * 0.3)
		check(await until(func(): return foe.state == Terrain.AWAKE and foe.seen and not things("h_floor").is_empty(), 20), "betritt die fremde Insel")
		var f: Thing = things("h_floor")[0]
		check(g.foreign(f), "der Boden gehört den anderen")
		await go(f.position + Vector3(2.4, 0, 0))
		var pick := 0
		while g.bag.item_at(pick) != "pick":
			pick += 1
		for i in 12:
			if g.things.has(f.id if is_instance_valid(f) else 0):
				g.srv_hit.rpc_id(1, f.id, pick)
				await wait(0.4)
		check(not is_instance_valid(f) and g.bag.count("wood") == 2, "Boden eingeschlagen, %d Holz erbeutet" % g.bag.count("wood"))
		g.srv_ask.rpc_id(1, _crew("Crew B"))
		check(await until(func(): return g.home == foe and p.position.distance_to(g.camp) < 5.0, 20), "wechselt zu B")
		check(g.bag.count("pick") == 1, "der Rucksack kommt mit")
	check(await until(func(): return g.crews[_crew("Crew A")].count == 1 and g.crews[_crew("Crew B")].count == 2, 70), "am Ende hat B zwei Mitglieder")
	await wait(1.5)
	print("ERGEBNIS %s: %d Fehler" % [n, fails])
	get_tree().quit(mini(fails, 1))

func _crew(cname: String) -> int:
	for c in g.crews:
		if g.crews[c].name == cname:
			return c
	return 0
