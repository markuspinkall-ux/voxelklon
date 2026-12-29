extends "res://tests/netz.gd"
## Zwei Bündnisse: A fährt in die Seemonster-Zone und kämpft, B sieht, dass sie besetzt ist, und danach, wann sie frei wird.

func _ready() -> void:
	main = get_node("/root/Main")
	Cfg.pid = "test-" + Cfg.player_name
	var a := Cfg.player_name == "A"
	check(await until(func(): return main.game and main.game.ready_to_play and main.game.roster.size() == 2 and main.game.players.has(main.game.me) and not main.game.ships.is_empty(), 40), "beigetreten")
	g = main.game
	p = g.players[g.me]
	p.frozen = true
	var zs := g.zones
	var s: Thing = g.ships.values()[0]
	var b := g.battle
	if a:
		check(await until(func(): return g.aboard(g.me), 10) and Zones.edge(zs.list[0], s.net_pos) > 0.0, "an Bord vor der Zone")
		p.deck = ShipDeck.HELM
		await wait(0.6)
		g.srv_helm.rpc_id(1, true)
		await until(func(): return g.helmsman() == g.me, 5)
		p.bot_wish = Vector3(0, 0, -1)
		check(await until(func(): return zs.asking().get("why", "x") == "", 20), "die Frage kommt")
		await wait(4.0)
		check(Zones.edge(zs.list[0], s.position) > Zones.BOW - 1.0, "ohne Antwort hält das Schiff an")
		zs.answer(true)
	else:
		check(g.crew_of(g.me) != s.crew, "eigenes Bündnis")
		check(zs.state[0].crew == 0, "noch ist die Zone frei")
	check(await until(func(): return zs.state[0].crew == s.crew and zs.beasts.has(0), 40), "beide wissen, wer in der Zone ist")
	if not a:
		s.crew += 100   # so sähe die Frage für das eigene Schiff aus
		check("besetzt" in zs.why(s, zs.list[0]), "B wartet: %s" % zs.why(s, zs.list[0]).replace("\n", " "))
		s.crew -= 100
	check(await until(func(): return zs.beasts.has(0) and zs.beasts[0].mode == Giant.FIGHT, 40), "der Krake taucht auf")
	if a:
		p.bot_wish = Vector3.ZERO
		p.sail = 0.0
	var k: Giant = zs.beasts[0]
	if a:
		for i in 30:   # Breitseiten, bis er dreimal getroffen ist
			b.srv_broadside.rpc_id(1, k.side > 0.0)
			if await until(func(): return k.hp <= k.top - 3, 2.0):
				break
	check(await until(func(): return k.hp <= k.top - 3, 70), "beide sehen dasselbe Leben: %d von %d" % [k.hp, k.top])
	check(await until(func(): return not k.acts.is_empty(), 40), "beide sehen den Arm ausholen")
	if a:
		await wait(1.0)
		g.srv_helm.rpc_id(1, false)
		await wait(0.3)
		get_tree().create_timer(4.0).timeout.connect(func(): get_tree().quit(mini(fails, 1)))
		print("ERGEBNIS A: %d Fehler, geht mitten im Kampf" % fails)
		return
	check(await until(func(): return zs.state[0].crew == 0 and zs.beasts.is_empty(), Zones.LONELY + 40.0), "A ist fort, die Zone wird frei")
	check("wieder frei" in zs.why(s, zs.list[0]) and Zones.edge(zs.list[0], s.net_pos) > 0.0, "das verlassene Schiff liegt vor der Zone")
	print("ERGEBNIS B: %d Fehler" % fails)
	get_tree().quit(mini(fails, 1))
