extends "res://tests/runden.gd"
## Löcher: graben, Ränder begehen, zuschütten, Schutz für alles, was steht, Speichern, viele Löcher.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/graben.gd

var t: Terrain

func dig(at: Vector3, tool := "shovel") -> bool:
	if not at.is_finite():
		return false
	g.stats[1].hit_t = 0.0
	var before := inv().count("earth")
	put(g.at(at.x, at.z) + Vector3(0.3, 0.1, 0.3))
	if tool == "shovel":
		g.srv_dig(g.at(at.x, at.z), hold("shovel"))
	else:
		g.srv_fill(g.at(at.x, at.z), hold("earth"))
	return inv().count("earth") != before

func depth(p: Vector3) -> float:
	return t.pits.at(p.x - t.mid.x, p.z - t.mid.y)

func hit(x: float, z: float) -> float:
	var h := g.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 60, z), Vector3(x, -20, z), Catalog.L_TERRAIN))
	return h.position.y if h else -99.0

## Größter Unterschied zwischen gerechneter Höhe und dem Boden, auf dem man steht
func gap_around(c: Vector3, r: float, n: int) -> float:
	var worst := 0.0
	for i in n:
		var x := c.x + randf_range(-r, r)
		var z := c.z + randf_range(-r, r)
		if not t.at_mouth(x, z):
			var off := absf(hit(x, z) - g.height(x, z))
			if off > 0.03 and worst <= 0.03:
				print("      daneben bei ", t.in_mine_at(x, z), " Loch ", depth(Vector3(x, 0, z)), " Strahl ", hit(x, z), " Höhe ", g.height(x, z))
			worst = maxf(worst, off)
	return worst

func meadow(gap: float, steep := 0.0, min_height := 2.1, buried := false) -> Vector3:
	for i in 20000:
		var q := t.mid + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * 58.0
		var at := t.at(q.x, q.y)
		if at.y > min_height and (g.treasure.buried_depth(t, g.treasure.buried_cell(t, at)) > 0.0) == buried and depth(at) == 0.0 and t.slope(at.x, at.z, 1.0) >= steep and not t.at_mouth(q.x, q.y, 4.0) and Mine.gap(t.in_mine_at(q.x, q.y).x, t.in_mine_at(q.x, q.y).y) > 5.0 \
				and g.things.values().all(func(o): return o.type == "tuft" or Vector2(o.position.x - at.x, o.position.z - at.z).length() > gap):
			return at
	return Vector3.INF

## Find a real, reachable buried field without relying on random stock gaps.
## The dry-run cut does not change the terrain; the actual discovery below must
## still use ordinary server-authoritative shovel strikes.
func treasure_meadow() -> Vector3:
	var side := int(Terrain.HALF / g.treasure.BURIED_CELL)
	for cz in range(-side, side):
		for cx in range(-side, side):
			var cell := Vector2i(cx, cz)
			var target := g.treasure.buried_depth(t, cell)
			if target <= 0.0 or t.buried_found.has(cell):
				continue
			for iz in range(1, 12):
				for ix in range(1, 12):
					var q := Vector2(cell) * g.treasure.BURIED_CELL + Vector2(ix, iz) * 0.5
					var at := t.at(t.mid.x + q.x, t.mid.y + q.y)
					if at.y < target + Pits.DRY + 0.25 or depth(at) > 0.0 or g.no_dirt(at) != "":
						continue
					if g.neutral_at(at) or g.navy_at(at):
						continue
					var keep := g.rooted(at)
					if keep.any(func(k): return Pits.gap(k, q) < target + 0.15):
						continue
					var cut := t.pits.stab(t, q, keep, Pits.CORE, Pits.DEEP)
					if cut.why != "":
						continue
					var trial := Pits.new()
					trial.put(cut.x, cut.z, cut.w, cut.depths)
					if trial.at(q.x, q.y) < target + 0.05:
						continue
					if [Vector2(0.35, 0), Vector2(-0.35, 0), Vector2(0, 0.35), Vector2(0, -0.35)].any(func(o): return trial.at(q.x + o.x, q.y + o.y) < target - 0.5):
						continue
					return at
	return Vector3.INF

