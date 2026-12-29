extends "res://tests/buendnis.gd"
## A baut einen Speer, holt sich Tinte vom Kraken und hisst eine selbst gestaltete Flagge. B sieht sie sofort und als Mitglied als eigene.

func _ready() -> void:
	main = get_node("/root/Main")
	Cfg.pid = "test-" + Cfg.player_name
	var n := Cfg.player_name
	check(await until(func(): return main.game and main.game.ready_to_play and main.game.roster.size() == (1 if Net.args.has("wieder") else 2) and main.game.players.has(main.game.me), 40), "im Spiel")
	g = main.game
	p = g.players[g.me]
	p.frozen = true
	p.set_physics_process(false)
	for id in g.roster:
		who[g.roster[id].name] = id
	await until(func(): return g.home.state == Terrain.AWAKE and g.waiting.is_empty(), 20)
	var tick := Timer.new()
	tick.timeout.connect(func(): g.srv_state.rpc_id(1, p.position, 0.0, 0.0, 0, 0))
	add_child(tick)
	tick.start(0.05)
	await call("_wieder" if Net.args.has("wieder") else "_" + n.to_lower(), [])
	print("ERGEBNIS %s: %d Fehler" % [n, fails])
	get_tree().quit(mini(fails, 1))

func craft(out: String) -> void:
	for i in Catalog.RECIPES.size():
		if Catalog.RECIPES[i].out == out:
			g.srv_inv.rpc_id(1, "craft", i)
	await until(func(): return g.bag.count(out) > 0, 3)

func slot(item: String) -> int:
	for i in Inv.BAR:
		if g.bag.item_at(i) == item:
			return i
	return 0

func _mine_only(type: String) -> Array:
	return things(type).filter(func(t): return g.isle_of(t.position) == g.home)

## Nach einem Neustart des Servers, A ist allein und hat kein Schiff
func _wieder(_said: Array) -> void:
	check(mine().name == "Seeteufel" and mine().flag.sign == 3 and mine().count == 1 and g.ship() == null, "Name und Flagge sind noch da")
	check(await until(func(): return g.flags.has(mine().isle), 10) and g.flag_of(g.crew_of(g.me)) != null, "sie weht wieder")
	await build_floor()
	check(await until(func(): return not things("h_floor").is_empty() and g.flags[mine().isle].base == things("h_floor")[0].position, 10), "und zieht zum neuen Haus um")
	check(g.flags[mine().isle].position.distance_to(things("h_floor")[0].position) < 14.0, "dort steht sie %.1f m daneben" % g.flags[mine().isle].position.distance_to(things("h_floor")[0].position))

func _a(_said: Array) -> void:
	var design := {"ground": 7, "sign": 3, "ink": 5, "named": true, "paint": PackedByteArray()}
	g.srv_flag.rpc_id(1, design)
	await wait(1.0)
	check(mine().get("flag", {}).is_empty(), "ohne Tinte keine Flagge")
	for e in [["tuft", "grass", 3], ["bamboo", "bamboo", 1]]:
		while g.bag.count(e[1]) < e[2]:
			var t: Thing = _mine_only(e[0])[0]
			await go(t.position + Vector3(1.0, 0.2, 0))
			g.srv_hit.rpc_id(1, t.id, 0)
			await wait(0.35)
	var s: Thing = _mine_only("p_stone")[0]
	await go(s.position)
	g.srv_use.rpc_id(1, s.id, 0)
	await until(func(): return g.bag.count("stone") > 0, 3)
	await craft("rope")
	await craft("spear")
	check(g.bag.count("spear") == 1, "Speer gebaut")
	var end := Time.get_ticks_msec() + 70000
	while g.bag.count("ink") == 0 and Time.get_ticks_msec() < end:
		var list := g.fishes.values().filter(func(f): return f.kind == "kraken" and g.isle_of(f.position) == g.home)
		if list.is_empty():
			await wait(0.2)
			continue
		p.position = list[0].position + Vector3(1.6, 0.4, 0)
		await wait(0.15)
		g.srv_stab.rpc_id(1, list[0].id, slot("spear"))
		await wait(0.2)
	check(g.bag.count("ink") > 0, "Tinte vom Kraken")
	var f := FlagPanel.new()
	f.dots.resize(FlagFace.W * FlagFace.H)
	f.stroke(Vector2(20, 20), Vector2(200, 60))
	design.paint = FlagFace.pack(f.dots)
	f.free()
	g.srv_flag.rpc_id(1, design)
	check(await until(func(): return mine().get("flag", {}) == design, 5) and g.bag.count("ink") == 0, "eigene Flagge gehisst, die Tinte ist verbraucht")
	check(await until(func(): return g.flags.has(mine().isle), 5) and mine().count == 1, "sie weht, obwohl A allein ist")
	g.srv_rename.rpc_id(1, "B")
	g.srv_rename.rpc_id(1, "Kraken")
	check(await until(func(): return mine().name == "Kraken", 5), "allein umbenannt, der Name von B war vergeben")
	g.srv_invite.rpc_id(1, who.B, "b")
	await wait(1.0)
	check(g.sent.is_empty(), "auch einladen geht nicht unter fremdem Namen")
	g.srv_invite.rpc_id(1, who.B, "")
	check(await until(func(): return not g.sent.is_empty(), 5), "B ist eingeladen")
	g.srv_rename.rpc_id(1, "Tintenfische")
	check(await until(func(): return mine().count == 2, 20) and mine().name == "Tintenfische", "B gehört dazu, der neue Name bleibt")
	check(await until(func(): return mine().name == "Seeteufel", 20), "B hat das Bündnis umbenannt")
	check(await until(func(): return mine().count == 1, 20) and mine().name == "Seeteufel", "B geht, der Name bleibt")
	await wait(2.0)

func _b(_said: Array) -> void:
	var c := g.crew_of(who.A)
	check(await until(func(): return not g.crews[c].get("flag", {}).is_empty(), 120) and g.crews[c].flag.sign == 3 and g.crews[c].flag.paint.size() > 20, "sieht die Flagge von A")
	await go(g.crews[c].camp + Vector3.UP * 0.3)
	check(await until(func(): return g.flags.has(g.crews[c].isle), 20) and g.flags[g.crews[c].isle].foe and g.flag_of(c) != null, "sie weht auf der Insel von A")
	check(await until(func(): return not g.invited.is_empty(), 60) and g.invited.name in ["Kraken", "Tintenfische"], "wird eingeladen")
	check(await until(func(): return g.invited.get("name", "") == "Tintenfische", 5), "die Einladung zeigt den neuen Namen")
	g.srv_rename.rpc_id(1, "Landratten")
	await until(func(): return mine().name == "Landratten", 5)
	var old: int = mine().isle
	g.srv_accept.rpc_id(1, true)
	check(await until(func(): return mine().get("count", 0) == 2, 10) and mine().flag.sign == 3, "hat jetzt dieselbe Flagge")
	check(await until(func(): return g.flags.has(mine().isle) and not g.flags[mine().isle].foe, 10) and mine().also.has(old), "sie gehört jetzt beiden")
	g.srv_rename.rpc_id(1, "Seeteufel")
	check(await until(func(): return mine().name == "Seeteufel", 5) and mine().flag.sign == 3 and mine().also.has(old), "darf umbenennen, Flagge und Inseln bleiben")
	await wait(2.0)
	g.srv_quit.rpc_id(1)
	check(await until(func(): return mine().isle == old and mine().count == 1, 10) and mine().name == "Landratten", "geht und heißt wieder „%s“" % mine().name)
	await wait(1.0)
