extends "res://tests/netz.gd"
## Zwei Mitspieler auf einem Einmaster: A steuert zur nächsten Insel, B fährt mit und bringt das Schiff weiter.

func _ready() -> void:
	main = get_node("/root/Main")
	Cfg.pid = "test-" + Cfg.player_name
	await enlist()
	var ok := await until(func(): return main.game and main.game.ready_to_play and main.game.roster.size() == 2 and main.game.big, 40)
	check(ok, "beigetreten, das Schiff steht bereit")
	if not ok:
		return get_tree().quit(1)
	g = main.game
	p = g.players[g.me]
	p.frozen = true
	var other: Player = g.players.values().filter(func(o): return o != p)[0]
	var lead := Cfg.player_name == "A"
	var s := g.big
	await wait(0.5)
	p.position = g.isle_of(s.position).coast_at(PI / 2 - s.rotation.y, -2.0) + Vector3.UP * 0.2
	await wait(0.6)
	g.srv_use.rpc_id(1, s.id, 0)
	await until(func(): return g.aboard(g.me), 10)
	p.deck = ShipDeck.HELM
	if not lead:
		await until(func(): return g.helmsman() != 0, 10)
	else:
		await wait(0.5)
		g.srv_helm.rpc_id(1, true)
		await until(func(): return g.helmsman() == g.me, 5)
	ok = await until(func(): return s.data.aboard.size() == 2 and g.aboard(g.me), 10)
	check(ok and (g.helmsman() == g.me) == lead, "an Bord, %s steuert" % ("A" if lead else "nicht B"))
	var front := s.to_global(Vector3(0, 0, 150))
	var t: Terrain = g.isles[1]
	for o in g.isles.slice(2,Isles.COUNT+1):
		if o.from_mid(front) < t.from_mid(front):
			t = o
	var start := s.position
	if lead:
		await _steer(t, 220.0)
		check(s.position.distance_to(start) > 40.0, "%d m gefahren" % s.position.distance_to(start))
		p.bot_wish = Vector3(0, 0, 1)
		await until(func(): return p.sail <= 0.0, 4)
		p.bot_wish = Vector3.ZERO
		await until(func(): return absf(p.way) < 0.1, 8)
		g.srv_helm.rpc_id(1, false)
		ok = await until(func(): return g.helmsman() != 0 and g.helmsman() != g.me, 15)
		check(ok, "Steuer übergeben")
		start = s.position
		ok = await until(func(): return s.position.distance_to(start) > 30.0, 30)
		check(ok and p.position.distance_to(s.to_global(p.deck)) < 0.1, "fährt jetzt bei B mit")
	else:
		g.srv_helm.rpc_id(1, true)
		await wait(0.4)
		check(g.helmsman() != g.me, "Steuer ist besetzt")
		p.rotation.y = s.rotation.y
		p.bot_wish = Vector3(0, 0, -0.5)   # an Deck umhergehen
		var from := p.deck
		await wait(1.5)
		p.bot_wish = Vector3.ZERO
		check(p.deck.distance_to(from) > 0.05, "geht während der Fahrt an Deck")
		var jerk := 0.0
		var was := s.position
		for i in 60:
			await get_tree().process_frame
			jerk = maxf(jerk, s.position.distance_to(was))
			was = s.position
		check(jerk < 2.0, "das Schiff fährt gleichmäßig, höchstens %.2f m je Bild" % jerk)
		ok = await until(func(): return g.helmsman() == 0, 95)
		check(ok and s.position.distance_to(start) > 40.0, "mitgefahren, %d m" % s.position.distance_to(start))
		p.deck = ShipDeck.HELM
		await wait(0.5)
		g.srv_helm.rpc_id(1, true)
		ok = await until(func(): return g.helmsman() == g.me, 5)
		check(ok, "am Steuer")
		await _steer(t, 20.0)
		p.bot_wish = Vector3.ZERO
	ok = await until(func(): return t.state == Terrain.AWAKE and g.waiting.is_empty() and absf(s.net_speed) < 0.1, 30)
	check(ok, "„%s“ ist aufgewacht" % t.form.name)
	await wait(1.0)
	print("PRUEFSUMME ", hash(t.pack().h), " ", g.things.values().filter(func(o): return g.isle_of(o.position) == t and o.type != "ship").size())
	g.srv_ashore.rpc_id(1)
	ok = await until(func(): return not g.aboard(g.me), 5)
	await wait(0.3)
	p.position = t.coast_at(t.angle_of(p.position), -3.0) + Vector3.UP * 0.3
	check(ok and await until(func(): return t.seen, 5), "von Bord gegangen und Insel entdeckt")
	check(await until(func(): return g.crabs.values().any(func(c): return c.isle == t), 5), "Krabben der Insel sind zu sehen")
	await wait(1.0)
	check(is_instance_valid(other) and other.net_pos.distance_to(p.position) < 60.0, "der andere ist in der Nähe")
	# A ertrinkt vor der fremden Insel und wacht zu Hause auf, das Schiff bleibt, wo es war
	var one := p if lead else other
	var berth := s.position
	await wait(3.0)   # der andere prüft noch
	var under := t.coast_at(0.0, 30.0)
	ok = await until(func():
		if lead and p.hp > 0.0:
			p.position = under   # sonst treibt man von selbst nach oben
		return one.hp < 0.0, 75)
	check(ok, "A ist ertrunken")
	check(await until(func(): return one.hp > 0.0 and g.home.from_mid(one.position) < 150.0, 20), "A wacht zu Hause auf")
	await wait(2.0)
	check(g.big == s and g.things.has(s.id) and s.position.distance_to(berth) < 0.5 and s.position.distance_to(one.position) > 300.0, "Das Schiff liegt noch dort, %d m weit weg" % s.position.distance_to(one.position))
	# Und holt es mit dem Fischerboot: Der Server lässt es jetzt aufs offene Meer
	if lead:
		await harvest("tuft", "grass", 3, 0)
		g.srv_inv.rpc_id(1, "craftall", 0)
		for w in things("p_wood"):
			if g.bag.count("wood") >= 5:
				break
			if g.terrain.from_mid(w.position) < 100.0:
				await go(w.position)
				g.srv_use.rpc_id(1, w.id, 0)
				await wait(0.2)
		g.srv_inv.rpc_id(1, "craft", range(Catalog.RECIPES.size()).filter(func(r): return Catalog.RECIPES[r].out == "boat")[0])
		check(await until(func(): return g.bag.count("boat") == 1, 5), "Fischerboot gemacht")
		var out := Vector2(berth.x, berth.z).normalized()
		var q: Vector2 = out * (g.terrain.shore(out.angle()) + 9.0)
		await go(Vector3(q.x - out.x * 4.0, 0, q.y - out.y * 4.0))
		for i in Inv.BAR:
			if g.bag.item_at(i) == "boat":
				g.srv_place.rpc_id(1, "boat", Vector3(q.x, 0, q.y), atan2(-out.x, -out.y), 0, i)
		await until(func(): return g.boats.size() == 1, 5)
		g.srv_use.rpc_id(1, g.boats.keys()[0], 0)
		await until(func(): return g.boat_of(g.me) != null, 5)
		p.bot_wish = Vector3(0, 0, -1)
	ok = await until(func(): return g.boats.size() == 1 and g.terrain.from_mid(g.boats.values()[0].net_pos if not lead else g.boats.values()[0].position) > Catalog.BOAT_LIMIT + 30.0, 60)
	await wait(0.5)
	check(ok and one.position.distance_to(g.boats.values()[0].position) < 4.0, "A rudert übers offene Meer zum Schiff")
	await wait(4.0)   # der andere prüft noch
	print("ERGEBNIS %s: %d Fehler" % [Cfg.player_name, fails])
	get_tree().quit(mini(fails, 1))

func _steer(t: Terrain, stop: float) -> void:
	var s := g.big
	p.bot_wish = Vector3(0, 0, -1)
	await wait(3.0)
	var end := Time.get_ticks_msec() + 75000
	while Time.get_ticks_msec() < end and t.from_mid(s.position) > stop:
		var off := angle_difference(s.rotation.y, atan2(t.mid.x - s.position.x, t.mid.y - s.position.z))
		p.bot_wish = Vector3(-clampf(off * 3.0, -1.0, 1.0), 0, -1.0)
		await wait(0.1)
		if p.way == 0.0 and t.from_mid(s.position) < 110.0:
			break
