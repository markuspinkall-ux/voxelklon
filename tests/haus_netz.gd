extends "res://tests/buendnis.gd"
## Passstück und Lehm auf einem Server. Der Server stellt zwei Wände mit Spalt auf, A schließt ihn, B kommt später dazu
## und muss dieselbe Form sehen. Nach dem Neustart (--zurueck) steht alles noch da.

func _ready() -> void:
	main = get_node("/root/Main")
	if Net.dedicated:
		g = main.game
		if not Net.args.has("zurueck"):
			_host()
		return
	Cfg.pid = "test-" + Cfg.player_name
	check(await until(func(): return main.game and main.game.ready_to_play and main.game.players.has(main.game.me), 40), "im Spiel")
	g = main.game
	p = g.players[g.me]
	p.frozen = true
	p.set_physics_process(false)
	await until(func(): return g.home.state == Terrain.AWAKE and g.waiting.is_empty(), 20)
	var tick := Timer.new()
	tick.timeout.connect(func(): g.srv_state.rpc_id(1, p.position, 0.0, 0.0, 0, 0))
	add_child(tick)
	tick.start(0.05)
	await call("_" + Cfg.player_name.to_lower(), [])
	print("ERGEBNIS %s: %d Fehler" % [Cfg.player_name, fails])
	get_tree().quit(mini(fails, 1))

func _host() -> void:
	while g.roster.is_empty() or not g.stats.has(g.roster.keys()[0]):
		await get_tree().process_frame
	var id: int = g.roster.keys()[0]
	var c: int = g.stats[id].crew
	var o: Vector3 = g.crews[c].camp + Vector3(0, 6.0, 0)
	for x in [0.0, 4.1]:
		var f := g._spawn("h_floor", o + Vector3(x, 0, -1.5), 0.0, 0, 1.0, null, c)
		g._spawn("h_wall", o + Vector3(x, 0.1, 0), 0.0, f, 1.0, null, c)
	g.stats[id].inv.add("wood", 10)
	g.stats[id].inv.add("clay", 10)
	g.stats[id].inv.add("stone", 10)
	g._send_inv(id)

func piece() -> Array:
	return g.things.values().filter(func(t): return t.type == "h_wall" and Fit.fitted(t))

func _a(_said: Array) -> void:
	check(await until(func(): return things("h_wall").size() == 2 and g.bag.count("wood") == 10, 20), "zwei Wände mit Spalt")
	var w: Thing = things("h_wall")[0]
	var o := w.position + Vector3.DOWN * 0.1
	await go(o + Vector3(2.05, 0, 3.0))
	var from := o + Vector3(2.05, 1.6, 3.0)
	var s := Building.aim(g, "h_wall", from, Vector3.FORWARD, from, 0.0, 7.0)
	check(s.has("seed") and Fit.width(s.fit) > 1.0, "die Lücke ist erkannt")
	g.srv_place.rpc_id(1, s.type, s.pos, s.yaw, s.parent, 0, s.seed)
	check(await until(func(): return piece().size() == 1, 5) and g.bag.count("wood") == 8, "Passstück steht, 2 Holz bezahlt")
	check(piece()[0].data.fit == s.fit, "der Server hat dieselbe Form berechnet")
	g.srv_place.rpc_id(1, s.type, s.pos, s.yaw, s.parent, 0, s.seed)
	await wait(1.0)
	check(piece().size() == 1 and g.bag.count("wood") == 8, "ein zweites Mal geht nicht")
	var c := Building.cover(g, Catalog.CLAYS, from, piece()[0])
	g.srv_place.rpc_id(1, c.type, c.pos, c.yaw, c.parent, 0)
	check(await until(func(): return things("h_clay").size() == 1, 5) and Fit.fitted(things("h_clay")[0]), "Lehm davor, im selben Umriss")
	c = Building.cover(g, ["h_stone_low"], from, w)
	g.srv_place.rpc_id(1, c.type, c.pos, c.yaw, c.parent, 0)
	check(await until(func(): return things("h_stone_low").size() == 1, 5), "halbhohe Steinwand an der ganzen Wand")
	print("FORM ", piece()[0].data.fit, piece()[0].position)
	await wait(1.0)

func _b(_said: Array) -> void:
	await go(g.crews.values()[0].camp + Vector3.UP * 6.3)
	check(await until(func(): return piece().size() == 1, 20), "sieht das Passstück")
	if fails == 0:
		print("FORM ", piece()[0].data.fit, piece()[0].position)
