extends "res://tests/ofen.gd"
## Holzkiste an Land und unter Deck, und was nach einigen Schlägen kaputtgeht.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/kiste.gd

func smash(id: int, tool: String) -> int:
	var n := 0
	while g.things.has(id) and n < 120:
		n += 1
		g.stats[1].hit_t = 0.0
		g.srv_hit(id, hold(tool) if tool != "" else 5)
	return n

func only(type: String) -> Array:
	return all(func(t): return t.type == type)

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.big):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	p.frozen = true
	g.save_path = ""
	await wait(0.3)
	for c in g.crabs.values():
		c.queue_free()
	g.crabs.clear()
	await _land()
	await _break()
	await _deck()
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))

func _flat() -> Vector3:
	for i in 4000:
		var b := g.terrain.coast_at(i * 0.37, -14.0 - (i % 13))
		b.y = Building._ground(g, b, 0.0)[1] + 0.02
		if Building.check(g, "h_floor", b, 0.0, 0, b) == "" and g.things.values().all(func(t): return t.def.kind in ["pickup"] or t.def.has("soft") or t.position.distance_to(b) > 5.0):
			return b
	return Vector3.ZERO

var site := Vector3.ZERO

func _land() -> void:
	have({"wood": 16, "ore": 3})
	craft("box")
	check(inv().count("box") == 1 and inv().count("wood") == 1 and inv().count("ore") == 0, "Holzkiste aus 15 Holz und 3 Erz")
	site = _flat()
	put(site + Vector3(0, 0.2, 1.8))
	await wait(0.2)
	g.srv_place("box", site, 0.0, 0, hold("box"))
	check(only("box").size() == 1 and inv().count("box") == 0, "Sie steht")
	var box: Thing = only("box")[0]
	have({"stone": 40, "gold": 7, "finger": 1})
	for i in 3:
		g.srv_box(box.id, "in", i)
	check(inv().count("stone") == 0 and inv().count("gold") == 0 and inv().count("finger") == 1 and box.data[0] == ["stone", 40] and box.data[1] == ["gold", 7], "Stein und Gold liegen darin, Arnis Wurstfinger nicht")
	g.srv_box(box.id, "out", 0)
	check(inv().count("stone") == 40 and box.data[0] == null, "Stein wieder herausgeholt")
	g.srv_box(box.id, "out", 77)
	g.srv_box(box.id, "in", -3)
	g.srv_box(999999, "out", 0)
	g.srv_demolish(box.id)
	check(g.things.has(box.id), "Eine volle Kiste lässt sich nicht einpacken")
	put(site + Vector3(0, 0.2, 12.0))
	g.srv_box(box.id, "out", 1)
	check(inv().count("gold") == 0, "Von weitem kommt man nicht heran")
	put(site + Vector3(0, 0.2, 1.8))
	have({"pick": 1})
	var n := smash(box.id, "pick")
	var gold := all(func(t): return t.type == "p_gold" and t.position.distance_to(site) < 2.0)
	check(n == Game.TOUGH.box and gold.size() == 1 and gold[0].hp == 7.0 and inv().count("wood") == 7 and inv().count("ore") == 1, "Nach %d Schlägen kaputt, der Inhalt liegt am Boden, die Hälfte des Materials bleibt" % n)
	g.srv_use(gold[0].id, 0)

