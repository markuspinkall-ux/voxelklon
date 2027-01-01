extends "res://tests/runden.gd"
## Seegang: ruhig vor der Insel, hoch auf offener See. Das Schiff hebt und neigt sich, alle Orte an Bord gehen mit.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/wellen.gd

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.big):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	await wait(0.5)
	g.save_path = ""
	var s := g.big
	g._board(1, s)
	await wait(0.3)
	check(absf(s.position.y - s.level) < 0.001 and absf(s.rotation.z) < 0.001, "Am Strand liegt das Schiff ruhig")
	for t in g.isles:
		var r: float = t.form.get("radius", 60.0)
		for k in 12:
			var q: Vector2 = t.mid + Vector2.from_angle(k * TAU / 12) * (r + 50.0)
			if Waves.at(q.x, q.y) != 0.0:
				check(false, "Seegang zu nah an Insel %d" % t.form.get("nr", 0))
	g.cl_halt(s.id, out(), 0.7)
	await wait(0.2)
	check(Waves.open(s.position.x, s.position.z) == 1.0, "Auf offener See")
	var res := {}
	for w in [0, 3]:
		Net.args["wetter"] = str(w)
		# The procedural schedule depends on the ship ID, which changes when
		# new world objects are added. Choose a deterministic future window
		# with actual scheduled breakers instead of assuming every 25 s has one.
		var span: float = Waves.TURN[1] if w == 3 else Waves.TURN[0]
		var first := ceili(g.clock / span)
		var chosen := -1
		for slot in range(first, first + 64):
			var scheduled := 0
			for n in range(slot, slot + 2):
				var h := absi(hash("%d Brecher %d %d" % [g.world, s.id, n]))
				scheduled += int(h % 100 < (90 if w == 3 else 60))
			if scheduled >= (2 if w == 3 else 1):
				chosen = slot
				break
		check(chosen >= 0, "Brecher-Zeitfenster für Wetter %d vorhanden" % w)
		if chosen >= 0:
			g.clock = chosen * span
		await wait(0.1)
		var lo := 1e9
		var hi := -1e9
		var lean := 0.0
		var off := 0.0
		var wash := 0.0
		var hits := {}
		for i in 1500:
			await get_tree().process_frame
			lo = minf(lo, s.position.y - s.level)
			hi = maxf(hi, s.position.y - s.level)
			lean = maxf(lean, maxf(absf(s.rotation.x), absf(s.rotation.z)))
			off = maxf(off, p.position.distance_to(s.to_global(p.deck)))
			for z in [-8.0, 0.0, 8.0]:   # wie hoch steht das Wasser an der Bordwand?
				var q := s.to_global(Vector3(0, ShipDeck.DRAUGHT, z))
				wash = maxf(wash, Waves.at(q.x, q.z) - q.y)
			var b := Waves.breaker(s.id, s.position)
			if not b.is_empty() and b.since > 0.0:
				hits[b.nr] = true
		res[w] = [hi - lo, lean, hits.size()]
		print("Wetter %d: Hub %.1f m, Neigung %.1f°, Wasser an der Bordwand bis %.1f m über normal, %d Brecher in 25 s" % [w, hi - lo, rad_to_deg(lean), wash, hits.size()])
		check(off < 0.35, "Wer an Deck steht, geht mit (%.2f m)" % off)
		check(wash < 2.2, "Die See steigt nicht über das Deck")
	check(res[0][0] > 1.0 and res[3][0] > res[0][0] * 1.4, "Im Gewitter ist die See höher")
	check(res[0][1] < 0.3 and res[3][1] < 0.5, "Die Neigung bleibt erträglich")
	check(res[0][2] >= 1 and res[3][2] >= 2, "Brecher treffen das Schiff")
	check(absf(s.net_pos.y - Catalog.SHIP_Y) < 0.001 and g._thing_list().any(func(e): return e[1] == "ship" and absf(e[2].y - s.level) < 0.001), "Gespeichert wird der Ort ohne Wellen")
	# Schwimmen: Der Kopf bleibt auf den Wellen
	g._leave_ship(1)
	put(s.position + Vector3(9, 0, 0))
	p.position.y = g.water(p.position) - 1.2
	await wait(1.0)
	var under := 0
	for i in 600:
		await get_tree().physics_frame
		under += int(p.position.y + Player.EYE < g.water(p.position))
	check(under == 0, "Schwimmer bleiben mit dem Kopf über Wasser (%d von 600)" % under)
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))

## Ein Ort auf offener See
func out() -> Vector3:
	for r in range(150, 1500, 10):
		for k in 24:
			var q := Vector2.from_angle(k * TAU / 24) * r
			if Waves.open(q.x, q.y) == 1.0 and Waves.open(q.x + 120, q.y) == 1.0 and Waves.open(q.x, q.y + 120) == 1.0:
				return Vector3(q.x, Catalog.SHIP_Y, q.y)
	return Vector3.ZERO
