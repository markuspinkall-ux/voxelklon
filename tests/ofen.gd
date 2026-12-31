extends "res://tests/runden.gd"
## Schmelzofen, Spaten, Erde, Erz, Eimer, Lehm und was man damit am Haus macht.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/ofen.gd

func have(d: Dictionary) -> void:
	inv().slots.fill(null)
	inv().gold = 0 # Testfixture: auch das persönliche Konto zurücksetzen
	for k in d:
		inv().add(k, d[k])

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	p.frozen = true
	g.save_path = ""
	await wait(0.3)
	for c in g.crabs.values():
		c.queue_free()
	g.crabs.clear()
	# Ofen
	var piles := all(func(t): return t.type == "ore_pile")
	check(piles.size() == Catalog.ORES, "%d Erzhaufen auf der Insel" % piles.size())
	var bones := func(o) -> bool: return o.type in ["bones", "bones_tree"]
	check(all(bones).size() == 1, "Ein Skelett auf der Anfangsinsel")   # vor dem Bauen, denn ein Haus räumt weg, was unter ihm liegt
	have({"stone": 15, "powder": 2, "flint": 2, "bamboo": 1})
	craft("furnace")
	check(inv().count("furnace") == 1 and inv().count("stone") == 3 and inv().count("powder") == 0, "Schmelzofen hergestellt")
	craft("shovel")
	check(inv().count("shovel") == 0, "Ohne Ofen kein Spaten")
	var at := Vector3.ZERO
	var free := false   # was wächst, liegt jedes Mal woanders, darum so lange suchen, bis wirklich Platz ist
	for i in 6000:
		at = g.terrain.coast_at(i * 0.7, -16.0 - (i % 9))
		if at.y > 2.2 and at.y < 7.0 and g.terrain.slope(at.x, at.z, 3.0) < 0.5 and g.things.values().all(func(t): return t.def.has("soft") or t.def.kind == "pickup" or t.type in ["palm", "bamboo"] or t.position.distance_to(at) > 4.0):
			for t in g.things.values():   # sonst gibt es auf dicht bewachsenen Inseln keinen Platz
				if t.type in ["palm", "bamboo"] and t.position.distance_to(at) < 4.0:
					g.cl_gone(t.id, false)
			free = true
			break
	check(free, "Ein freier Platz für den Ofen")
	put(at + Vector3(0, 0.1, 2.5))
	await wait(0.2)
	g.srv_place("furnace", at, 0.0, 0, hold("furnace"))
	var f := all(func(t): return t.type == "furnace")
	check(f.size() == 1 and inv().count("furnace") == 0, "Er steht")
	craft("shovel")
	check(inv().count("shovel") == 1 and inv().count("stone") == 0 and inv().count("bamboo") == 0, "Daneben entsteht der Spaten")
	# Der Enterhaken muss im Rucksack sichtbar sein und als Werkzeug auswählbar sein.
	var before_hook:=inv().slots.duplicate(true)
	have({"ore":4,"rope":8,"wood":2})
	craft("grapple")
	check(inv().count("grapple")==1 and inv().count("ore")==0 and inv().count("rope")==0 and inv().count("wood")==0,"Enterhaken hergestellt und gutgeschrieben")
	check(Hud.icon("grapple")!=null,"Enterhaken besitzt ein Inventarsymbol")
	var hook:=Catalog.item_model("grapple")
	check(hook.find_children("*","MeshInstance3D",true,false).size()>0,"Enterhaken besitzt ein 3D-Modell")
	hook.free()
	var slot:=hold("grapple")
	if slot>=0:
		inv().equip_quick(slot)
	check(inv().count("grapple")==1 and inv().item_at(Inv.EQUIP+2)=="grapple","Enterhaken ist als Werkzeug ausrüstbar")
	inv().slots=before_hook
	# Erde
	# Vier Stiche an einer Stelle gehen nur, wenn weder Palmen noch Haufen oder der Ofen im Weg sind
	var dirt := Vector3.ZERO
	for i in 3000:
		dirt = g.terrain.coast_at(i * 0.37, -17.0 - i % 14)
		if dirt.y > 3.0 and g.no_dirt(dirt) == "" and g.terrain.pits.stab(g.terrain, Vector2(dirt.x, dirt.z), g.rooted(dirt), Pits.CORE, Pits.STAB * 4.0).why == "" \
				and g.rooted(dirt).all(func(k): return Pits.gap(k, Vector2(dirt.x, dirt.z)) > 2.5):
			break
	put(dirt + Vector3(1.0, 0.3, 0))
	for i in 4:
		g.stats[1].hit_t = 0.0
		g.srv_dig(dirt, hold("shovel"))
	check(inv().count("earth") == 4, "Vier Stiche, %d Erde" % inv().count("earth"))
	var beach := g.terrain.coast_at(1.0, -2.0)
	put(beach)
	await wait(0.1)
	g.stats[1].hit_t = 0.0
	g.srv_dig(beach, hold("shovel"))
	check(inv().count("earth") == 4, "Im Sand gibt es keine Erde")
	# Erz und Eimer
	inv().add("pick", 1)
	for o in piles.slice(0, 3):
		put(o.position + Vector3(1.4, 0.2, 0))
		for i in 6:
			g.stats[1].hit_t = 0.0
			g.srv_hit(o.id, hold("pick"))
	check(inv().count("ore") == 6 and all(func(t): return t.type == "ore_pile").size() == Catalog.ORES - 3, "Drei Haufen ergeben %d Erz" % inv().count("ore"))
	craft("bucket")
	check(inv().count("bucket") == 0, "Weit weg vom Ofen kein Eimer")
	put(at + Vector3(0, 0.1, 2.5))
	craft("bucket")
	check(inv().count("bucket") == 1 and inv().count("ore") == 1, "Aus 5 Erz wird ein Eimer")
	# Wasser
	var spring: Thing = all(func(t): return t.type == "spring")[0]
	put(spring.position + Vector3(0, 0.3, 2.0))
	g.srv_use(spring.id, hold("bucket"))
	check(inv().count("bucket_full") == 1 and inv().count("bucket") == 0, "An der Quelle gefüllt")
	g.stats[1].thirst = 10.0
	g.srv_eat(hold("bucket_full"))
	check(g.stats[1].thirst >= 99.0 and inv().count("bucket") == 1, "Ausgetrunken, der Eimer bleibt")
	g.srv_use(spring.id, hold("bucket"))
	craft("clay")
	check(inv().count("clay") == 4 and inv().count("earth") == 0 and inv().count("bucket") == 1, "Mit 4 Erde entstehen %d Lehm, der Eimer bleibt" % inv().count("clay"))
	# Haus: Boden mit Holzwand, Tür, einer offenen Seite und einem Giebel
	have({"clay": 40, "stone": 20, "wood": 20})
	var b := at
	for i in 400:
		b = g.terrain.coast_at(i * 0.37, -14.0 - (i % 13))
		if b.distance_to(at) > 9.0 and Building.check(g, "h_floor", Vector3(b.x, Building._ground(g, b, 0.0)[1] + 0.02, b.z), 0.0, 0, b) == "":
			break
	b.y = Building._ground(g, b, 0.0)[1] + 0.02
	put(b + Vector3(0, 0.3, 0))
	await wait(0.1)
	g.srv_place("h_floor", b, 0.0, 0, 0)
	var floor_: Thing = all(func(t): return t.type == "h_floor")[0]
	var spot := func(type: String, turn: float) -> Array:
		for c in Building.places(g.things, type, b):
			if absf(angle_difference(c[1], turn)) < 0.1 and not Building.taken(g.things, type, c[0], c[1]):
				return c
		return []
	for e in [["h_wall", 0.0], ["h_doorway", PI / 2]]:
		var c: Array = spot.call(e[0], e[1])
		g.srv_place(e[0], c[0], c[1], c[2], 0)
	var wall: Thing = all(func(t): return t.type == "h_wall")[0]
	var door: Thing = all(func(t): return t.type == "h_doorway")[0]
	var had := inv().count("clay")
	g.srv_place("h_clay", wall.position, wall.rotation.y, wall.id, 0)
	g.srv_place("h_clay_door", door.position, door.rotation.y, door.id, 0)
	check(inv().count("clay") == had - 5 and all(func(t): return t.type in ["h_clay", "h_clay_door"]).size() == 2, "Holzwand und Türwand mit Lehm verkleidet")
	g.srv_place("h_stone", wall.position, wall.rotation.y, wall.id, 0)
	check(all(func(t): return t.type == "h_stone").is_empty(), "Auf Lehm passt keine hohe Steinwand")
	var open: Array = spot.call("h_clay_fill", PI)
	g.srv_place("h_clay_fill", open[0], open[1], open[2], 0)
	check(all(func(t): return t.type == "h_clay_fill").size() == 1, "Offene Seite mit Lehm geschlossen")
	var top: Array = spot.call("h_clay_gable", 0.0)
	g.srv_place("h_clay_gable", top[0], top[1], top[2], 0)
	check(all(func(t): return t.type == "h_clay_gable").size() == 1, "Offener Giebel mit Lehm geschlossen")
	var w2: Array = spot.call("h_wall", -PI / 2)
	g.srv_place("h_wall", w2[0], w2[1], w2[2], 0)
	var second: Thing = all(func(t): return t.type == "h_wall" and t.id != wall.id)[0]
	g.srv_place("h_stone", second.position, second.rotation.y, second.id, 0)
	g.srv_place("h_clay", second.position, second.rotation.y, second.id, 0)
	check(all(func(t): return t.type == "h_stone").size() == 1 and all(func(t): return t.type == "h_clay").size() == 1, "Auf Stein hält kein Lehm")
	check(Building.target(g, wall).type == "h_clay", "Der Lehm schützt die Wand dahinter")
	var before := inv().count("clay")
	g.srv_demolish(wall.id)
	check(inv().count("clay") == before + 3 and g.things.has(wall.id), "Abreißen gibt den Lehm zurück, die Holzwand bleibt")
	g.srv_demolish(f[0].id)
	check(not g.things.has(f[0].id) or f[0].position.distance_to(p.position) > 6.5, "Ofen eingepackt oder außer Reichweite")
	# Arnis Wurstfinger: in 80 von 100 Truhen, aber für jeden nur einmal, und man wird ihn nicht los
	var chest: Thing = all(func(t): return t.type == "chest")[0]
	put(chest.position + Vector3(1.2, 0.2, 0))
	var hits := 0
	for i in 200:
		have({})
		chest.data = null
		g.srv_use(chest.id, 0)
		hits += inv().count("finger")
	check(hits > 135 and hits < 185, "%d von 200 Truhen enthalten Arnis Wurstfinger" % hits)
	have({"finger": 1})
	for i in 20:
		chest.data = null
		g.srv_use(chest.id, 0)
	check(inv().count("finger") == 1, "Wer ihn hat, findet keinen zweiten")
	var where := func() -> int: return range(Inv.SIZE).filter(func(i): return inv().item_at(i) == "finger")[0]
	g.srv_inv("dropall", where.call())
	g.srv_inv("left", where.call())
	g.srv_inv("drop", Inv.HAND)
	for i in Inv.PACK:
		if inv().slots[i] == null:
			inv().slots[i] = ["stone", 64]
	g.srv_inv("close", 0)
	check(inv().count("finger") == 1 and all(func(t): return t.type == "p_finger").is_empty(), "Wegwerfen geht nicht, auch nicht bei vollem Rucksack")
	g.hurt_player(1, 500.0, Vector3.ZERO)
	await wait(8.5)
	check(inv().count("finger") == 1, "Nach dem Tod ist er noch da")
	# Skelette: auf jeder unbewohnten oder Heimatinsel genau eins, nicht in Marineposten oder der neutralen Pirates Bar.
	var kinds := {"bones": 0, "bones_tree": 0}
	for t in g.isles.slice(1):
		t.generate(t.form.seed)
		var list := Isles.stock(t)
		var found := list.filter(func(e): return kinds.has(e[0]))
		if t.form.has("harbor"):
			check(found.is_empty(), "%s: friedliche Insel ohne Skelette" % t.form.name)
			continue
		if t.form.has("navy"):
			check(found.is_empty() and list.filter(func(e): return e[0]=="navy_chest").size()==NavyOutpost.loot_spots(t).size(), "%s: bewohnter Marineposten mit Loot statt Skelett" % t.form.name)
			continue
		if found.size() != 1:
			check(false, "%s hat %d Skelette" % [t.form.name, found.size()])
			continue
		kinds[found[0][0]] += 1
		if found[0][0] == "bones_tree" and not list.any(func(e): return e[0] == "palm" and e[1].distance_to(found[0][1]) < 0.8):
			check(false, "Kein Baum hinter dem Skelett auf %s" % t.form.name)
	check(kinds.bones > 5 and kinds.bones_tree > 5 and kinds.bones + kinds.bones_tree == Isles.COUNT + Isles.HOMES, "Andere Inseln: %d im Sand, %d am Baum" % [kinds.bones, kinds.bones_tree])
	# Alter Spielstand ohne Erz und Skelett
	g.save_path = "user://test_ofen.dat"
	g.save()
	var old := Game.saved(g.save_path)
	old.erase("ore")
	old.things = old.things.filter(func(o): return not o[1] in ["ore_pile", "bones", "bones_tree"])
	_store(old)
	g._clear()
	check(g._load() and all(func(t): return t.type == "ore_pile").size() == Catalog.ORES, "Alter Spielstand bekommt %d Erzhaufen" % all(func(t): return t.type == "ore_pile").size())
	check(all(bones).size() == 1 and all(bones)[0].position.distance_to(b) > 4.0, "Und ein Skelett, nicht im Haus")
	check(all(func(t): return t.type == "h_clay_fill").size() == 1, "Lehm übersteht das Laden")
	DirAccess.remove_absolute(g.save_path)
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))