func _ready() -> void:
	seed(3)
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	p.frozen = true
	g.save_path = ""
	t = g.terrain
	await wait(0.3)
	for c in g.crabs.values():
		c.queue_free()
	g.crabs.clear()
	inv().slots.fill(null)
	inv().add("shovel", 1)
	var plain: Array = t.heights.duplicate()
	check(not t.pack().has("pits"), "Ohne Löcher steht im Spielstand nichts Neues")
	# Ein Stich
	var a := meadow(5.5, 0.0, Pits.DEEP + Pits.DRY + 0.4)
	check(dig(a) and absf(depth(a) - 0.22) < 0.02 and g.height(a.x, a.z) < a.y - 0.19, "Ein Stich, %.2f m tief" % depth(a))
	check(depth(a + Vector3(0.8, 0, 0)) == 0.0, "Daneben bleibt der Boden, wie er war")
	var n := 1
	while dig(a) and n < 30:
		n += 1
	check(n >= 10 and n <= 14 and absf(depth(a) - Pits.DEEP) < 0.02, "Nach %d Stichen ist es %.2f m tief, dann ist Schluss" % [n, depth(a)])
	check(dig(a + Vector3(1.0, 0, 0)), "Daneben geht es weiter")
	await wait(0.1)
	check(gap_around(a, 4.0, 1500) < 0.02, "Der Boden zum Draufstehen passt zum Loch, Abweichung %.3f m" % gap_around(a, 4.0, 1500))
	check(gap_around(Vector3(t.mid.x, 0, t.mid.y), 95.0, 4000) < 0.03, "Und auf der ganzen Insel")
	# Zufallsfund ohne Karte: dieselbe Stelle bleibt nach dem Zuschütten verbraucht.
	var buried := treasure_meadow()
	check(buried.is_finite(), "Erreichbares Schatzfeld gefunden")
	if not buried.is_finite():
		get_tree().quit(1)
		return
	var cell := g.treasure.buried_cell(t, buried)
	var original_chests := all(func(o): return o.type == "treasure").size()
	for i in 14:
		if t.buried_found.has(cell):
			break
		dig(buried)
	await wait(0.1)
	var chests := all(func(o): return o.type == "treasure" and Vector2(o.position.x - buried.x, o.position.z - buried.z).length() < 0.2)
	check(t.buried_found.has(cell) and chests.size() == 1 and depth(buried) >= 1.7 and depth(buried) <= Pits.DEEP, "Ohne Karte tief gegraben: genau eine Schatztruhe entdeckt")
	if not chests.is_empty():
		var wallet := inv().gold
		put(g.at(buried.x, buried.z) + Vector3.UP * 0.1)
		g.srv_use(chests[0].id, hold("shovel"))
		check(inv().gold > wallet, "Truhe geöffnet: Gold direkt gutgeschrieben")
		g._all("cl_gone", [chests[0].id, false])
		check(not g.treasure.discover_buried(1, t, buried, 0.0) and all(func(o): return o.type == "treasure").size() == original_chests, "Kein zweiter Fund am selben Ort")
	check(t.pack().get("buried_found", {}).has(cell), "Fundstelle im Inselspielstand vermerkt")
	# Was herumliegt, liegt danach im Loch, Gras geht mit weg
	var b := meadow(4.0)
	g._spawn("p_stone", b + Vector3(0.1, 0, 0), 0.0)
	g._spawn("p_spear", b + Vector3(-0.1, 0, 0), 0.0)
	g._spawn("tuft", b + Vector3(0, 0, 0.3), 0.0)
	var tufts := all(func(o): return o.type == "tuft").size()
	for i in 4:
		dig(b)
	var lying := all(func(o): return o.type in ["p_stone", "p_spear"] and Vector2(o.position.x - b.x, o.position.z - b.z).length() < 0.2)
	check(lying.size() == 2 and lying.all(func(o): return absf(o.position.y - g.height(o.position.x, o.position.z)) < 0.02 and o.position.y < b.y - 0.6), "Stein und Speer sind mit hinuntergerutscht")
	check(all(func(o): return o.type == "tuft").size() < tufts and g.regrow.any(func(r): return r[1] == "tuft" and r[2].distance_to(b) < 0.5), "Das Gras ist weg und wächst nach")
	# Zuschütten, mit jemandem im Loch
	put(g.at(b.x, b.z) + Vector3.UP * 0.05)
	await wait(0.3)
	var had := inv().count("earth")
	n = 0
	g.stats[1].inv.add("earth", 20)
	while depth(b) > 0.0 and n < 20:
		g.stats[1].hit_t = 0.0
		g.srv_fill(g.at(b.x, b.z), hold("earth"))
		n += 1
		await wait(0.05)
		if p.position.y < g.height(p.position.x, p.position.z) - 0.05:
			check(false, "Steckt in der Erde")
	check(depth(b) == 0.0 and n <= 6 and inv().count("earth") == had + 20 - n, "Mit %d Erde ist das Loch aus 4 Stichen in der Mitte zu" % n)
	# Am Hang rutscht man im Loch etwas zur Seite, und die runde Figur steht dort eine Handbreit über dem Boden unter ihrer Mitte
	var over := p.position.y - g.height(p.position.x, p.position.z)
	check(p.is_on_floor() and over > -0.02 and over < 0.2 and Vector2(p.position.x - b.x, p.position.z - b.z).length() < 0.6 and depth(p.position) < 0.1, "Wer darin stand, steht wieder oben")
	for i in 14:
		var ring := b + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 7) * (0.7 if i < 7 else 1.2)
		if depth(ring) > 0.03:
			dig(ring, "earth")
	check(gap_around(b, 2.0, 200) < 0.02 and absf(g.height(b.x + 0.5, b.z) - t.ground(b.x + 0.5, b.z)) < 0.12, "Der Boden ist wieder eben")
	had = inv().count("earth")
	dig(meadow(3.0), "earth")
	check(inv().count("earth") == had, "Auf ebenem Boden wird keine Erde verbraucht")
	# Schutz: rund um alles, was steht, so lange graben, bis nichts mehr geht
	var floor_at := Vector3.INF
	for i in 400:
		floor_at = meadow(5.0)
		floor_at.y = Building._ground(g, floor_at, 0.0)[1] + 0.02
		put(floor_at + Vector3.UP * 0.2)
		if Building.check(g, "h_floor", floor_at, 0.4, 0, floor_at) == "":
			break
	g._spawn("h_floor", floor_at, 0.4, 0, 1.0, null, 1)
	var firm := [all(func(o): return o.type == "h_floor")[0]]
	# Am liebsten frei auf der Wiese, damit rundherum auch gegraben werden kann
	for k in ["spring", "pile", "chest", "ore_pile", "palm"]:
		var list := all(func(o): return o.type == k)
		var room := func(o: Thing) -> int:
			var n_ := 0
			for i in 16:
				var q := o.position + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16) * 3.0
				n_ += int(t.ground(q.x, q.z) > Catalog.DIRT and t.pits.stab(t, Vector2(q.x, q.z), g.rooted(q)).why == "")
			return n_
		firm.append(list.reduce(func(a_, b_): return b_ if room.call(b_) > room.call(a_) else a_))
	for f in firm:
		var stabs := 0
		for r in [0.3, 0.9, 1.5, 2.1, 2.7, 3.3]:
			for i in 16:
				for again in 3:
					stabs += int(dig(f.position + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16) * r))
		var rim := 0.0
		var wide: float = {"h_floor": 1.5, "spring": 1.6, "palm": 0.4}.get(f.type, 0.6)
		for i in 32:
			for part in [0.0, 0.5, 1.0]:
				rim = maxf(rim, depth(f.to_global(Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 32) * wide * part)))
		check(rim < 0.03 and stabs > 0, "%s: %d Stiche rundherum, darunter fehlt nichts" % [f.def.name, stabs])
	var worst := 0.0
	for x in range(-8, 9):
		for z in range(-22, 10, 2):
			var q := t.mine_spot(Vector3(x, 0, z))
			q = t.at(q.x, q.z)
			if t.ground(q.x, q.z) > Catalog.DIRT:
				dig(q)
	for x in range(-3, 4):
		for z in range(-22, 8):
			if Mine.gap(x, z) == 0.0 or z > -2:
				var q := t.mine_spot(Vector3(x, 0, z))
				worst = maxf(worst, depth(q))
	check(worst == 0.0, "Über dem Stollen und davor bleibt alles, wie es ist")
	# Herauskommen: an den steilsten Stellen der Insel, ohne zu springen
	var stuck := 0
	var uphill := 0
	for i in 8:
		var c := meadow(4.0, 0.62)
		if not c.is_finite():
			c = meadow(3.5, 0.45)
		var up := Vector3(t.ground(c.x + 0.5, c.z) - t.ground(c.x - 0.5, c.z), 0, t.ground(c.x, c.z + 0.5) - t.ground(c.x, c.z - 0.5)).normalized()
		for k in 9:
			dig(c)
		var out := 0
		for way in 4:
			put(g.at(c.x, c.z) + Vector3.UP * 0.1)
			await wait(0.2)
			p.bot_wish = up.rotated(Vector3.UP, way * PI / 2)
			await wait(1.1)
			p.bot_wish = Vector3.ZERO
			if Vector2(p.position.x - c.x, p.position.z - c.z).length() > 1.7:   # weiter als der Rand. Dahinter kann schon das nächste Loch liegen
				out += 1
				uphill += int(way == 0)
			if p.position.y < g.height(p.position.x, p.position.z) - 0.1:
				check(false, "Durch den Boden gefallen")
		stuck += int(out < 3)
	check(stuck == 0, "Aus 8 Löchern am Hang kommt man zu Fuß heraus, auch bergauf in %d von 8" % uphill)
	# Sehr viele Löcher
	var took := 0
	var most := 0
	var done := 0
	var low := 9.0
	for i in 2500:
		var q := t.mid + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * 60.0
		var c := t.at(q.x, q.y)
		put(c + Vector3.UP * 0.1)
		g.stats[1].hit_t = 0.0
		inv().slots[5] = null
		var s := Time.get_ticks_usec()
		g.srv_dig(c, hold("shovel"))
		s = Time.get_ticks_usec() - s
		took += s
		most = maxi(most, s)
		if t.ground(q.x, q.y) > Catalog.DIRT:
			low = minf(low, g.height(q.x, q.y))
		done += 1
		if i % 100 == 0:
			await get_tree().physics_frame
	await wait(0.1)
	check(low >= Pits.DRY - 0.02, "Kein Loch reicht ans Meer, tiefste Stelle %.2f m darüber" % low)
	print("      %d weitere Stiche, je %.1f ms, höchstens %.1f ms, %d Felder mit Löchern" % [done, took / 1000.0 / done, most / 1000.0, t.pits.fine.size()])
	check(took / done < 8000, "Ein Stich bleibt auch mit vielen Löchern schnell")
	check(gap_around(Vector3(t.mid.x, 0, t.mid.y), 70.0, 6000) < 0.03, "Der Boden passt überall")
	check(t.heights == PackedFloat32Array(plain), "Die Insel darunter ist unverändert")
	# Speichern und laden
	g.save_path = "user://test_graben.dat"
	g.save()
	var d := Game.saved(g.save_path)
	print("      Löcher im Spielstand: %.1f KB" % (d.map.pits.size() / 1024.0))
	check(d.map.pits.size() < 200000, "Der Spielstand bleibt klein")
	var spots := []
	for i in 2000:
		var x := randf_range(-60, 60)
		var z := randf_range(-60, 60)
		spots.append(Vector3(x, g.height(x, z), z))
	g._clear()
	var s0 := Time.get_ticks_msec()
	check(g._load(), "Laden")
	print("      Laden dauert %d ms" % (Time.get_ticks_msec() - s0))
	t = g.terrain
	check(t.buried_found.has(cell), "Fundstelle auch nach dem Laden verbraucht")
	check(spots.all(func(q): return absf(g.height(q.x, q.z) - q.y) < 0.001), "Nach dem Laden sind alle Löcher wieder da")
	await wait(0.2)
	check(gap_around(Vector3(t.mid.x, 0, t.mid.y), 70.0, 3000) < 0.03, "Und man steht darin richtig")
	# Alter Spielstand ohne Löcher
	d.map.erase("pits")
	d.map.erase("buried_found")
	_store(d)
	g._clear()
	check(g._load() and g.terrain.pits.is_empty() and g.terrain.heights == t.heights, "Ein Spielstand ohne Löcher lädt wie bisher")
	DirAccess.remove_absolute(g.save_path)
	g.save_path = ""
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))
