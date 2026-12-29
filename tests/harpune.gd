extends "res://tests/ofen.gd"
## Harpune: herstellen, zwei Treffer für einen Hai, Steak braten und essen, was sie sonst trifft und was nicht.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/harpune.gd

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	p.frozen = true
	g.save_path = ""
	await wait(0.3)
	_make()
	await _hunt()
	await _others()
	await _cook()
	_again()
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))

func _make() -> void:
	put(g.terrain.coast_at(0.5, -6.0) + Vector3.UP * 0.2)
	have({"ore": 8, "wood": 3, "bamboo": 1, "rope": 2})
	craft("harpoon")
	check(inv().count("harpoon") == 0, "Ohne Schmelzofen keine Harpune")
	g._spawn("furnace", p.position + Vector3(1.5, 0, 0), 0.0, 0, 1.0, null, 1)
	craft("harpoon")
	check(inv().count("harpoon") == 1 and inv().slots.filter(func(s): return s != null).size() == 1, "Am Ofen Harpune gemacht, alles verbraucht")
	check(Catalog.ORES * Catalog.ORE >= 8, "Das Erz einer Insel reicht")

func shark() -> Fish:
	return g.fishes.values().filter(func(f): return f.kind == "shark")[0]

## Stellt das Tier seewärts vor den Schützen und zielt mit dem echten Strahl
func aim(f: Node3D, d: float) -> void:
	var out := Vector3(cos(0.3), 0, sin(0.3))
	for i in 3:   # der Strahl sieht ein versetztes Tier erst nach dem nächsten Schritt
		f.position = p.position + out * d + Vector3.UP * 0.6
		f.prey = 0
		f.tired = 3.0
		f.goal = f.position + out * 5.0
		await get_tree().physics_frame
	p.cam.global_position = p.position + Vector3.UP * Player.EYE
	p.cam.look_at(f.position)

func shoot() -> void:
	p.reel = 0.0
	p.fire_t = 0.0
	g.stats[1].erase("harpoon_at")
	p.attack()

func _hunt() -> void:
	p.set_process(false)
	for f in g.fishes.values():
		if f.kind != "shark":
			f.queue_free()
			g.fishes.erase(f.id)
	for f in g.fishes.values().slice(1):   # der zweite Hai schwimmt weit weg
		f.position = f._sea(3.6, 30.0)
		f.tired = 9999.0
	var f := shark()
	var at := g.terrain.coast_at(0.3, 18.0)
	p.set_physics_process(false)
	put(Vector3(at.x, -3.0, at.z))
	have({"harpoon": 1, "spear": 1, "saber": 1, "pistol": 1})
	await get_tree().physics_frame
	# Alles andere tötet ihn nicht
	for item in ["spear", "saber"]:
		for i in 12:
			f.position = p.position + Vector3(2, 0, 0)
			g.stats[1].hit_t = 0.0
			g.srv_stab(f.id, hold(item))
	for i in 3:
		g.stats[1].loaded = true
		g.srv_shot(hold("pistol"), p.position, f.position, f.id)
	check(g.fishes.has(f.id) and f.hp == 90.0 and inv().count("shark_raw") == 0, "Speer, Säbel und Pistole töten keinen Hai")
	check(f.tired > 100.0 and f.prey == 0, "Sie vertreiben ihn aber")
	# Zwei Treffer mit der Harpune
	p.select(hold("harpoon"))
	await aim(f, 15.0)
	shoot()
	check(is_instance_valid(p.bolt) == g.visual and f.hp == 90.0, "Der Pfeil ist unterwegs, noch kein Treffer")
	p.fire_t = 0.0
	p.attack()
	g.srv_harpoon(hold("harpoon"), p.position, f.position, f.id)
	await wait(0.6)
	check(f.hp == 45.0 and f.tired > 3.0, "Ein Treffer trotz drei Schüssen, der Hai flieht")
	p.set_physics_process(true)
	await wait(Catalog.HARPOON_LOAD + 0.1)
	p.set_physics_process(false)
	check(p.reel <= 0.0, "Nach %d s ist das Seil aufgewickelt" % Catalog.HARPOON_LOAD)
	put(Vector3(at.x, -3.0, at.z))
	p.cam.global_position = p.position + Vector3.UP * Player.EYE
	g.srv_harpoon(hold("harpoon"), p.position, p.position + Vector3(0, 0, -50), f.id)
	await wait(1.3)
	check(f.hp == 45.0, "Weiter als das Seil reicht sie nicht")
	await aim(f, 30.0)
	shoot()
	await wait(1.0)
	check(not g.fishes.has(f.id) and inv().count("shark_raw") == 1, "Zweiter Treffer aus 30 m: tot, ein Haifischsteak im Rucksack")
	await wait(5.2)
	check(not is_instance_valid(f), "Der tote Hai verschwindet")

