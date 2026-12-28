extends "res://tests/runden.gd"
## Affen: klettern auf Palmen, sind friedlich, wehren sich. Papageien: sitzen in den Kronen und fliegen weiter.
## Läuft auch ohne die Modelle der Tiere.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/affen.gd

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	p.frozen = true
	g.save_path = ""
	await wait(0.3)
	var mine := func() -> Array: return g.crabs.values().filter(func(c): return c is Monkey)
	check(mine.call().size() == (Beast.MONKEYS if Catalog.has_model("monkey") else 0), "%d Affen auf der Insel" % mine.call().size())
	for c in g.crabs.values():
		c.queue_free()
	g.crabs.clear()
	# Klettern
	var palm: Thing = all(func(t): return t.type == "palm" and t.position.y > 1.2 and not g.housed(t.position, 3.0))[0]
	put(palm.position + Vector3(2.0, 0.2, 0))
	var m: Monkey = g._make_beast(9001, "monkey", g.terrain.at(palm.position.x + 3.0, palm.position.z))
	m.tree = palm.id
	await until(func(): return m.up >= Monkey.TOP * palm.scale.y - 0.01, 20)
	check(m.climbing() and Vector2(m.position.x - palm.position.x, m.position.z - palm.position.z).length() < 0.6, "Er klettert die Palme %.1f m hoch" % m.up)
	check(g.stats[1].hp >= 99.0, "Neben einem Menschen bleibt er friedlich")
	await until(func(): return m.up <= 0.0, 40)
	check(not m.climbing(), "Danach kommt er wieder herunter")
	var trees := {}
	var from := m.position
	var far := 0.0
	for i in 240:
		await wait(0.5)
		far = maxf(far, m.position.distance_to(from))
		if m.climbing():
			trees[m.tree] = true
	check(trees.size() >= 2 and far > 4.0, "In zwei Minuten auf %d Palmen, bis %.0f m weit gelaufen" % [trees.size(), far])
	check(g.stats[1].hp >= 99.0, "Und weiter friedlich")
	# Angriff auf den kletternden Affen
	g.stats[1].hp = 100.0
	m.home = palm.position
	m.position = g.terrain.at(palm.position.x + 1.0, palm.position.z)
	m.up = 0.0
	m.target = 0.0
	m.tree = palm.id
	await until(func(): return m.up > 2.0, 20)
	put(g.terrain.at(palm.position.x + 1.5, palm.position.z + 1.0) + Vector3.UP * 0.2)
	inv().slots.fill(null)
	inv().add("spear", 1)
	g.stats[1].hit_t = 0.0
	g.srv_stab(9001, 0)
	check(m.prey == 1 and m.hp == 2.0, "Ein Hieb macht ihn wütend")
	await until(func(): return g.stats[1].hp < 95.0, 12)
	check(absf(g.stats[1].hp - 88.0) < 1.0, "Er kommt herunter und schlägt zu, noch %.0f Leben" % g.stats[1].hp)
	put(m.position + Vector3(30, 3, 0))
	await until(func(): return m.prey == 0, 16)
	check(m.prey == 0, "Wer wegläuft, wird in Ruhe gelassen")
	for i in 2:
		put(m.position + Vector3(1.0, 0.2, 0))
		g.stats[1].hit_t = 0.0
		g.srv_stab(9001, 0)
	check(not g.crabs.has(9001), "Nach drei Hieben ist er besiegt")
	# Gefällte Palme
	var n: Monkey = g._make_beast(9002, "monkey", g.terrain.at(palm.position.x + 1.0, palm.position.z))
	n.tree = palm.id
	await until(func(): return n.up > 3.0, 20)
	g._all("cl_gone", [palm.id, false])
	await until(func(): return n.up <= 0.0, 3)
	check(n.up == 0.0 and not n.climbing(), "Fällt die Palme, fällt er mit")
	# Papageien
	var cam := get_viewport().get_camera_3d()
	if cam:
		put(g.terrain.at(0, 0) + Vector3.UP * 0.2)
		var birds := Parrots.new()
		birds.game = g
		g.add_child(birds)
		await wait(0.3)
		var seated := func() -> int: return birds.birds.filter(func(b): return b.way == null and g.things.has(b.tree) and b.node.position.distance_to(Parrots.perch(g.things[b.tree])) < 0.1).size()
		check(seated.call() == Parrots.COUNT, "%d Papageien sitzen in den Kronen" % seated.call())
		birds.scare(birds.birds[0].node.position, 3.0)
		check(birds.birds[0].way != null, "Ein Schuss scheucht auf")
		var was: int = birds.birds[0].tree
		g._all("cl_gone", [birds.birds[1].tree, false])
		await until(func(): return birds.birds[0].way == null, 30)
		check(birds.birds[0].tree == was and g.things.has(was), "Er landet auf einer anderen Palme")
		check(birds.birds[1].way != null or g.things.has(birds.birds[1].tree), "Wessen Palme fällt, der fliegt weiter")
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))
