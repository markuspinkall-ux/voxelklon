extends Node
## Bedient das Spiel über echte Tastatur- und Mausereignisse (braucht ein Fenster, z. B. xvfb-run).
## xvfb-run godot --path . --rendering-method gl_compatibility --fixed-fps 60 -- --solo --frisch --bot=res://tests/bedienung.gd
var g: Game
var p: Player
var hud: Hud
var fails := 0

func check(ok: bool, what: String) -> void:
	print(("ok      " if ok else "FEHLER  ") + what)
	fails += int(not ok)

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func key(k: Key, hold := 2) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await frames(hold if down else 2)

func mouse(b: MouseButton, hold := 2, at := Vector2.ZERO) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = b
		e.pressed = down
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
		await frames(hold if down else 2)

## Klick auf ein Feld der Anzeige
func click(c: Control, b := MOUSE_BUTTON_LEFT) -> void:
	var at := get_viewport().get_screen_transform() * c.get_global_rect().get_center()
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	Input.parse_input_event(m)
	await frames(2)
	await mouse(b, 2, at)
	await frames(2)

func aim(at: Vector3) -> void:
	var d := at - p.cam.global_position
	p.rotation.y = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	await frames(3)

## Tiere laufen zufällig umher. Wer gebissen wird und stirbt, wacht 8 s später anderswo auf, und nichts hier passt mehr
func _physics_process(_dt: float) -> void:
	if g and g.stats.has(1) and g.stats[1].alive:
		g.stats[1].hp = 100.0

func go(at: Vector3, off: Vector3) -> void:
	var q := at + off
	p.position = g.terrain.at(q.x, q.z) + Vector3.UP * 0.15
	await frames(20)

func first(type: String) -> Thing:
	return g.things.values().filter(func(o): return o.type == type)[0]

## Seit dem Ladebildschirm kann die Welt schon existieren, bevor Spieler-Eingaben
## freigegeben werden. Warte auf die echte Spielfreigabe, nicht auf 30 Simulationsframes.
func wait_for_game() -> bool:
	var main := get_node("/root/Main")
	var deadline := Time.get_ticks_msec() + 110000
	while Time.get_ticks_msec() < deadline:
		if main.game and main.game.ready_to_play and main.hud and main.hud.visible and main.game.players.has(1) and not main.entering:
			g = main.game
			hud = main.hud
			p = g.players[1]
			print("Eingabetest: Welt bereit, HUD sichtbar und Ladebildschirm geschlossen")
			await frames(30)
			return true
		await get_tree().process_frame
	push_error("Eingabetest: keine Spielfreigabe nach dem Ladebildschirm")
	get_tree().quit(1)
	return false

