extends "res://tests/runden.gd"
## Ist der Riesenkrake allein zu schaffen? Spielt wie ein einzelner Mensch: Breitseite vom Steuer, und ab zwei Lecks hinunter zum Flicken.
## Danach dasselbe mit einem Spielstand von früher, dessen Schiff mitten in der Zone liegt.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --zone --bot=res://tests/seemonster_allein.gd

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.big and main.game.aboard(1)):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	var zs := g.zones
	var z: Dictionary = zs.list[0]
	var s := g.big
	g.rng.seed = int(Net.args.get("wuerfel", "1"))
	await wait(0.3)
	g.cl_halt(s.id, zs.outside(Vector3(z.mid.x, Catalog.SHIP_Y, z.mid.y), 20.0), -PI / 2)
	p.deck = ShipDeck.HELM
	await wait(0.3)
	g.srv_helm(true)
	zs.answer(true)
	await wait(0.2)
	g.cl_halt(s.id, Vector3(z.mid.x + 60, Catalog.SHIP_Y, z.mid.y), 0.4)
	await wait(1.0)
	var k: Giant = zs.beasts[0]
	g._set_data(s.id, s.data.merged({"leaks": [], "water": 0.0}))
	var t := 0.0
	var worst := 0.0
	var patched := 0
	var balls := 0
	while is_instance_valid(s) and k.mode != Giant.DIE and g.stats[1].alive and t < 900.0:
		worst = maxf(worst, s.data.get("water", 0.0))
		if s.data.leaks.size() >= 2 or (not s.data.leaks.is_empty() and k.mode == Giant.DIVE):
			g.srv_helm(false)
			await wait(7.0)   # Weg nach unten
			t += 7.0
			if g.bag.count("wood") < 12:
				p.deck = ShipDeck.STORE + Vector3(0, 0, 0.9)
				await wait(1.0)
				for i in Battle.STORE:
					if s.data.store[i] != null and s.data.store[i][0] == "wood":
						g.battle.srv_store("out", i)
						break
			while is_instance_valid(s) and g.stats[1].alive and not s.data.leaks.is_empty():
				var at: Vector3 = s.data.leaks[0]
				p.deck = Vector3(signf(at.x) * 1.6, ShipDeck.HOLD, at.z)
				await wait(1.5)
				t += 1.5
				g.battle.srv_patch()
				patched += 1
				if Net.args.has("laut"):
					print("  flicken ", at, " Leben ", g.stats[1], " Holz ", g.bag.count("wood"), " Deck ", p.deck)
			await wait(6.0)
			t += 6.0
			if not is_instance_valid(s) or not g.stats[1].alive:
				break
			p.deck = ShipDeck.HELM
			await wait(0.4)
			g.srv_helm(true)
		if k.mode == Giant.FIGHT:
			p.rotation.y = s.rotation.y - k.side * PI / 2
			var flying := g.battle.shots.size()
			g.battle.srv_broadside(k.side > 0.0)
			balls += g.battle.shots.size() - flying
		await wait(1.5)
		t += 1.5
		if Net.args.has("laut"):
			print("%d s, Modus %d, Leben %d, Lecks %d, Wasser %d %%, Kugeln %d" % [t, k.mode, k.hp, s.data.leaks.size() if is_instance_valid(s) else -1, worst * 100, balls])
	check(k.mode == Giant.DIE and g.stats[1].alive, "Allein besiegt nach %d s, %d Lecks geflickt, höchstens %d %% Wasser, %d Kugeln" % [t, patched, worst * 100, balls])
	if fails > 0:
		print("ERGEBNIS: verloren, ", g.stats[1])
		get_tree().quit(1)
		return
	# Ein Spielstand, den es vor den Zonen gab
	await wait(Giant.DEATH + 1.0)
	g.save_path = "user://zonentest.dat"
	s.net_pos = Vector3(z.mid.x, Catalog.SHIP_Y, z.mid.y)
	s.position = s.net_pos
	s.level = s.net_pos.y
	g.save()
	var d := Game.saved(g.save_path)
	check(d.has("zones") and not d.zones.is_empty(), "Der Sieg steht im Spielstand")
	d.erase("zones")
	var f := FileAccess.open(g.save_path, FileAccess.WRITE)
	f.store_var(d)
	f.close()
	var had: Dictionary = s.data.guns
	g._clear()
	check(g._load(), "Ein alter Spielstand lädt")
	s = g.crew_ship(1)
	check(s != null and Zones.edge(z, s.position) > Zones.OUT and s.data.guns == had and zs.list[0].mid == z.mid, "Das Schiff liegt samt Kanonen vor der Zone")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(g.save_path))
	g.save_path = ""
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))
