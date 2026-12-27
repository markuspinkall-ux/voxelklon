extends Node
## Bedient das Spiel über echte Tastatur- und Mausereignisse (braucht ein Fenster, z. B. xvfb-run).
## xvfb-run godot --path . --rendering-method gl_compatibility --fixed-fps 60 -- --solo --bot=res://tests/bedienung.gd
var g: Game
var p: Player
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

func mouse(b: MouseButton, hold := 2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = b
		e.pressed = down
		Input.parse_input_event(e)
		await frames(hold if down else 2)

func aim(at: Vector3) -> void:
	var d := at - p.cam.global_position
	p.rotation.y = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	await frames(3)

func go(at: Vector3, off: Vector3) -> void:
	var q := at + off
	p.position = g.terrain.at(q.x, q.z) + Vector3.UP * 0.15
	await frames(20)

func _ready() -> void:
	# Kein GPU-Partikel im Spiel, Zeichnen ist hier unnötig (nur mit --fixed-fps 60)
	RenderingServer.render_loop_enabled = false
	await frames(30)
	g = get_node("/root/Main").game
	p = g.players[1]
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await key(KEY_G)
	check(g.phase == Game.BUILD, "G startet die Vorbereitung")
	var a := p.position
	await key(KEY_W, 30)
	check(p.position.distance_to(a) > 0.5, "W läuft")
	var e := InputEventMouseMotion.new()
	e.relative = Vector2(200, 0)
	var y := p.rotation.y
	Input.parse_input_event(e)
	await frames(3)
	check(p.rotation.y < y, "Maus dreht")
	for t in ["p_pistol", "p_stone"]:
		var it: Thing = g.things.values().filter(func(o): return o.type == t).back()
		var had: int = g.stash.stone
		await go(it.position, Vector3(1.0, 0, 0))
		await aim(it.position + Vector3.UP * 0.3)
		await key(KEY_E)
		check(p.owned.has("pistol") if t == "p_pistol" else g.stash.stone > had, "E hebt %s auf" % t)
	check(p.weapon() == "pistol", "Neue Waffe liegt in der Hand")
	await key(KEY_1)
	var tree: Thing = g.things.values().filter(func(o): return o.type == "tree_c" and o.position.length() < 70)[0]
	await go(tree.position, Vector3(1.4, 0, 0))
	await aim(tree.position + Vector3.UP * 1.4)
	var wood: int = g.stash.wood
	await mouse(MOUSE_BUTTON_LEFT, 90)
	check(g.stash.wood > wood, "Spitzhacke fällt Holz (%d)" % (g.stash.wood - wood))
	# Bauen auf freiem Platz
	g._give("stone", 20)
	for i in 30:
		var q := Vector2.from_angle(i * 0.7) * (14 + i)
		p.position = g.terrain.at(q.x, q.y) + Vector3.UP * 0.15
		p.pitch = -0.4
		await frames(3)
		p.set_building(false)
		await key(KEY_B)
		if p.building and p.spot.get("why", "x") == "":
			break
	check(p.building, "B öffnet den Baumodus")
	var n := g.things.size()
	await mouse(MOUSE_BUTTON_LEFT)
	check(g.things.size() == n + 1, "Klick setzt eine Steinwand")
	await mouse(MOUSE_BUTTON_WHEEL_DOWN)
	check(p.piece_type() == "slit_wall", "Mausrad wechselt das Bauteil")
	await key(KEY_B)
	var wall: Thing = g.things.values().back()
	await go(wall.position, (p.position - wall.position).normalized() * 2.5)
	await aim(wall.position + Vector3.UP * 1.3)
	check(p.look == wall, "Die neue Wand steht vor der Figur")
	await key(KEY_X)
	check(g.things.size() == n, "X reisst sie wieder ab")
	# Kampf
	await key(KEY_2)
	g._start_wave()
	g.queue = []
	# Freie Schusslinie suchen, damit keine Mauer und kein Baum dazwischen steht
	var spawn := Vector3.INF
	for i in 24:
		var d := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 24)
		var at := g.terrain.at(p.position.x + d.x * 8, p.position.z + d.z * 8)
		await aim(at + Vector3.UP * 0.9)
		if p._ray(7.5, Catalog.SOLID).is_empty():
			spawn = at
			break
	check(spawn != Vector3.INF, "Freie Schusslinie gefunden")
	g._spawn_alien("runner", spawn + Vector3.UP * 0.2)
	var id: int = g.aliens.keys()[0]
	# Fünf Meldungen auf einmal, wie nach einem Aussetzer im Netz: der Server darf höchstens vier annehmen
	var took := 0
	for i in 5:
		took += int(g._cooldown(1, 140))
	check(took == 4, "Gebündelte Schüsse zählen, Dauerfeuer bleibt begrenzt (%d von 5)" % took)
	await frames(10)
	var hit_log := []
	for i in 30:
		if not g.aliens.has(id):
			break
		await aim(g.aliens[id].center())
		var h := p._ray(80, Catalog.SOLID | Catalog.L_ALIEN)
		hit_log.append(h.collider.get("type") if h else "nichts")
		await mouse(MOUSE_BUTTON_LEFT)
		await frames(12)
	check(not g.aliens.has(id) and g.roster[1].kills == 1, "Pistole erledigt einen Gegner, %d Schuss übrig" % p.mag.pistol)
	if g.aliens.has(id):
		print("Im Visier: ", hit_log, " Gegner ", g.aliens[id].position - p.position, " hp ", g.aliens[id].hp, " Spieler lebt ", p.alive())
	var m: int = p.mag.pistol
	await key(KEY_R)
	await frames(90)
	check(p.mag.pistol == 12 and m < 12, "R lädt nach")
	print("ERGEBNIS: %d Fehler" % fails)
	get_tree().quit(mini(fails, 1))
