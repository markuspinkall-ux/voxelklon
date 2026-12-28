extends "res://tests/runden.gd"
## Zierschwärme: bleiben im flachen Wasser, fliehen vor Schwimmern, kein Speer trifft sie, die Jagdfische bleiben unberührt.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/schwarm.gd

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	p.frozen = true
	g.save_path = ""
	await wait(0.3)
	var sh: Shoals = g.find_children("*", "Shoals", false, false)[0]
	check(sh.shoals.size() == Shoals.COUNT, "%d Schwärme rund um die Insel" % sh.shoals.size())
	check(sh.find_children("*", "CollisionObject3D", true, false).is_empty(), "Kein Speer kann sie treffen")
	check(g.fishes.values().filter(func(f): return f.kind == "fish").size() == Fish.COUNT.fish, "Die Fische zum Jagen sind noch da")
	# Zwei Minuten lang rund um die Insel zusehen
	var bad := 0
	var dry := 0
	var far := 0.0
	var cost := 0
	var steps := 0
	for s in sh.shoals:
		put(g.terrain.coast_at(g.terrain.angle_of(s.mid), -9.0) + Vector3.UP * 0.2)
		for i in 60 * 17:
			await get_tree().physics_frame
			if i % 10:
				continue
			var t := Time.get_ticks_usec()
			sh._process(1e-6)
			cost += Time.get_ticks_usec() - t
			steps += 1
			for q in s.pos:
				var ground := g.terrain.height(q.x, q.z)
				bad += int(not q.is_finite() or q.y > Terrain.WATER - 0.1 or q.y < ground)
				dry += int(ground > Terrain.WATER - 0.3)
				far = maxf(far, -ground)
	check(bad == 0, "Alle bleiben unter Wasser und über dem Grund (%d Ausreißer)" % bad)
	check(dry == 0, "Keiner strandet (%d zu flach)" % dry)
	check(far < 2.6, "Sie bleiben im flachen Wasser, tiefste Stelle %.1f m" % far)
	print("Rechenzeit je Bild: %.2f ms" % (cost / 1000.0 / steps))
	# Schwimmer
	var s: Shoals.Shoal = sh.shoals[0]
	put(Vector3(s.mid.x, g.terrain.height(s.mid.x, s.mid.z), s.mid.z))
	await wait(2.5)
	var close := INF
	for q in s.pos:
		close = minf(close, Vector2(q.x - p.position.x, q.z - p.position.z).length())
	check(close > 1.2, "Vor einem Schwimmer weichen sie aus, der nächste ist %.1f m weg" % close)
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))
