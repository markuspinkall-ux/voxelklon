extends "res://tests/ofen.gd"
## Alles Abgelegte lässt sich wieder aufheben, überall, und Fässer und Kisten lassen sich aufschlagen.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/ablegen.gd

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
	for f in g.fishes.values():   # schwimmen sonst vor das Abgelegte
		f.queue_free()
	g.fishes.clear()
	g.second_t = 1e9   # sonst spült das Meer nebenbei Steine an, die dann davorliegen
	var t := g.terrain
	for e in all(func(o): return o.def.kind == "pickup"):   # nur was hier abgelegt wird
		g._all("cl_gone", [e.id, false])
	var palm: Thing = all(func(o): return o.type == "palm" and o.position.y > 2.5)[0]
	var pile: Thing = all(func(o): return o.type == "pile")[0]
	var keg: Thing = all(func(o): return o.type == "barrel")[0]
	var bay := 2.0   # eine Bucht ohne das Schiff
	while t.coast_at(bay, 5.0).distance_to(g.big.position) < 25.0:
		bay += 0.3
	var spots := {"am Strand": t.coast_at(0.5, -5.0), "am Hang": _steep(), "vor der Palme": palm.position + Vector3(0, 0, 1.3), "vor dem Steinhaufen": pile.position + Vector3(0, 0, 1.5),
		"vor dem Fass": keg.position + Vector3(0, 0, 1.2), "im flachen Wasser": t.coast_at(bay, 5.0), "im tiefen Wasser": t.coast_at(bay, 45.0), "im Stollen": t.mine_spot(Vector3(0, 0.1, -6))}
	for where in spots:
		await _all_items(where, spots[where])
	await _long()
	await _buried(pile)
	await _aboard()
	await _kegs()
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))

func _steep() -> Vector3:
	var best := Vector3.ZERO
	var most := 0.0
	for i in 600:
		var q := g.terrain.coast_at(i * 0.37, -10.0 - i % 25)
		var s := g.terrain.slope(q.x, q.z, 2.0)
		if s > most and not g.terrain.at_mouth(q.x, q.z, 4.0) and g.things.values().all(func(o): return o.def.has("soft") or o.position.distance_to(q) > 3.0):
			most = s
			best = q
	return best

func _look(at: Vector3) -> void:
	p.cam.look_at(at, Vector3.UP if absf((at - p.cam.global_position).normalized().y) < 0.99 else Vector3.RIGHT)
	p._aim_at()

## Hebt mit der Taste E auf, was man an diesem Punkt anschaut
func _take(at: Vector3) -> void:
	_look(at)
	p.use()

func _all_items(where: String, spot: Vector3) -> void:
	var bad := []
	for item in Catalog.ITEMS:
		if item == "gold":
			have({"gold": 3})
			var had_gold := all(func(o): return o.type == "p_gold").map(func(o): return o.id)
			g.srv_inv("drop", 0)
			g.srv_inv("dropall", 0)
			check(inv().gold == 3 and not inv().owns("gold") and all(func(o): return o.type == "p_gold").map(func(o): return o.id) == had_gold, "%s: Gold bleibt auf dem Münzkonto" % where)
			continue
		if Inv.stuck(item):
			continue
		for k in 3:
			have({item: 1})
			put(spot + Vector3(0, 0.1, 0) if spot.y > Terrain.WATER else Vector3(spot.x, maxf(spot.y, Terrain.WATER - 1.0), spot.z))
			p.net_pos = p.position
			p.net_yaw = k * 1.1 - 1.1
			var had := all(func(o): return o.type == "p_" + item).map(func(o): return o.id)   # das Meer spült nebenbei Steine an
			g.srv_inv("drop", 0)
			await get_tree().physics_frame
			await get_tree().physics_frame
			var lost := all(func(o): return o.type == "p_" + item and not o.id in had)
			if lost.size() != 1:
				bad.append([item, k, "%d da" % lost.size()])
				continue
			p.cam.global_position = p.position + Vector3.UP * Player.EYE
			_take(lost[0].position + Vector3.UP * 0.1)
			if inv().count(item) != 1:
				bad.append([item, k, lost[0].position - p.position, p.look.type if p.look is Thing else "", p.near != null])
			if g.things.has(lost[0].id):
				g._all("cl_gone", [lost[0].id, false])
	check(bad.is_empty(), "%s: alles Abgelegte lässt sich aufheben %s" % [where.capitalize(), bad.slice(0, 5)])