func _ready() -> void:
	# Kein GPU-Partikel im Spiel, Zeichnen ist hier unnötig (nur mit --fixed-fps 60)
	RenderingServer.render_loop_enabled = false
	if not await wait_for_game():
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var a := p.position
	await key(KEY_W, 30)
	check(p.position.distance_to(a) > 0.5, "W läuft")
	var e := InputEventMouseMotion.new()
	e.relative = Vector2(200, 0)
	var y := p.rotation.y
	Input.parse_input_event(e)
	await frames(3)
	check(p.rotation.y < y, "Maus dreht")
	# Aufheben und ernten
	for i in 3:
		var it := first("p_stone")
		var had := g.bag.count("stone")
		await go(it.position, Vector3(1.0, 0, 0))
		await aim(it.position + Vector3.UP * 0.15)
		await key(KEY_E)
		if i == 0:
			check(g.bag.count("stone") > had, "E hebt einen Stein auf")
	for k in range(KEY_1,KEY_9+1):
		await key(k as Key)
		check(p.sel == 0, "Unbelegte Zahlentaste ändert die Schnellleiste nicht")
	await mouse(MOUSE_BUTTON_WHEEL_UP)
	check(p.sel == 8, "Mausrad wählt den letzten Schnellleistenplatz")
	for t in [["tuft", "grass", 0.4, 4], ["bamboo", "bamboo", 1.2, 1]]:
		for i in t[3]:
			if g.bag.count(t[1]) >= t[3] * (2 if t[0] == "tuft" else 1) and t[0] == "bamboo":
				break
			var o := first(t[0])
			await go(o.position, Vector3(1.3, 0, 0))
			await aim(o.position + Vector3.UP * t[2])
			await mouse(MOUSE_BUTTON_LEFT, 50)
		check(g.bag.count(t[1]) > 0, "Linke Maustaste erntet: %d %s" % [g.bag.count(t[1]), Catalog.ITEMS[t[1]].name])
	# Handwerk mit der Maus
	await key(KEY_TAB)
	check(hud.bag.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Tab öffnet den Rucksack")
	await frames(3)
	var frame: Control = hud.tip.get_parent().get_parent().get_parent().get_parent()
	var rect := frame.get_global_rect()
	for item in Catalog.ITEMS:
		hud._tip(item)
		await frames(2)
		if frame.get_global_rect() != rect:
			check(false, "Das Inventar ändert seine Größe bei %s" % item)
	hud._tip("")
	await frames(2)
	check(frame is PanelContainer and frame.get_global_rect() == rect, "Das Inventar bleibt bei jedem Hinweis gleich groß")
	var grass := g.bag.count("grass")
	await click(hud.recipe_btns[0][0])
	check(g.bag.count("rope") == 1 and g.bag.count("grass") == grass - 3, "Klick auf Seil macht eins aus 3 Gras")
	await click(hud.recipe_btns[1][0])
	check(g.bag.count("spear") == 1 and g.bag.count("rope") == 0, "Klick auf Speer legt ihn in den Rucksack")
	await click(hud.recipe_btns[2][0])
	check(g.bag.count("pick") == 0 and hud.recipe_btns[2][2]["rope"].text.begins_with("0/1"), "Ohne Seil keine Spitzhacke, die Liste zeigt 0/1")
	# Speer mit der Maus auf Platz 9
	for i in Inv.PACK:
		if g.bag.item_at(i) == "spear" and i != 8:
			await click(hud.cells[i])
			await click(hud.cells[8])
			break
	check(g.bag.item_at(8) == "spear", "und liegt in der Schnellleiste")
	await key(KEY_ESCAPE)
	check(not hud.bag.visible and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "Esc schließt den Rucksack")
	await frames(20)
	check(p.held == "spear" and p.held_node != null, "Der Speer ist in der Hand zu sehen")
	# Krabbe stechen
	var c: Crab = g.crabs.values()[0]
	var cid := c.id
	for i in 12:
		if not g.crabs.has(cid):
			break
		await go(c.position, Vector3(1.8, 0, 0))
		await aim(c.position + Vector3.UP * 0.2)
		await mouse(MOUSE_BUTTON_LEFT)
		await frames(30)
	check(not g.crabs.has(cid), "Krabbe mit dem Speer erlegt")
	# Schuss
	await mouse(MOUSE_BUTTON_WHEEL_DOWN)
	check(p.sel == 0, "Mausrad springt vom letzten zum ersten Schnellleistenplatz")
	await mouse(MOUSE_BUTTON_LEFT)
	await frames(45)
	check(not g.loaded, "Pistole hat ihren einen Schuss abgegeben")
	# Bauen
	g._give(1, "wood", 40)
	await key(KEY_B)
	check(p.building, "B öffnet den Bau")
	for i in 60:
		var q := Vector2.from_angle(i * 0.7) * (14 + i * 0.6)
		p.position = g.terrain.at(q.x, q.y) + Vector3.UP * 0.15
		p.pitch = -0.4
		await frames(6)
		# Ebener Platz: Am Hang läge der Boden so hoch, dass man ihn von unten nicht trifft
		if p.spot.get("why", "x") == "" and p.spot.pos.y - Building._ground(g, p.spot.pos, p.spot.yaw)[0] < 0.5:
			break
	await mouse(MOUSE_BUTTON_LEFT)
	var floors := g.things.values().filter(func(o): return o.type == "h_floor")
	check(floors.size() == 1 and g.bag.count("wood") == 36, "Klick setzt einen Boden für 4 Holz")
	var spot_: Vector3 = floors[0].position if floors.size() == 1 else Vector3.ZERO
	# Freie Sicht: Gras oder eine Krabbe davor finge sonst den Blick ab
	for c_ in g.crabs.values():
		c_.queue_free()
	g.crabs.clear()
	for t in g.things.values():
		if t.def.kind in ["node", "pickup", "deco"] and t.position.distance_to(spot_) < 6.0:
			g._all("cl_gone", [t.id, false])
	await mouse(MOUSE_BUTTON_WHEEL_DOWN)
	check(Catalog.BUILD_BAR[p.piece] == "h_floor" and is_equal_approx(p.turn,deg_to_rad(15)), "Mausrad dreht das Bauteil")
	p.turn=0.0
	await key(KEY_2)
	check(Catalog.BUILD_BAR[p.piece] == "h_wall", "Taste 2 wählt die Wand")
	if floors.size() == 1:
		await go(floors[0].position, Vector3(0, 0, 4.2))
		await aim(floors[0].position + Vector3(0, 0.1, 1.2))
		await frames(4)
		await mouse(MOUSE_BUTTON_LEFT)
		check(g.things.values().any(func(o): return o.type == "h_wall"), "Wand steht am Boden")
		# Der Boden liegt höher als der Sand: hinauflaufen ohne Sprung
		await go(floors[0].position, Vector3(-3.4, 0, 0))
		await aim(floors[0].position + Vector3.UP * 1.6)
		await key(KEY_W, 60)
		await frames(5)
		print("        Füße ", snappedf(p.position.y - floors[0].position.y, 0.01), " über dem Boden, Höhe des Bodens über dem Sand ", snappedf(floors[0].position.y - g.terrain.height(floors[0].position.x - 1.6, floors[0].position.z), 0.01))
		await go(floors[0].position, Vector3(0, 0, -3.0))
		await aim(floors[0].position + Vector3(0, 0, -1.3))
		print("        Im Blick: ", p.look.type if p.look is Thing else p.look, ", Boden ", snappedf(floors[0].position.y - p.position.y, 0.01), " über den Füßen, Abstand ", snappedf(p.position.distance_to(floors[0].position), 0.01))
		await key(KEY_X)
		check(not g.things.values().any(func(o): return o.def.kind == "build"), "X reißt ab, die Wand fällt mit")
	# Steinwand und Abrisswerkzeug aus dem Baumenü
	if floors.size() == 1:
		var o := spot_
		g.stats[1].inv.add("stone", 20)
		g._send_inv(1)
		g._spawn("h_floor", o, 0.0, 0, 1.0, null, 1)
		var base: Thing = g.things.values().filter(func(t): return t.type == "h_floor")[0]
		g._spawn("h_wall", o + Vector3(0, 0.1, 1.5), 0.0, base.id, 1.0, null, 1)
		var rocks := g.bag.count("stone")
		await key(KEY_8)
		await go(o, Vector3(0, 0, 4.2))
		await aim(o + Vector3(0, 1.4, 1.5))
		await frames(4)
		await key(KEY_9)
		await frames(6)
		check(p.ghost_type == "h_stone_low" and "4 Stein" in hud.build_info.text, "Taste 9 ist die halbhohe Steinwand: %s" % hud.build_info.text.replace("\n", ", "))
		await key(KEY_8)
		await frames(6)
		await mouse(MOUSE_BUTTON_LEFT)
		check(g.bag.count("stone") == rocks - 8 and g.things.values().any(func(t): return t.type == "h_stone" and absf(t.rotation.y) < 0.1), "Steinwand steht auf der Seite, von der man schaut")
		await key(KEY_0)
		await frames(3)
		check(p.tearing() and p.doomed.size() == 1 and "Steinwand abreißen" in hud.build_info.text, "Abrisswerkzeug zeigt, was fällt: %s" % hud.build_info.text.replace("\n", ", "))
		await mouse(MOUSE_BUTTON_LEFT)
		await frames(3)
		check(g.bag.count("stone") == rocks and g.things.values().any(func(t): return t.type == "h_wall"), "Klick gibt die Steine zurück")
		var had := g.bag.count("wood")
		await mouse(MOUSE_BUTTON_LEFT)
		await frames(3)
		check(g.bag.count("wood") == had + 4 and not g.things.values().any(func(t): return t.type == "h_wall"), "Danach fällt die Holzwand")
	await key(KEY_B)
	# Tauchen
	var out := Vector2.from_angle(0.4) * (g.terrain.shore(0.4) + 20.0)
	for f in g.fishes.values():
		f.tired = 500.0
	p.position = Vector3(out.x, -1.2, out.y)
	p.pitch = 0.0
	await frames(60)
	check(p.position.y > -1.6 and p.position.y < -1.0, "Schwimmt an der Oberfläche (%.2f)" % p.position.y)
	await key(KEY_CTRL, 60)
	check(p.position.y < -2.2, "Strg taucht ab (%.2f)" % p.position.y)
	await key(KEY_SPACE, 90)
	await frames(30)
	check(p.position.y > -1.6, "Leertaste taucht auf (%.2f)" % p.position.y)
	await key(KEY_ESCAPE)
	check(hud.pause.visible, "Esc öffnet die Pause")
	print("ERGEBNIS: %d Fehler" % fails)
	get_tree().quit(mini(fails, 1))
