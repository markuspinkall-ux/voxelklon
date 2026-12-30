extends "res://tests/schiff.gd"
## A steuert aufs offene Meer, dort greift ein Feind an. B steht unter Deck an der Kanone und dichtet die Lecks ab.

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
	var s := g.big
	var b := g.battle
	await wait(0.5)
	p.position = g.isle_of(s.position).coast_at(PI / 2 - s.rotation.y, -2.0) + Vector3.UP * 0.2
	await wait(0.6)
	g.srv_use.rpc_id(1, s.id, 0)
	ok = await until(func(): return s.data.aboard.size() == 2 and g.aboard(g.me), 15)
	check(ok and s.data.guns.size() == 6, "an Bord, sechs Kanonen stehen")
	if Cfg.player_name == "A":
		p.deck = ShipDeck.HELM
		await wait(0.5)
		g.srv_helm.rpc_id(1, true)
		await until(func(): return g.helmsman() == g.me, 5)
		p.bot_wish = Vector3(0, 0, -1)
		ok = await until(func(): return not b.raiders.is_empty(), 60)
		check(ok, "ein Feind kommt")
		p.bot_wish = Vector3(0, 0, 1)
		b.srv_broadside.rpc_id(1, false)
		await wait(0.5)
		check(ShipDeck.GUNS.size() == 6 and not [0, 1, 2, 3, 4, 5].any(func(i): return ShipDeck.GUNS[i].x < 0 and b.loading.has("%d/%d" % [s.id, i])), "mit Mannschaft keine Breitseite vom Steuer")
	else:
		await _stand(ShipDeck.STORE + Vector3(0, 0, 0.9))
		b.srv_store.rpc_id(1, "out", 1)
		check(await until(func(): return g.bag.count("wood") == 40, 5), "Holz aus der Vorratskiste")
		b.srv_store.rpc_id(1, "out", 0)
		check(await until(func(): return g.bag.count("ball") == 20, 5), "Kugeln aus der Vorratskiste")
		for i in Inv.PACK:
			if g.bag.item_at(i) in ["ball","wood"]:
				b.srv_store.rpc_id(1,"in",i)
		check(await until(func(): return Battle.supplies(s,"ball")==20 and Battle.supplies(s,"wood")==40,5),"Kugeln und Holz wieder eingelagert")
		check(await until(func(): return not b.raiders.is_empty(), 60), "ein Feind kommt")
		await _stand(Vector3(1.1, ShipDeck.HOLD, ShipDeck.GUNS[2].z))
		b.srv_gun.rpc_id(1, 2, 0.0, 0.1)
		check(await until(func(): return Battle.supplies(s,"ball") == 19, 5), "von Hand gefeuert")
	if Cfg.player_name == "A":
		ok = await until(func(): return b.loading.has("%d/2" % s.id), 20)
		check(ok, "der Schuss des anderen ist zu sehen")
	ok = await until(func(): return not s.data.get("leaks", []).is_empty(), 80)
	check(ok and await until(func(): return s.data.get("water", 0.0) > 0.0, 5), "getroffen, Wasser dringt ein")
	if Cfg.player_name == "B" and ok:
		var at: Vector3 = s.data.leaks[0]
		await _stand(Vector3(signf(at.x) * 1.6, ShipDeck.HOLD, at.z))
		b.srv_patch.rpc_id(1)
	if Cfg.player_name == "B":
		check(await until(func(): return Battle.supplies(s,"wood") == 40 - Battle.PATCH, 5), "ein Leck abgedichtet")
	await wait(5.0)
	print("ERGEBNIS %s: %d Fehler" % [Cfg.player_name, fails])
	get_tree().quit(mini(fails, 1))

func _stand(at: Vector3) -> void:
	p.deck = at
	await wait(0.5)