## Speer und anderes Langes liegt und ist von der Spitze bis zum Ende greifbar
func _long() -> void:
	var spot := g.terrain.coast_at(0.5, -5.0)
	for i in 40:   # die Fässer werden später noch gezählt
		if all(func(o): return (o.type in Game.FLOTSAM or o.type == "ship") and o.position.distance_to(spot) < (20.0 if o.type == "ship" else 6.0)).is_empty():
			break
		spot = g.terrain.coast_at(0.5 + i * 0.15, -5.0)
	for o in g.things.values():   # freies Feld, sonst steht zufällig etwas davor
		if o.type != "mine" and o.position.distance_to(spot) < 5.0:
			g._all("cl_gone", [o.id, false])
	for item in Catalog.LONG:
		for end in [-0.45, 0.0, 0.45]:
			have({})
			g._spawn("p_" + item, spot + Vector3(0, 0, -1.6), 1.2)
			put(spot + Vector3(0, 0.1, 0))
			await get_tree().physics_frame
			await get_tree().physics_frame
			var lost: Thing = all(func(o): return o.type == "p_" + item)[0]
			p.cam.global_position = p.position + Vector3.UP * Player.EYE
			var at: Vector3 = lost.global_transform * (lost._lie() * Vector3(0, 0, Catalog.LONG[item] * end))
			_look(at)
			check(p.look == lost, "%s am Boden bei %d %% der Länge getroffen" % [Catalog.ITEMS[item].name, roundi(end * 100 + 50)])
			p.use()
			check(inv().count(item) == 1, "und aufgehoben")

## So kann es in einem alten Spielstand liegen: mitten in einem Fels
func _buried(pile: Thing) -> void:
	have({})
	g._spawn("p_spear", pile.position, 0.3)
	put(pile.position + Vector3(0, 0.3, 1.8))
	await get_tree().physics_frame
	await get_tree().physics_frame
	p.cam.global_position = p.position + Vector3.UP * Player.EYE
	_look(pile.position + Vector3.UP * 0.3)
	var seen: Node = p.look if p.look is Thing and p.look.type == "p_spear" else p.near   # ragt er heraus, trifft ihn schon der Blick
	check(is_instance_valid(seen) and seen.type == "p_spear", "Speer im Steinhaufen wird gefunden")
	p.use()
	check(inv().count("spear") == 1, "und kommt heraus")

func _aboard() -> void:
	g.big.data.merge({"stage": Catalog.SHIP.size()}, true)
	put(g.big.position + Vector3(0, 3, 0))
	g._board(1, g.big)
	await wait(0.3)
	check(g.aboard(1), "An Bord")
	have({"spear": 1, "stone": 9})
	g.srv_inv("drop", hold("spear"))
	var store: Array = g.big.data.get("store", [])
	check(inv().count("spear") == 0 and store.any(func(e): return e != null and e[0] == "spear") and all(func(o): return o.type == "p_spear").is_empty(), "An Bord Abgelegtes kommt in die Vorratskiste")
	var full := []
	full.resize(Battle.STORE)
	full.fill(["grass", Inv.limit("grass")])
	g.battle._change(g.big, {"store": full})
	g.srv_inv("dropall", hold("stone"))
	check(inv().count("stone") == 9, "Ist sie voll, bleibt es im Rucksack")

func _kegs() -> void:
	var before := all(func(o): return o.type in Game.FLOTSAM).size()
	check(before >= 4 + Mine.KEGS.size(), "%d Fässer und Kisten auf der Insel" % before)
	g._add_kegs(g.terrain)
	check(all(func(o): return o.type in Game.FLOTSAM).size() == before, "Nachrüsten verdoppelt nichts")
	for k in all(func(o): return o.type in Game.FLOTSAM):
		var spot: Vector3 = k.position
		var nr: int = k.id
		var kind: String = k.def.name
		have({"pick": 1})
		g.players[1].deck = Vector3.ZERO
		if g.aboard(1):
			g.big.data.aboard.clear()
		put(spot + Vector3(0, 0.3, 1.6))
		p.net_pos = p.position
		var n := 0
		while g.things.has(nr) and n < 40:
			n += 1
			g.stats[1].hit_t = 0.0
			g.srv_hit(nr, hold("pick"))
		await get_tree().physics_frame
		await get_tree().physics_frame
		var loot := all(func(o): return o.def.kind == "pickup" and o.position.distance_to(spot) < 2.5)
		var direct_gold := inv().gold
		var finds := loot.size() + int(direct_gold > 0)
		check(n == Game.TOUGH.barrel and finds in [2, 3, 4] and not loot.any(func(o): return o.type == "p_gold"), "%s nach %d Schlägen offen, darin %s und %d Gold direkt aufs Konto" % [kind, n, loot.map(func(o): return "%d %s" % [int(o.hp), o.def.name]), direct_gold])
		var ids := loot.map(func(o): return o.id)
		for tries in 8:   # liegen zwei Sachen dicht beieinander, kommt erst die vordere
			var rest := ids.filter(func(i): return g.things.has(i))
			if rest.is_empty():
				break
			p.cam.global_position = p.position + Vector3.UP * Player.EYE
			_take(g.things[rest[0]].position + Vector3.UP * 0.1)
			await get_tree().physics_frame
		check(ids.all(func(i): return not g.things.has(i)) and inv().gold == direct_gold, "und alles aufgehoben, Gold bleibt auf dem Konto")
