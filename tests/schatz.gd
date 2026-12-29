extends "res://tests/eimer.gd"
## Schatzkarte zeichnen, ansehen und die Truhe ausgraben, dann eine eigene Flagge malen und hissen, mit Maus und Tastatur.
## Danach Laden aus dem Spielstand, auch aus einem ohne Karten und Flaggen.
## xvfb-run godot --path . --rendering-method gl_compatibility --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/schatz.gd

func pack(d: Dictionary) -> void:
	g.stats[1].inv.slots.fill(null)
	for k in d:
		g.stats[1].inv.add(k, d[k])
	g._send_inv(1)

func mine() -> Dictionary:
	return g.crews[1]

func dig_at(at: Vector3) -> void:
	await go_to(at)
	await hold("shovel")
	await aim(at)
	await frames(30)

func go_to(at: Vector3) -> void:
	p.position = at + Vector3(0, 0.15, 1.6)
	p.position.y = g.height(p.position.x, p.position.z) + 0.15
	await frames(20)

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
	await _treasure()
	await _flag()
	await _saves()
	print("ERGEBNIS: %d Fehler" % fails)
	get_tree().quit(mini(fails, 1))

func _treasure() -> void:
	pack({"shovel": 1, "ink": 1})
	await craft("map")
	check(have("map") == 0 and have("ink") == 1, "Ohne Papier keine Karte")
	pack({"shovel": 1, "ink": 1, "paper": 1})
	var start := Time.get_ticks_usec()
	await craft("map")
	check(have("map") == 1 and have("ink") == 0 and have("paper") == 0, "Aus Tinte und Papier wird eine Schatzkarte")
	var m: Dictionary = mine().map
	var t := g.isles[m.nr]
	check(m.nr >= 1 and m.nr <= Isles.COUNT and g.owner_of(m.nr) == 0 and g.treasure.here.nr == m.nr, "Sie führt zur unbewohnten Insel „%s“" % m.name)
	check(m.at.y > 0.9 and t.slope(m.at.x, m.at.z, 1.0) < 1.0 and not t.at_mouth(m.at.x, m.at.z), "Die Truhe liegt an Land auf ebenem Boden")
	await hold("map")
	await frames(6)
	check("Schatzkarte ansehen" in hud.prompt.text, "In der Hand steht: %s" % hud.prompt.text)
	await mouse(MOUSE_BUTTON_RIGHT)
	await frames(4)
	check(hud.sheet.visible and hud.sheet.info.nr == m.nr, "Rechtsklick rollt die Karte auf")
	await mouse(MOUSE_BUTTON_RIGHT)
	await frames(4)
	check(not hud.sheet.visible, "Noch einmal rollt sie zusammen")
	# hinüber
	p.position = m.at + Vector3(0, 3, 0)
	for i in 2000:
		p.position = Vector3(m.at.x, maxf(m.at.y, 0) + 2.0, m.at.z)
		p.velocity = Vector3.ZERO
		await get_tree().physics_frame
		if t.state == Terrain.AWAKE and g.waiting.is_empty():
			break
	check(t.state == Terrain.AWAKE and absf(t.height(m.at.x, m.at.z) - m.at.y) < 0.02, "Die Insel sieht aus wie gezeichnet")
	var close := g.things.values().filter(func(o): return o.def.kind in ["node", "chest", "deco", "spring"] and o.position.distance_to(m.at) < 2.0)
	check(close.is_empty(), "Über der Truhe steht nichts im Weg")
	var palms: Array = m.marks.filter(func(e): return e[0] == "palm")
	check(palms.all(func(e): return g.things.values().any(func(o): return o.type == "palm" and Vector2(o.position.x, o.position.z).distance_to(e[1]) < 0.1)), "Alle %d gezeichneten Palmen stehen da" % palms.size())
	for c in g.crabs.values():
		c.queue_free()
	g.crabs.clear()
	# daneben graben
	var side := g.at(m.at.x + 6.0, m.at.z)
	for i in 80:   # eine flache, freie Stelle, auf der man auch davor stehen kann
		var q := Vector2.from_angle(i * 0.39) * (5.0 + i * 0.12)
		var spot := g.at(m.at.x + q.x, m.at.z + q.y)
		if g.no_dirt(spot) == "" and t.slope(spot.x, spot.z, 1.6) < 0.6 and g.rooted(spot).all(func(k): return Pits.gap(k, Vector2(spot.x, spot.z) - t.mid) > 1.6):
			side = spot
			break
	for o in g.things.values():   # hohes Gras und lose Steine davor fangen den Blick ab
		if (o.type == "tuft" or o.def.kind == "pickup") and o.position.distance_to(side) < 4.0:
			g.cl_gone(o.id, false)
	await dig_at(side)
	await mouse(MOUSE_BUTTON_LEFT)
	await frames(40)
	check(mine().map.left == Treasure.DIGS, "Daneben liegt nichts")
	var pit := func() -> float: return t.pits.at(side.x - t.mid.x, side.z - t.mid.y)
	side = g.at(side.x, side.z)
	if have("earth") == 1:   # am Strand gibt es keine Erde
		check(pit.call() > 0.1, "Aber ein Loch bleibt")
		await hold("earth")
		await aim(side)
		await frames(30)
		check(hud.prompt.text == "Rechts klicken: Loch zuschütten", "Mit Erde in der Hand steht da: %s" % hud.prompt.text)
		await mouse(MOUSE_BUTTON_RIGHT)
		await frames(40)
		check(pit.call() == 0.0 and have("earth") == 0, "Rechtsklick schüttet es zu")
	await dig_at(m.at)
	check(hud.prompt.text == "Links klicken: nach dem Schatz graben", "Beim Kreuz steht: %s" % hud.prompt.text)
	var kept: Array = g.stats[1].inv.slots.duplicate(true)
	g.stats[1].inv.take("map", 1)
	await mouse(MOUSE_BUTTON_LEFT)
	await frames(40)
	check(mine().map.left == Treasure.DIGS, "Ohne Karte findet man nichts")
	g.stats[1].inv.slots = kept
	g._send_inv(1)
	var n := 0
	while not mine().map.is_empty() and n < 20:
		await aim(g.at(m.at.x, m.at.z))   # das Loch wird tiefer, also mit dem Blick hinterher
		await mouse(MOUSE_BUTTON_LEFT)
		await frames(40)
		n += 1
	check(n == Treasure.DIGS and have("map") == 0 and g.treasure.here.is_empty(), "Nach %d Spatenstichen ist sie da, die Karte ist verbraucht" % n)
	var chest: Thing = g.things.values().filter(func(o): return o.type == "treasure")[0]
	check(Vector2(chest.position.x - m.at.x, chest.position.z - m.at.z).length() < 0.01 and chest.lid != null, "Die Truhe steht beim Kreuz")
	check(m.at.y - chest.position.y > 0.3 and absf(chest.position.y - g.height(m.at.x, m.at.z)) < 0.01, "Und zwar %.2f m tief in ihrem Loch" % (m.at.y - chest.position.y))
	await aim(chest.position + Vector3.UP * 0.3)
	await frames(6)
	check(hud.prompt.text == "E  Truhe öffnen", "Davor steht: %s" % hud.prompt.text)
	await key(KEY_E)
	await frames(20)
	check(have("gold") >= 40 and have("powder") >= 6 and have("ore") >= 6 and have("ball") >= 4 and have("rum") >= 1 and have("saber") + have("spyglass") == 1,
		"Darin: %d Gold, %d Pulver, %d Erz, %d Kugeln, %d Rum und %s" % [have("gold"), have("powder"), have("ore"), have("ball"), have("rum"), "ein Säbel" if have("saber") else "ein Fernglas"])
	# die nächste Karte führt woanders hin, zwei Karten desselben Bündnisses zeigen dasselbe
	pack({"ink": 2, "paper": 2, "shovel": 1})
	await craft("map")
	var next: int = mine().map.nr
	await craft("map")
	check(next != m.nr and mine().map.nr == next and have("map") == 2, "Die nächste Karte führt zu „%s“, eine zweite zeigt dasselbe" % mine().map.name)
	for i in 40:   # immer ein brauchbarer Platz
		mine().map = {}
		g.treasure.ensure(1)
		var x: Dictionary = mine().map
		if x.is_empty() or x.at.y < 0.9 or g.isles[x.nr].at_mouth(x.at.x, x.at.z):
			check(false, "Kein guter Platz: %s" % x.get("name", "nichts gefunden"))