func _break() -> void:
	have({"wood": 40, "pick": 1, "stone": 20})
	g.srv_place("h_floor", site, 0.0, 0, 0)
	var spots := Building.places(g.things, "h_wall", site)
	g.srv_place("h_wall", spots[0][0], spots[0][1], spots[0][2], 0)
	var wall: Thing = only("h_wall")[0]
	g.srv_place("h_stone", wall.position, wall.rotation.y, wall.id, 0)
	var stone: Thing = only("h_stone")[0]
	have({"spear": 1, "pick": 1})
	g.stats[1].hit_t = 0.0
	g.srv_hit(wall.id, hold("spear"))
	check(not g.raids.has(stone.id), "Gegen Stein hilft nur die Spitzhacke")
	var n := 0
	while g.things.has(stone.id) and n < 99:
		n += 1
		g.stats[1].hit_t = 0.0
		g.srv_hit(wall.id, hold("pick"))
	check(n == Game.TOUGH.stone and g.things.has(wall.id), "Die eigene Steinwand bricht nach %d Schlägen, das Holz dahinter steht noch" % n)
	for i in 5:
		g.stats[1].hit_t = 0.0
		g.srv_hit(wall.id, hold("pick"))
	check(absf(wall.worn - 5.0 / 8.0) < 0.01, "Risse zeigen den Schaden")
	g.clock += Game.HEAL + 1.0
	n = smash(wall.id, "pick")
	check(n == Game.TOUGH.wood, "Nach zwei Minuten Ruhe ist der Schaden vergessen: wieder %d Schläge" % n)
	for e in [["fire", []], ["desk", null], ["furnace", null], ["hammock", {"len": 3.0, "walls": []}]]:
		var id := g._spawn(e[0], site + Vector3(0, 0.12, 0), 0.0, 0, 1.0, e[1], 1)
		n = smash(id, "pick")
		check(n == Game.TOUGH[e[0]], "%s bricht nach %d Schlägen" % [Catalog.THINGS[e[0]].name, n])
	var d := g._spawn("desk", site + Vector3(0, 0.12, 0), 0.0, 0, 1.0, null, 1)
	have({})
	n = smash(d, "")
	check(n > 15 and n < 20, "Mit der Faust dauert es dreimal so lange: %d Schläge" % n)
	var boat := g._spawn("boat", site, 0.0, 0, 1.0, [1], 1)
	have({"pick": 1})
	check(smash(boat, "pick") == 120, "Ein besetztes Boot geht nicht kaputt")
	g._all("cl_gone", [boat, false])

func _deck() -> void:
	var s := g.big
	g._board(1, s)
	await wait(0.2)
	var at := Vector3(1.6, ShipDeck.HOLD, 3.2)
	p.deck = at + Vector3(-0.9, 0, 0)
	await wait(0.3)
	have({"box": 2, "coconut": 5, "pick": 1})
	g.srv_box_down(Vector3(2.4, ShipDeck.HOLD, 3.2), 0.0, hold("box"))
	g.srv_box_down(Vector3(1.4, ShipDeck.HOLD, 0.5), 0.0, hold("box"))
	check(not s.data.has("boxes") and inv().count("box") == 2, "Nicht in der Bordwand und nicht auf einem Kanonenplatz")
	g.srv_box_down(at, PI / 2, hold("box"))
	check(s.data.boxes.size() == 1 and inv().count("box") == 1, "Kiste unter Deck")
	g.srv_box_down(at + Vector3(0.2, 0, 0.3), PI / 2, hold("box"))
	check(s.data.boxes.size() == 1, "Zwei Kisten stehen nicht ineinander")
	var nr: int = s.data.boxes[0][0]
	check(Crate.facing(s, p.deck, Vector3.RIGHT) == nr and Crate.facing(s, p.deck, Vector3.LEFT) == 0, "Man muss sie ansehen")
	g.srv_box(-nr, "in", hold("coconut"))
	check(inv().count("coconut") == 0 and s.data.boxes[0][3][0] == ["coconut", 5], "Kokosnüsse eingelagert")
	await wait(0.2)
	p.walker.position = ShipDeck.AWAY + p.deck
	var hit := p.walker.move_and_collide(Vector3(1.2, 0, 0), true)
	check(hit != null and hit.get_travel().x < 0.5, "Durch die Kiste kann man nicht laufen")
	var kept = bytes_to_var(var_to_bytes(s.data))
	check(kept.boxes[0] == s.data.boxes[0], "Der Spielstand behält sie")
	g.srv_box_up(nr, false, 0)
	check(s.data.boxes.size() == 1, "Voll lässt sie sich nicht einpacken")
	for i in Game.TOUGH.box:
		g.stats[1].hit_t = 0.0
		g.srv_box_up(nr, true, hold("pick"))
	check(s.data.boxes.is_empty() and inv().count("coconut") == 5 and inv().count("wood") == 7, "Zerschlagen, der Inhalt landet im Rucksack")
	g.srv_box_down(at, 0.0, hold("box"))
	g.srv_box_up(s.data.boxes[0][0], false, 0)
	check(s.data.boxes.is_empty() and inv().count("box") == 1, "Leer wieder eingepackt")