func _others() -> void:
	var at := g.terrain.coast_at(0.3, 18.0)
	put(Vector3(at.x, -3.0, at.z))
	for e in [["tuna", 1], ["kraken", 5]]:
		var f := g._make_fish(60001, e[0], p.position + Vector3(0, 0, -8))
		f.set_physics_process(false)
		var n := 0
		while g.fishes.has(60001) and n < 9:
			n += 1
			g.stats[1].hp = 100.0
			g.stats[1].alive = true
			await aim(f, 8.0)
			shoot()
			await wait(0.4)
		check(n == e[1], "%s: %d Treffer" % [e[0], n])
		g.dead_crabs.clear()
	check(inv().count("tuna_raw") == 1 and inv().count("ink") == 1, "Thunfisch und Tinte bekommen")

func _cook() -> void:
	put(g.terrain.coast_at(0.5, -6.0) + Vector3.UP * 0.2)
	for c in g.crabs.values():   # sonst kommt manchmal ein Krokodil, eine Schlange oder eine Krabbe, während es brät
		c.queue_free()
	g.crabs.clear()
	g._spawn("fire", p.position + Vector3(1.2, 0, 0), 0.0, 0, 1.0, null, 1)
	var fire: Thing = all(func(t): return t.type == "fire")[0]
	g.stats[1].hunger = 30.0
	g.stats[1].thirst = 20.0
	g.srv_eat(hold("shark_raw"))
	check(inv().count("shark_raw") == 1 and g.stats[1].hunger < 31.0, "Roh kann man es nicht essen")
	g.srv_use(fire.id, hold("shark_raw"))
	check(inv().count("shark_raw") == 0, "Liegt auf dem Feuer")
	await wait(Catalog.COOK_TIME + 0.3)
	g.srv_use(fire.id, 8)
	check(inv().count("shark_cooked") == 1, "Gebraten")
	g.stats[1].hunger = 30.0
	g.stats[1].thirst = 20.0
	g.srv_eat(hold("shark_cooked"))
	check(absf(g.stats[1].hunger - 70.0) < 0.5 and absf(g.stats[1].thirst - 60.0) < 0.5 and inv().count("shark_cooked") == 0, "Hunger und Durst je 40 mehr")

## Ein Spieltag Ruhe, auch nach dem Speichern, dann schwimmen wieder zwei
func _again() -> void:
	for f in g.fishes.values():
		if f.kind == "shark":
			g.fishes.erase(f.id)
			f.queue_free()
	var count := func() -> int: return g.fishes.values().filter(func(f): return f.kind == "shark" and f.isle == g.terrain).size()
	g._stock(g.terrain)
	check(count.call() == 0 and g.slain.has(1000), "Nach der Jagd kommt nicht gleich der nächste")
	g.clock += Catalog.DAY * 1.01
	g._stock(g.terrain)
	check(count.call() == Fish.COUNT.shark, "Einen Tag später wieder %d Haie" % count.call())
	check(Inv.new([["pistol", 1], ["gold", 5]]).count("gold") == 5, "Alte Rucksäcke laden wie bisher")