func _flag() -> void:
	p.position = g.camp + Vector3.UP * 0.3
	await frames(90)
	check(g.flags.is_empty() and g.flag_of(1) == null, "Allein und ohne Entwurf weht keine Flagge")
	pack({"ink": 1})
	await hold("ink")
	p.pitch = 0.9   # in den Himmel, am Strand liegt der Krug
	await frames(6)
	check(hud.prompt.text == "Rechts klicken: Flagge gestalten", "Mit Tinte in der Hand steht: %s" % hud.prompt.text)
	await mouse(MOUSE_BUTTON_RIGHT)
	await frames(4)
	var f: FlagPanel = hud.flag
	check(f.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Rechtsklick öffnet das Gestalten")
	await click(f.rows.ground[8])
	await click(f.signs[4])
	await click(f.rows.ink[5])
	await click(f.rows.paint[3])
	check(f.design.ground == 8 and f.design.sign == 4 and f.design.ink == 5 and f.color == 3, "Stoff, Zeichen und Farben gewählt")
	var from := f.face.get_global_rect().position + Vector2(40, 40)
	await drag(from, from + Vector2(200, 0))
	var red := f.dots.count(4)
	check(red > 800, "Der Pinsel malt, %d Punkte" % red)
	await drag(from + Vector2(0, 100), from + Vector2(200, 100))
	check(f.dots.count(4) > red * 1.8, "Zweiter Strich")
	await click(f.undo)
	check(f.dots.count(4) == red, "Rückgängig nimmt ihn zurück")
	await click(f.rows.paint.back())
	await drag(from + Vector2(100, -30), from + Vector2(100, 30))
	check(f.dots.count(4) < red and f.dots.count(4) > red / 2, "Der Radierer wischt weg")
	var art := f.dots.duplicate()
	await click(f.hoist)
	await frames(90)
	check(not f.visible and have("ink") == 0 and mine().flag.sign == 4, "Gehisst, das kostet eine Tinte")
	check(FlagFace.unpack(mine().flag.paint) == art and mine().flag.paint.size() < 3000, "Das Gemalte ist angekommen, %d Bytes" % mine().flag.paint.size())
	check(g.flags.has(0) and g.flag_of(1) != null, "Sie weht auf der Insel, auch wenn man allein ist")
	var was: Dictionary = mine().flag
	pack({"ink": 3})
	for bad in [{}, {"ground": 99, "sign": 1, "ink": 1, "paint": PackedByteArray()}, {"ground": 1, "sign": 1, "ink": 1, "paint": PackedByteArray([1, 2, 3])},
			{"ground": 1, "sign": 1, "ink": 1, "paint": filled(200)}, {"ground": "x", "sign": 1, "ink": 1, "paint": PackedByteArray()}]:
		g.srv_flag(bad)
	check(mine().flag == was and have("ink") == 3, "Unsinn wird abgelehnt")
	await key(KEY_ESCAPE)
	check(hud.pause.visible, "Esc zeigt die Pause")
	hud.show_flag(true)
	await key(KEY_ESCAPE)
	check(not f.visible and not hud.pause.visible, "Esc schließt das Gestalten")

func filled(v: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(FlagFace.W * FlagFace.H)
	b.fill(v)
	return b.compress(FileAccess.COMPRESSION_DEFLATE)

func drag(a: Vector2, b: Vector2) -> void:
	for i in 12:
		var e: InputEventMouse = InputEventMouseButton.new() if i in [0, 11] else InputEventMouseMotion.new()
		if e is InputEventMouseButton:
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = i == 0
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if i < 11 else 0
		e.position = get_viewport().get_screen_transform() * a.lerp(b, minf(i / 10.0, 1.0))
		e.global_position = e.position
		Input.parse_input_event(e)
		await frames(2)

func _saves() -> void:
	pack({"map": 1})
	g.treasure.ensure(1)
	var m: Dictionary = mine().map.duplicate(true)
	var f: Dictionary = mine().flag.duplicate(true)
	g.save_path = "user://test_schatz.dat"
	g.save()
	g._clear()
	check(g._load() and mine().map == m and mine().flag == f, "Karte und Flagge überstehen das Laden")
	var old := Game.saved(g.save_path)
	for k in ["map", "map_was", "flag"]:
		old.crews[1].erase(k)
	var file := FileAccess.open(g.save_path, FileAccess.WRITE)
	file.store_var(old)
	file.close()
	g._clear()
	check(g._load() and not mine().has("flag"), "Ein Spielstand ohne beides lädt")
	await frames(90)
	check(g.flags.is_empty(), "Dort weht noch keine Flagge")
	g.srv_map()
	await frames(5)
	check(not mine().map.is_empty(), "Eine mitgebrachte Karte bekommt ihr Ziel")
	DirAccess.remove_absolute(g.save_path)
	g.save_path = ""
