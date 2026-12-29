extends "res://tests/buendnis.gd"
## A gräbt auf der eigenen Insel. B kommt später dorthin, sieht die alten Löcher, sieht neue sofort und gräbt mit.
## Die Spaten gibt der Server aus, siehe graben_server.gd.

func _ready() -> void:
	main = get_node("/root/Main")
	Cfg.pid = "test-" + Cfg.player_name
	var n := Cfg.player_name
	check(await until(func(): return main.game and main.game.ready_to_play and main.game.roster.size() == 2 and main.game.players.has(main.game.me), 40), "im Spiel")
	g = main.game
	p = g.players[g.me]
	p.frozen = true
	p.set_physics_process(false)
	for id in g.roster:
		who[g.roster[id].name] = id
	await until(func(): return g.home.state == Terrain.AWAKE and g.waiting.is_empty() and g.bag.count("shovel") == 1, 20)
	var tick := Timer.new()
	tick.timeout.connect(func(): g.srv_state.rpc_id(1, p.position, 0.0, 0.0, 0, 0))
	add_child(tick)
	tick.start(0.05)
	await call("_" + n.to_lower(), [])
	print("ERGEBNIS %s: %d Fehler" % [n, fails])
	get_tree().quit(mini(fails, 1))

func isle_a() -> Terrain:
	return g.isles[g.crews[g.crew_of(who.A)].isle]

## Zwei freie Stellen auf der Wiese von A, auf beiden Rechnern dieselben
func spots() -> Array:
	var t := isle_a()
	var out := []
	for i in 4000:
		var q := t.mid + Vector2.from_angle(i * 2.4) * (5.0 + i * 0.012)
		var y := t.ground(q.x, q.y)
		if y > 2.2 and out.all(func(o): return o.distance_to(Vector3(q.x, y, q.y)) > 9.0) and not t.at_mouth(q.x, q.y, 6.0) \
				and things("palm").all(func(o): return Vector2(o.position.x - q.x, o.position.z - q.y).length() > 3.0) and g.rooted(Vector3(q.x, y, q.y)).all(func(k): return Pits.gap(k, q - t.mid) > 2.5):
			out.append(Vector3(q.x, y, q.y))
			if out.size() == 2:
				break
	return out

func stab(at: Vector3) -> void:
	g.srv_dig.rpc_id(1, g.at(at.x, at.z), 0)
	await wait(0.6)

func deep(at: Vector3) -> float:
	return isle_a().pits.at(at.x - isle_a().mid.x, at.z - isle_a().mid.y)

func _a(_said: Array) -> void:
	var s := spots()
	await go(s[0] + Vector3(0.4, 0.3, 0))
	for i in 3:
		await stab(s[0])
	check(absf(deep(s[0]) - 0.66) < 0.03 and g.bag.count("earth") == 3, "A gräbt, das Loch ist %.2f m tief" % deep(s[0]))
	await go(s[1] + Vector3(0.4, 0.3, 0))
	check(await until(func(): return g.players[who.B].net_pos.distance_to(s[1]) < 5.0, 60), "B ist da")
	await wait(1.0)
	for i in 2:
		await stab(s[1])
	check(await until(func(): return deep(s[1]) > 0.8, 15), "sieht, wie B weitergräbt: %.2f m" % deep(s[1]))
	await wait(1.0)
	print("PRUEFSUMME ", hash(isle_a().pits.pack()))
	await wait(2.0)

func _b(_said: Array) -> void:
	await wait(5.0)
	var c: Vector3 = g.crews[g.crew_of(who.A)].camp
	await go(c + Vector3.UP * 0.3)
	check(await until(func(): return isle_a().state == Terrain.AWAKE and g.waiting.is_empty(), 20), "auf der Insel von A")
	var s := spots()
	check(absf(deep(s[0]) - 0.66) < 0.03, "sieht das alte Loch, %.2f m tief" % deep(s[0]))
	await go(s[1] + Vector3(-0.4, 0.3, 0))
	check(await until(func(): return deep(s[1]) > 0.4, 20), "sieht das neue Loch von A sofort, %.2f m tief" % deep(s[1]))
	await wait(0.8)
	for i in 2:
		await stab(s[1])
	check(deep(s[1]) > 0.8 and g.bag.count("earth") == 2, "gräbt selbst weiter, %.2f m" % deep(s[1]))
	await wait(1.0)
	print("PRUEFSUMME ", hash(isle_a().pits.pack()))
