extends "res://tests/bedienung.gd"
## Vom Eimer zum Lehm, nur mit Maus und Tastatur: Ofen, Spaten, Eimer, Erde, Wasser vom Meer und von der Quelle, Lehm.

func have(n: String) -> int:
	return g.bag.count(n)

func recipe(out: String) -> Button:
	for i in Catalog.RECIPES.size():
		if Catalog.RECIPES[i].out == out:
			return hud.recipe_btns[i][0]
	return null

## Rucksack auf, Rezept anklicken, Rucksack zu
func craft(out: String) -> void:
	await key(KEY_TAB)
	hud.recipes.ensure_control_visible(recipe(out))
	await frames(4)
	await click(recipe(out))
	await frames(20)
	await key(KEY_TAB)
	await frames(4)

func hold(n: String) -> void:
	for i in Inv.BAR:
		if g.bag.item_at(i) == n:
			if Inv.gear_slot(p.sel):
				await mouse(MOUSE_BUTTON_WHEEL_DOWN)
			while p.sel != i:
				var down := posmod(i-p.sel,Inv.BAR)
				await mouse(MOUSE_BUTTON_WHEEL_DOWN if down<=Inv.BAR/2 else MOUSE_BUTTON_WHEEL_UP)
			return

func earth(at: Vector3, inland: Vector3) -> void:
	await hold("shovel")
	var side := inland.cross(Vector3.UP)
	for i in 80:   # neben Palmen, Quelle und am Strand geht es nicht
		if have("earth") >= 4:
			break
		var way := inland * (3.0 + i % 10 * 0.8) + side * (i / 10 * 1.5 * (1 if i / 10 % 2 else -1))
		var q := g.at(at.x + way.x + inland.x, at.z + way.z + inland.z)
		var isle := g.isle_of(q)
		if g.no_dirt(q) != "" or isle.pits.stab(isle, Vector2(q.x - isle.mid.x, q.z - isle.mid.y), g.rooted(q)).why != "":
			continue
		await go(at, way)
		await aim(p.position + inland)
		await frames(4)
		# Ein Grasbüschel, Stein oder eine Palme davor, oder der Blick trifft am Hang doch näher an Quelle, Palme oder Strand als gerechnet
		if ["ernten", "aufheben", "Spitzhacke", "Zu nah", "weiter oben"].any(func(w): return w in hud.prompt.text):
			continue
		check("Erde stechen" in hud.prompt.text, "Im Gras steht: %s" % hud.prompt.text)
		await mouse(MOUSE_BUTTON_LEFT)
		await frames(50)
	check(have("earth") == 4, "Mit dem Spaten %d Erde gestochen" % have("earth"))

func clay() -> void:
	var before := have("clay")
	await craft("clay")
	check(have("clay") == before + 4 and have("earth") == 0, "Daraus werden %d Lehm" % (have("clay") - before))
	check(have("bucket") == 1 and have("bucket_full") == 0 and have("bucket_salt") == 0, "Der Eimer ist wieder leer und bleibt")

