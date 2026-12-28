extends "res://tests/ofen.gd"
## Der Krake lauert im tiefen Wasser, greift an und gibt Tinte.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/krake.gd

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	p.frozen = true
	g.save_path = ""
	await wait(0.3)
	var list := g.fishes.values().filter(func(f): return f.kind == "kraken")
	check(list.size() == 1, "Ein Krake an der Heimatinsel")
	var k: Fish = list[0]
	for f in g.fishes.values():
		if f != k:
			f.tired = 9999.0
	var deep := 99.0
	for i in 40:
		k.roam()
		k.position = k.goal
		deep = minf(deep, Terrain.WATER - g.terrain.height(k.goal.x, k.goal.z))
		if i == 0:
			check(k.goal.y > g.terrain.height(k.goal.x, k.goal.z) + 1.2 and k.goal.y < -1.0, "Er lauert unter Wasser")
	check(deep > 3.0, "Er bleibt, wo es mindestens %.1f m tief ist" % deep)
	p.set_physics_process(false)
	# Im flachen Wasser ist man vor ihm sicher
	var a := g.terrain.angle_of(k.position)
	var near := g.terrain.coast_at(a, 5.0)
	put(Vector3(near.x, -1.0, near.z))
	k.position = k._sea(a, 20.0)
	g.stats[1].hp = 100.0
	await wait(5.0)
	check(g.stats[1].hp > 95.0 and k.prey == 0, "Im flachen Wasser greift er nicht an")
	var far := k._sea(a, 34.0)
	put(Vector3(far.x, -2.0, far.z))
	k.position = k._sea(a + 0.05, 38.0)
	var t := 0.0
	while g.stats[1].hp > 90.0 and t < 15.0:
		await wait(0.1)
		t += 0.1
	check(g.stats[1].hp < 80.0 and t < 10.0, "Im tiefen Wasser packt er nach %.1f s zu" % t)
	# Ausweichen
	g.stats[1].hp = 100.0
	k.tired = 0.0
	t = 0.0
	while k.strike <= 0.0 and t < 10.0:
		await wait(0.05)
		t += 0.05
	put(p.position + Vector3(0, 0, 9.0))
	await wait(1.2)
	check(g.stats[1].hp > 95.0, "Wer beim Ausholen wegschwimmt, bleibt heil")
	k.strike = 0.0
	k.tired = 50.0
	put(k.position + Vector3(2.0, 0, 0))
	have({"spear": 1, "pick": 1})
	var n := 0
	g.stats[1].hit_t = 0.0
	g.srv_stab(k.id, hold("pick"))
	check(k.hp == 200.0, "Ohne Speer passiert ihm nichts")
	var id := k.id
	while g.fishes.has(id) and n < 30:
		n += 1
		g.stats[1].hit_t = 0.0
		g.srv_stab(id, hold("spear"))
	check(n == 8 and inv().count("ink") == 1, "Nach %d Speerhieben tot, %d Tinte" % [n, inv().count("ink")])
	g._stock(g.terrain)
	check(g.fishes.values().all(func(f): return f.kind != "kraken"), "So schnell kommt kein neuer")
	g.clock += Catalog.DAY * 2.1
	g._stock(g.terrain)
	check(g.fishes.values().any(func(f): return f.kind == "kraken"), "Nach zwei Tagen schon")
	await wait(5.5)
	check(not is_instance_valid(k), "Der tote Krake verschwindet")
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))
