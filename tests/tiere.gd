extends "res://tests/runden.gd"
## Schlangen und Krokodile: wo es sie gibt, wie sie jagen und beißen, wann man sicher ist.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/tiere.gd

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	p.frozen = true
	g.save_path = ""
	await wait(0.3)
	var kinds := func(k: String) -> Array: return g.crabs.values().filter(func(c): return c is Beast and c.kind == k)
	check(kinds.call("snake").size() == Beast.SNAKES, "Auf der Heimatinsel leben %d Schlangen" % kinds.call("snake").size())
	check(kinds.call("crocodile").size() == int(g.has_croc(0) and Catalog.has_model("crocodile")), "Krokodil zu Hause: %s" % ("ja" if g.has_croc(0) else "nein"))
	var n := 0
	var was := g.world
	for w in 100:
		g.world = 1000 + w * 7919
		for nr in 31:
			n += int(g.has_croc(nr))
	g.world = was
	check(absf(n / 3100.0 - 0.45) < 0.03, "%.1f %% der Inseln haben ein Krokodil" % (n / 31.0))
	for c in g.crabs.values():
		c.queue_free()
	g.crabs.clear()
	# Schlange
	var at := Vector3.ZERO
	for t in all(func(o): return o.type == "palm"):
		at = g.terrain.coast_at(g.terrain.angle_of(t.position), -14.0)
		break
	put(at)
	var s := g._make_beast(9001, "snake", g.terrain.at(at.x + 3.0, at.z))
	await until(func(): return g.stats[1].hp < 99.0, 8)
	check(absf(g.stats[1].hp - 200.0 / 3.0) < 1.0, "Ein Schlangenbiss kostet ein Drittel, noch %.0f Leben" % g.stats[1].hp)
	inv().slots.fill(null)
	inv().add("spear", 1)
	for i in 2:
		check(g.crabs.has(9001), "Schlange lebt vor Schlag %d" % (i + 1))
		g.stats[1].hit_t = 0.0
		g.srv_stab(9001, 0)
	check(not g.crabs.has(9001) and s.dead, "Nach zwei Schlägen ist sie tot")
	# Haus: Boden genügt
	g.stats[1].hp = 100.0
	var f := g._spawn("h_floor", at + Vector3(0, 0.3, 0), 0.4, 0, 1.0, null, 1)
	g._make_beast(9002, "crocodile", g.terrain.at(at.x + 6.0, at.z))
	put(at + Vector3(0, 0.6, 0))
	await wait(6.0)
	check(g.stats[1].hp >= 99.0 and not g.housed(g.crabs[9002].position), "Im Haus greift das Krokodil nicht an")
	g._all("cl_gone", [f, false])
	put(at)
	g.crabs[9002].position = g.terrain.at(at.x + 5.0, at.z)   # es ist inzwischen umhergelaufen, vielleicht außer Sicht
	g.crabs[9002].home = g.crabs[9002].position
	await until(func(): return g.stats[1].hp < 90.0, 12)
	check(g.stats[1].hp < 90.0, "Draußen beißt es zu, noch %.0f Leben" % g.stats[1].hp)
	var hits := 0
	while g.crabs.has(9002) and hits < 20:
		g.stats[1].hp = 100.0
		put(g.crabs[9002].position + Vector3(1.5, 0.2, 0))
		g.stats[1].hit_t = 0.0
		g.srv_stab(9002, 0)
		hits += 1
	check(hits == 7, "Krokodil nach %d Speerhieben erlegt" % hits)
	g._prowl(g.terrain)
	check(kinds.call("crocodile").is_empty() and kinds.call("snake").size() == Beast.SNAKES, "Es kommt nicht gleich wieder, Schlangen schon")
	# Angreifen macht es wütend, auch aus der Ferne
	put(at + Vector3(0, 0.2, 0))
	var c := g._make_beast(9003, "crocodile", g.terrain.at(at.x + 11.0, at.z))
	await wait(1.0)
	check(c.prey == 0, "Aus elf Metern lässt es einen in Ruhe")
	c.hurt(25.0, p.net_pos)
	await wait(0.5)
	check(c.prey == 1, "Nach einem Treffer greift es an")
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))