func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.players.has(main.game.me)):
		await get_tree().physics_frame
	g = main.game
	hud = main.hud
	p = g.players[g.me]
	await frames(60)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if Net.args.has("frisch"):   # sonst steht es schon im Spielstand
		g.stats[1].inv.slots.fill(null)
		for e in [["furnace", 1], ["stone", 3], ["bamboo", 1], ["ore", 5]]:
			g.stats[1].inv.add(e[0], e[1])
		g._send_inv(1)
	await frames(10)
	check(have("furnace") == 1 and have("ore") == 5, "Ofen, Erz, Stein und Bambus im Rucksack")
	# Einen ebenen Platz im Gras suchen, an dem der Ofen auch wirklich stehen darf
	var at := Vector3.ZERO
	var free := false
	var clutter := ["palm", "bamboo", "pile", "ore_pile", "barrel", "crate", "chest"]   # liegt zufällig verteilt, sonst bleibt auf dichten Inseln kein Platz
	await hold("furnace")
	for i in 6000:   # erst die ebensten Stellen, dann auch leicht geneigte
		at = g.home.coast_at(i * 0.7, -16.0 - (i % 9))
		if at.y > 2.4 and at.y < 7.0 and g.home.slope(at.x, at.z, 3.0) < 0.4 + i / 1000 * 0.15 and not g.home.at_mouth(at.x, at.z, 3.0) and g.no_dirt(at) == "" and g.things.values().all(func(t): return t.def.has("soft") or t.def.kind == "pickup" or t.type in clutter or t.position.distance_to(at) > 4.0):
			for t in g.things.values():
				if t.type in clutter and t.position.distance_to(at) < 4.0:
					g.cl_gone(t.id, false)
			await go(at, Vector3(0, 0, 3.0))
			await aim(at)
			await frames(6)
			if p.spot.get("why", "-") == "":
				free = true
				break
			print("Kein Platz für den Ofen: ", p.spot.get("why", "kein Umriss"))
	check(free, "Ein freier Platz für den Ofen")
	await mouse(MOUSE_BUTTON_LEFT)
	await frames(30)
	check(g.things.values().any(func(t): return t.type == "furnace") and have("furnace") == 0, "Ofen aufgestellt")
	await craft("shovel")
	await craft("bucket")
	check(have("shovel") == 1 and have("bucket") == 1 and have("ore") == 0, "Am Ofen Spaten und Eimer gebaut")
	var inland := Vector3(g.home.position.x - at.x, 0, g.home.position.z - at.z).normalized()
	await earth(at, inland)
	await craft("clay")
	check(have("clay") == 0 and have("earth") == 4, "Ohne Wasser kein Lehm")
	check("erst mit Wasser füllen" in hud.recipe_btns.filter(func(e): return e[1].has("bucket_full") and e[1].has("earth"))[0][2].bucket_full.text, "Das Rezept sagt, dass der Eimer Wasser braucht")
	# Meer
	await hold("bucket")
	var sea := g.home.coast_at(1.0, 0.5)
	for o in g.things.values():   # Muscheln vor den Füßen gehen beim Drücken von E vor
		if o.type == "p_mussel_raw" and o.position.distance_to(sea) < 7.0:
			g.cl_gone(o.id, false)
	await go(sea, Vector3.ZERO)
	await aim(g.home.coast_at(1.0, 4.0))
	await frames(6)
	check(hud.prompt.text == "E  Eimer füllen", "Am Meer steht: %s" % hud.prompt.text)
	await key(KEY_E)
	await frames(20)
	check(have("bucket_salt") == 1 and have("bucket_full") == 0 and have("bucket") == 0, "E füllt den Eimer am Meer mit Salzwasser")
	await hold("bucket_salt")
	var thirst_before: float = g.stats[1].thirst
	await mouse(MOUSE_BUTTON_RIGHT)
	await frames(20)
	check(have("bucket") == 1 and have("bucket_salt") == 0 and g.stats[1].thirst <= thirst_before, "Salzwasser wird ausgegossen, nicht getrunken")
	await hold("bucket")
	await key(KEY_E)
	await frames(20)
	check(have("bucket_salt") == 1, "Eimer kann erneut gefüllt werden")
	await clay()
	# Vom trockenen Land aus aufs Wasser geschaut, per Mausklick
	await earth(at, inland)
	await hold("bucket")
	await go(g.home.coast_at(1.0, -2.0), Vector3.ZERO)
	await aim(p.position + (p.position - g.home.position).normalized() * 20.0)
	await frames(30)
	await mouse(MOUSE_BUTTON_RIGHT)
	await frames(20)
	check(have("bucket") == 1, "Ohne Wasser vor sich bleibt der Eimer leer: %s" % hud.prompt.text)
	await aim(g.home.coast_at(1.0, 1.5))
	await frames(30)
	await mouse(MOUSE_BUTTON_LEFT)
	await frames(20)
	check(have("bucket_salt") == 1 and have("bucket_full") == 0, "Mausklick füllt ihn vom Strand aus mit Salzwasser")
	await clay()
	await earth(at, inland)
	# Quelle: der Eimer steckt in der Tasche, in der Hand ist der Spaten
	var spring: Thing = g.things.values().filter(func(t): return t.type == "spring" and g.isle_of(t.position) == g.home)[0]
	await hold("shovel")
	await go(spring.position, Vector3(0, 0, 2.0))
	await aim(spring.position + Vector3.UP * 0.35)
	await frames(6)
	check(hud.prompt.text == "E  Eimer füllen", "An der Quelle steht: %s" % hud.prompt.text)
	await key(KEY_E)
	await frames(20)
	check(have("bucket_full") == 1 and have("bucket") == 0, "E füllt den Eimer, auch wenn er nicht in der Hand ist")
	await clay()
	await hold("bucket")
	await aim(spring.position + Vector3.UP * 0.35)
	await frames(30)
	await mouse(MOUSE_BUTTON_RIGHT)
	await frames(20)
	check(have("bucket_full") == 1, "Mit dem Eimer in der Hand geht es auch per Mausklick")
	print("ERGEBNIS: %d Fehler" % fails)
	get_tree().quit(mini(fails, 1))
