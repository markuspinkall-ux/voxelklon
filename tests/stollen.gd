extends "res://tests/runden.gd"
## Stollen: hineinlaufen, Schwarzpulver abbauen, und wie er in einen alten Spielstand kommt.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/stollen.gd

var t: Terrain

func _ready() -> void:
	await wait(0.5)
	g = get_node("/root/Main").game
	p = g.players[1]
	t = g.terrain
	for b in g.crabs.values():   # niemand stört
		b.queue_free()
	g.crabs.clear()
	await _inside()
	_isles()
	_old_save()
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))

func _walk(to: Vector3) -> bool:
	for i in 400:
		var d := to - p.position
		d.y = 0.0
		if d.length() < 0.35:
			p.bot_wish = Vector3.ZERO
			return true
		p.rotation.y = atan2(-d.x, -d.z)
		p.bot_wish = d.normalized()
		await get_tree().physics_frame
	p.bot_wish = Vector3.ZERO
	print("WEG endet bei ", t.in_mine_at(p.position.x, p.position.z), " Höhe ", p.position.y - t.mine.at.y)
	return false

func _inside() -> void:
	check(not t.mine.is_empty() and g.things.values().filter(func(o): return o.type == "powder").size() == Mine.ORE.size(), "Die Anfangsinsel hat einen Stollen")
	p.position = t.mine_spot(Vector3(0, 0.2, 6))
	await wait(0.3)
	var ok := true
	for q in [Vector3(0, 0, 1), Vector3(-0.1, 0, -4), Vector3(0, 0, -9), Vector3(-0.2, 0, -13), Vector3(1.6, 0, -17), Vector3(4.6, 0, -19.6), Vector3(7, 0, -20.4), Vector3(10.2, 0, -20.4)]:
		ok = ok and await _walk(t.mine_spot(q))
	check(ok and p.position.y < t.mine.at.y + 0.5, "Bis ganz nach hinten gelaufen")
	check(g.housed(p.position) and p.position.y < t.height(p.position.x, p.position.z) - 2.0, "Unter der Erde, sicher vor Tieren")
	var ore: Thing = g.things.values().filter(func(o): return o.type == "powder" and o.position.distance_to(p.position) < 2.5)[0]
	g.srv_hit(ore.id, 0)
	check(ore.hp == 5.0, "Ohne Spitzhacke geht nichts")
	g.stats[1].inv.add("pick", 1)
	g._send_inv(1)
	var pick := hold("pick")
	var nr := ore.id
	for i in 5:
		check(g.bag.count("powder") == 0 and g.things.has(nr), "Schlag %d" % (i + 1))
		await wait(0.4)
		g.srv_hit(nr, pick)
	await wait(0.1)
	check(g.bag.count("powder") == Catalog.POWDER_ORE and not g.things.has(nr), "Nach fünf Schlägen %d Schwarzpulver" % g.bag.count("powder"))
	check(g.regrow.any(func(r): return r[1] == "powder"), "Es wächst nach")
	g._drop(1, "powder", 1)
	var lies: Thing = g.things.values().filter(func(o): return o.type == "p_powder")[0]
	check(absf(lies.position.y - p.position.y) < 0.8, "Weggeworfenes liegt im Gang, nicht auf dem Hügel")
	check(g.check_place("fire", p.position, 0.0, 0, p.position) != "", "Im Stollen wird nicht gebaut")
	var up := t.mine_spot(Vector3(0, 0, -10))
	up.y = t.height(up.x, up.z) + 0.3
	p.position = up
	await wait(0.5)
	check(absf(p.position.y - t.height(up.x, up.z)) < 0.4, "Oben auf dem Hügel steht man fest")

## Jede Insel, die einen Stollen haben soll, bekommt einen
func _isles() -> void:
	var with := 0
	var bare := []
	var slow := 0
	for f in Isles.plan(7):
		var i := Terrain.new()
		i.form = f
		i.mid = f.mid
		if i.has_mine():
			var from := Time.get_ticks_msec()
			i.generate(f.seed)
			slow = maxi(slow, Time.get_ticks_msec() - from)
			if i.mine.is_empty():
				bare.append(f.name)
			else:
				with += 1
				if i.at_mouth(Isles.beach(i).x, Isles.beach(i).z, 10.0) and f.kind < 0:
					bare.append("Lager bei " + f.name)
		i.free()
	print("%d Inseln mit Stollen, höchstens %d ms, ohne Platz: %s" % [with, slow, bare])
	check(with >= Isles.HOMES + 6 and bare.filter(func(n): return n in Isles.HOME_NAMES or n.begins_with("Lager")).is_empty(), "Alle Heimatinseln und einige andere haben einen")
	for s in 12:
		var i := Terrain.new()
		i.generate(s * 77)
		if i.mine.is_empty():
			check(false, "Anfangsinsel %d ohne Stollen" % (s * 77))
		i.free()

## Alter Stand ohne Stollen: Haus und Truhe bleiben, wo sie sind, und nichts steckt im Boden
func _old_save() -> void:
	var o := Terrain.new()
	var f := o._shaper(7)
	o.heights.resize(Terrain.N * Terrain.N)
	for z in Terrain.N:
		for x in Terrain.N:
			o.heights[z * Terrain.N + x] = f.call(x * Terrain.STEP - Terrain.HALF, z * Terrain.STEP - Terrain.HALF)
	var spot: Vector3 = t.mine.at   # das Haus steht genau dort, wo der Stollen sonst hinkäme
	var house := o.at(spot.x, spot.z)
	var list := [[1, "h_floor", house, 0.0, 1.0, 0, null, 1], [2, "fire", house + Vector3(5, 0, 0), 0.0, 1.0, 0, [], 1]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for e in Isles.spread(o, rng, [house], "palm", 80, 0.9, 30.0, 4.0) + Isles.spread(o, rng, [house], "p_stone", 60, 0.5, 30.0, 2.0) + Isles.spread(o, rng, [house], "chest", 3, 1.4, 30.0, 14.0):
		list.append([list.size() + 1, e[0], e[1], e[2], 5.0, 0, null, 0])
	var camp := o.coast_at(1.0, -7.0)
	var n := list.size()
	var new := g._open_mine(o, list, {"camp": camp, "crews": {}, "known": {}, "regrow": []})
	check(new.size() == Mine.ORE.size() + 1, "Der alte Stand bekommt einen Stollen")
	check(absf(o.height(house.x, house.z) - house.y) < 0.05 and absf(o.height(camp.x, camp.z) - camp.y) < 0.05, "Haus und Lager bleiben unberührt")
	var off := list.filter(func(e): return e[0] > 2 and absf(e[2].y - o.height(e[2].x, e[2].z)) > 0.1)
	check(off.is_empty() and list.filter(func(e): return e[1] == "chest").size() == 3, "Alles liegt auf dem neuen Boden, %d von %d Dingen noch da" % [list.size(), n])
	o.free()
