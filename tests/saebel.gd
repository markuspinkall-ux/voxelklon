extends "res://tests/ofen.gd"
## Säbel, Patronen und Rum: herstellen, finden, nachladen, trinken.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/saebel.gd

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	p.frozen = true
	g.save_path = ""
	await wait(0.3)
	for c in g.crabs.values():   # eine Krabbe im Weg verdeckt das Skelett
		c.queue_free()
	g.crabs.clear()
	await _make()
	await _reload()
	_bones()
	_chests()
	await _rum()
	_old()
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))

func _make() -> void:
	var at := g.terrain.coast_at(0.5, -6.0)
	put(at + Vector3.UP * 0.2)
	have({"ore": 9, "wood": 2, "rope": 1, "bucket_full": 1, "leaf": 4, "powder": 4})
	craft("saber")
	check(inv().count("saber") == 0, "Ohne Schmelzofen kein Säbel")
	g._spawn("furnace", at + Vector3(1.5, 0, 0), 0.0, 0, 1.0, null, 1)
	craft("saber")
	craft("bullet")
	check(inv().count("saber") == 1 and inv().count("bullet") == 1 and inv().count("ore") == 0, "Am Ofen Säbel und Bleikugel")
	craft("paper")
	check(inv().count("paper") == 2 and inv().count("bucket") == 1, "Papier geschöpft, der Eimer bleibt")
	craft("cartridge")
	check(inv().count("cartridge") == 1 and inv().count("powder") == 2 and inv().count("paper") == 1, "Eine Patrone gewickelt")
	craft("cartridge")
	check(inv().count("cartridge") == 1, "Ohne zweite Kugel keine zweite Patrone")

func _reload() -> void:
	have({"pistol": 1, "cartridge": 1, "stone": 1})
	await get_tree().physics_frame
	g.stats[1].loaded = true
	g._send_inv(1)
	p.select(hold("pistol"))
	p.fire_t = 0.0
	p.attack()
	check(not g.stats[1].loaded, "Geschossen")
	g.srv_load(hold("pistol"))
	check(not g.stats[1].loaded and inv().count("cartridge") == 1, "Sofort nachladen geht nicht")
	check(p.reload(), "Nachladen beginnt")
	await wait(1.0)
	p.select(hold("stone"))
	await wait(0.2)
	check(p.loading == 0.0, "Weggesteckt: abgebrochen")
	p.select(hold("pistol"))
	p.reload()
	await wait(Catalog.RELOAD + 0.3)
	check(g.stats[1].loaded and g.loaded and inv().count("cartridge") == 0, "Nach %d s geladen, Patrone verbraucht" % Catalog.RELOAD)
	p.fire_t = 0.0
	p.attack()
	check(not g.stats[1].loaded and not p.reload(), "Zweiter Schuss, danach ist nichts mehr da")

func _bones() -> void:
	var bone: Thing = all(func(o): return o.def.has("lean"))[0]
	for i in 8:   # von einer Seite kann ein Baum oder Stein davor stehen
		put(bone.position + Vector3(0, 0.2, 1.8).rotated(Vector3.UP, i * TAU / 8))
		p.cam.global_position = p.position + Vector3.UP * Player.EYE
		p.cam.look_at(bone.to_global(bone.def.col[0][0]))
		p.near = null
		p._aim_at()
		if p.look == bone:
			break
		print("verdeckt durch ", p.look.type if p.look is Thing else p.look)
	check(p.look == bone, "Skelett angeschaut")
	g.rng.seed = 7   # sonst schlägt das Zählen ab und zu durch Pech fehl
	var sabers := 0
	for i in 200:
		have({})
		g._set_data(bone.id, null)
		g.srv_use(bone.id, 0)
		var got := [inv().count("saber"), inv().count("gold")]
		sabers += got[0]
		g.srv_use(bone.id, 0)
		if got[0] + mini(got[1], 1) != 1 or got != [inv().count("saber"), inv().count("gold")]:
			check(false, "Skelett gibt genau einmal etwas: %s" % [got])
			break
	check(sabers > 45 and sabers < 95, "Skelett: %d von 200 mit Säbel, sonst Münzen, jedes nur einmal" % sabers)

func _chests() -> void:
	var c: Thing = all(func(o): return o.type == "chest")[0]
	put(c.position + Vector3(0, 0.2, 1.5))
	var n := {"saber": 0, "rum": 0}
	for i in 600:
		have({"finger": 1})
		g._set_data(c.id, null)
		g.srv_use(c.id, 0)
		for k in n:
			n[k] += inv().count(k)
	check(n.saber > 25 and n.saber < 80 and n.rum > 85 and n.rum < 160, "In 600 Truhen %d Säbel und %d Rumflaschen" % [n.saber, n.rum])
	have({"saber": 1})
	for i in 60:
		g._set_data(c.id, null)
		inv().take("rum", 9)
		g.srv_use(c.id, 0)
	check(inv().count("saber") == 1, "Wer einen Säbel hat, findet keinen zweiten")

func _rum() -> void:
	have({"rum": 2})
	g.stats[1].thirst = 100.0
	g.stats[1].hunger = 100.0
	g.srv_eat(hold("rum"))
	check(inv().count("rum") == 1 and p.drunk > 5.9, "Rum getrunken, auch ohne Durst")
	await wait(5.5)
	check(p.drunk > 0.0, "Nach 5,5 s noch verschwommen")
	await wait(0.7)
	check(p.drunk == 0.0, "Nach 6 s wieder klar")
	var c: Thing = all(func(o): return o.type == "crate")[0]
	check(c != null, "Kisten am Strand")

## Skelette aus älteren Spielständen kennen noch keinen Inhalt und lassen sich durchsuchen
func _old() -> void:
	var bone: Thing = all(func(o): return o.def.has("lean"))[0]
	g._set_data(bone.id, null)
	var list: Array = g._thing_list().filter(func(d): return d[0] == bone.id)
	check(list.size() == 1 and list[0][6] == null, "Unberührt gespeichert wie bisher")
	g._set_data(bone.id, true)
	check(g._thing_list().filter(func(d): return d[0] == bone.id)[0][6] == true, "Durchsucht bleibt durchsucht")
