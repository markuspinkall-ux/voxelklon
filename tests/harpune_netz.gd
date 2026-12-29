extends "res://tests/netz.gd"
## A erlegt mit der Harpune einen Hai, B sieht die Harpune und das Ende des Hais. Siehe harpune.sh

func _ready() -> void:
	main = get_node("/root/Main")
	Cfg.pid = "test-" + Cfg.player_name
	await enlist()
	var ok := await until(func(): return main.game and main.game.ready_to_play and main.game.roster.size() == 2, 40)
	check(ok, "beigetreten")
	if not ok:
		return get_tree().quit(1)
	g = main.game
	p = g.players[g.me]
	p.frozen = true
	p.set_physics_process(false)
	await until(func(): return g.bag.count("harpoon") == 1, 5)
	var nr := range(Inv.BAR).filter(func(i): return g.bag.item_at(i) == "harpoon")
	check(nr.size() == 1, "hat eine Harpune")
	var slot: int = nr[0] if Cfg.player_name == "A" else 0
	var tick := Timer.new()
	tick.timeout.connect(func(): g.srv_state.rpc_id(1, p.position, 0.0, 0.0, slot, 0))
	add_child(tick)
	tick.start(0.05)
	var other: Player = g.players.values().filter(func(o): return o != p)[0]
	var sharks := func() -> Array: return g.fishes.values().filter(func(f): return f.kind == "shark")
	check(await until(func(): return sharks.call().size() == 2, 10), "sieht zwei Haie")
	if Cfg.player_name == "B":
		check(await until(func(): return other.flags & 2 != 0, 15), "sieht die Harpune des anderen")
		check(await until(func(): return sharks.call().size() == 1, 50), "sieht, wie der Hai stirbt")
		check(g.bag.count("shark_raw") == 0, "das Steak bekommt nur der Schütze")
	else:
		await wait(1.0)
		var id: int = sharks.call()[0].id
		var shots := 0
		while g.fishes.has(id) and shots < 6:
			var at: Vector3 = g.fishes[id].position
			p.position = at + Vector3(0, 3.0, 9.0)
			await wait(0.3)
			at = g.fishes[id].position
			g.srv_harpoon.rpc_id(1, slot, p.position + Vector3.UP * Player.EYE, at, id)
			shots += 1
			await wait(Catalog.HARPOON_LOAD + 0.1)
		check(shots == 2, "Hai nach %d Treffern erlegt" % shots)
		check(await until(func(): return g.bag.count("shark_raw") == 1, 5), "Haifischsteak im Rucksack")
	await wait(1.0)
	print("ERGEBNIS %s: %d Fehler" % [Cfg.player_name, fails])
	get_tree().quit(mini(fails, 1))
