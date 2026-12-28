extends "res://tests/bedienung.gd"
## Hausbau mit echter Maus: halbhohe Steinwand, Lehm in der Hand und viele verschiedene Lücken
## xvfb-run godot --path . --rendering-method gl_compatibility --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/haus.gd [--out=Ordner für Bilder]
var o := Vector3.ZERO      # Mitte des ersten Bodens
var shots := ""

func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	await frames(30)
	g = get_node("/root/Main").game
	hud = get_node("/root/Main").hud
	p = g.players[1]
	shots = Net.args.get("out", "")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for i in 400:
		var q: Vector3 = g.terrain.coast_at(i * 0.37, -13.0 - (i % 13))
		if q.y > 1.9 and g.terrain.slope(q.x, q.z, 5.0) < 0.5 and not g.terrain.at_mouth(q.x, q.z, 12.0):
			o = q
			break
	o.y = Building._ground(g, o, 0.0)[1] + 1.0
	g.stats[1].inv.add("clay", 64)
	g.stats[1].inv.add("wood", 400)
	g.stats[1].inv.add("stone", 128)
	g._send_inv(1)
	for t in ["stein_und_lehm", "schmale_luecken", "schraeges_nachbarhaus", "pultdach", "flacher_first", "aufgesetzt", "boden_und_dach", "zufall", "abreissen", "laden", "tempo", "anzeige"]:
		if t == "anzeige" and shots == "":
			continue
		if Net.args.get("nur", t) != t:
			continue
		print("--- ", t)
		await call(t)
	print("ERGEBNIS: %d Fehler" % fails)
	get_tree().quit(mini(fails, 1))

func reset() -> void:
	p.set_building(false)
	for t in g.things.values():
		if t.def.kind == "build" or (t.position.distance_to(o) < 16.0 and t.def.kind != "mine"):
			g._all("cl_gone", [t.id, false])
	for c in g.crabs.values():
		c.queue_free()
	g.crabs.clear()

func put(type: String, at: Vector3, yaw := 0.0, turn := 0.0) -> Thing:
	return g.things[g._spawn(type, o + at.rotated(Vector3.UP, turn), yaw + turn, 0, 1.0, null, 1)]

func parts(type: String) -> Array:
	return g.things.values().filter(func(t): return t.type == type)

func take(item: String) -> void:
	for i in Inv.BAR:
		if g.bag.item_at(i) == item:
			p.select(i)

func fits() -> Array:
	return g.things.values().filter(func(t): return t.def.kind == "build" and Fit.fitted(t))

## Schwebt mit den Füßen bei a und schaut nach b
func look(a: Vector3, b: Vector3) -> void:
	hover = o + a
	await frames(6)
	await aim(o + b)
	await frames(6)

## Schwebend schauen und klicken
func build(piece: String, a: Vector3, b: Vector3) -> Dictionary:
	if not p.building:
		await key(KEY_B)
	p.piece = Catalog.BUILD_BAR.find(piece)
	await look(a - Vector3.UP * Player.EYE, b)
	var s: Dictionary = p.spot.duplicate()
	if Net.args.has("laut"):
		print("        . ", piece, " ", b, " -> ", p.ghost_type, " ", s.get("fit"), " ", s.get("why"), " ", s.pos - o if s.has("pos") else null)
	await mouse(MOUSE_BUTTON_LEFT)
	return s

var hover := Vector3.INF
func _physics_process(dt: float) -> void:
	super(dt)
	if p and hover.is_finite():
		p.position = hover
		p.velocity = Vector3.ZERO

func shot(n: String, a: Vector3, b: Vector3) -> void:
	if shots == "":
		return
	DirAccess.make_dir_recursive_absolute(shots)
	hud.visible = false
	p.set_building(false)
	await frames(3)
	var cam := Camera3D.new()
	cam.fov = 70
	g.add_child(cam)
	cam.look_at_from_position(o + a, o + b)
	cam.make_current()
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [shots, n], 0.9)
	RenderingServer.render_loop_enabled = false
	hud.visible = true
	p.set_building(true)
	p.cam.make_current()
	cam.queue_free()

## Fällt ein Strahl durch die Fläche? Zählt die offenen Stellen im Rechteck mit Mitte at, u nach rechts, 3 breit
func open_spots(at: Vector3, yaw: float, wide: float, high: float, step := 0.06) -> int:
	var n := 0
	var b := Basis(Vector3.UP, yaw)
	var space := g.get_world_3d().direct_space_state
	for i in int(wide / step):
		for k in int(high / step):
			var q := o + at + b.x * ((i + 0.5) * step - wide / 2) + Vector3.UP * ((k + 0.5) * step)
			var r := PhysicsRayQueryParameters3D.create(q + b.z * 0.4, q - b.z * 0.4, Catalog.L_STRUCT)
			r.hit_from_inside = true
			n += int(space.intersect_ray(r).is_empty())
	return n

## Ein Haus aus nx mal nz Feldern, Wände ringsum ausser an den genannten Plätzen
func hut(nx: int, nz: int, without := [], turn := 0.0, at := Vector3.ZERO) -> void:
	for x in nx:
		for z in nz:
			put("h_floor", at.rotated(Vector3.UP, -turn) + Vector3(x * 3, 0, z * 3), 0.0, turn)
	for e in _ring(nx, nz):
		if not e[0] in without:
			put("h_wall", at.rotated(Vector3.UP, -turn) + e[1], e[2], turn)

func _ring(nx: int, nz: int) -> Array:
	var out := []
	for x in nx:
		out.append(["v%d" % x, Vector3(x * 3, 0.1, nz * 3 - 1.5), 0.0])
		out.append(["h%d" % x, Vector3(x * 3, 0.1, -1.5), PI])
	for z in nz:
		out.append(["r%d" % z, Vector3(nx * 3 - 1.5, 0.1, z * 3), PI / 2])
		out.append(["l%d" % z, Vector3(-1.5, 0.1, z * 3), -PI / 2])
	return out

func stein_und_lehm() -> void:
	reset()
	hut(2, 1, ["v0", "v1"])
	var wall := put("h_wall", Vector3(0, 0.1, 1.5))
	var door := put("h_doorway", Vector3(3, 0.1, 1.5))
	await frames(3)
	var rocks := g.bag.count("stone")
	await key(KEY_B)
	await key(KEY_9)
	check(Catalog.BUILD_BAR[p.piece] == "h_stone_low", "Taste 9 wählt die halbhohe Steinwand")
	await look(Vector3(0, 0, 4.4), Vector3(0.2, 1.4, 1.5))
	print("        ", hud.build_info.text.replace("\n", " | "))
	await mouse(MOUSE_BUTTON_LEFT)
	check(parts("h_stone_low").size() == 1 and g.bag.count("stone") == rocks - 4, "Halbhohe Steinwand außen für 4 Stein")
	await aim(o + Vector3(3.0, 1.0, 1.5))
	await frames(3)
	await mouse(MOUSE_BUTTON_LEFT)
	check(parts("h_stone_door_low").size() == 1, "Halbhohe Steinwand um die Tür")
	await build("h_stone_low", Vector3(0, 1.7, 0.0), Vector3(0, 1.4, 1.5))
	check(parts("h_stone_low").size() == 2 and absf(cos(parts("h_stone_low")[1].rotation.y) + 1.0) < 0.01, "Dieselbe Wand auch von innen")
	await build("h_stone", Vector3(0, 1.7, 0.5), Vector3(0, 1.4, -1.5))
	check(parts("h_stone").size() == 1, "Hohe Steinwand hinten innen")
	await key(KEY_B)
	var clay := g.bag.count("clay")
	take("clay")
	check(p.item() == "clay", "Lehm liegt in der Hand")
	await look(Vector3(0, 0, 4.4), Vector3(0.2, 2.2, 1.5))
	print("        ", hud.prompt.text)
	await mouse(MOUSE_BUTTON_LEFT, 40)
	check(parts("h_clay").size() == 1 and g.bag.count("clay") == clay - 3 and wall.worn == 0.0, "Lehm in der Hand, Klick: Holz über der halben Steinwand ist verputzt")
	await aim(o + Vector3(1.9, 2.0, 1.5))
	await frames(3)
	await mouse(MOUSE_BUTTON_LEFT)
	check(parts("h_clay_door").size() == 1, "Türwand verputzt")
	await look(Vector3(0, 0, -4.4), Vector3(0, 1.4, -1.5))
	await mouse(MOUSE_BUTTON_LEFT)
	check(parts("h_clay").size() == 2, "Außen Lehm, obwohl innen Stein steht")
	await look(Vector3(0, 0, 0), Vector3(0.3, 1.6, -1.5))
	print("        ", hud.prompt.text)
	check("Steinwand" in hud.prompt.text, "Auf der hohen Steinwand sagt das Spiel, warum es nicht geht")
	check(g.things.has(door.id), "Tür steht noch")
	await shot("stein_und_lehm", Vector3(5.2, 2.6, 5.2), Vector3(1.6, 1.3, 1.5))

## Zwei Häuser nebeneinander, dazwischen ein Spalt
func schmale_luecken() -> void:
	for gap in [0.1, 0.2, 0.4, 0.8, 1.5, 2.4, 2.8]:
		for back in [0.0, 0.3]:
			reset()
			put("h_wall", Vector3(0, 0.1, 0))
			put("h_floor", Vector3(0, 0, -1.5))
			put("h_wall", Vector3(3.0 + gap, 0.1, -back))
			put("h_floor", Vector3(3.0 + gap, 0, -1.5 - back))
			await frames(2)
			var wood := g.bag.count("wood")
			for from in ([Vector3(1.5 + gap / 2, 1.5, 3.0), Vector3(1.5 + gap / 2, 1.5, -3.0)] if back == 0.0 else [Vector3(1.5 + gap / 2, 1.5, 3.0)]):
				await build("h_wall", from, Vector3(1.5 + gap / 2, 1.4, -back / 2))
				if fits().size() > 0:
					break
			var left := open_spots(Vector3(1.5 + gap / 2, 0.12, -back / 2), atan2(back, gap) if back > 0.0 else 0.0, sqrt(gap * gap + back * back) - 0.04, 2.55, 0.03)
			check(fits().size() == 1 and left == 0, "Spalt %.1f m, Versatz %.1f m: geschlossen für %d Holz (%s, offen %d)" % [gap, back, wood - g.bag.count("wood"), p.spot.get("why", ""), left])
			if gap == 0.8 and back == 0.3:
				await shot("spalt", Vector3(3.4, 2.0, 4.0), Vector3(1.6, 1.3, 0))

## Zweites Haus in beliebigem Winkel daneben: erst Boden, dann Wände ringsum
func schraeges_nachbarhaus() -> void:
	for turn in [0.2, 0.5, -0.35]:
		reset()
		hut(1, 1, ["r0"])
		hut(1, 1, ["l0"], turn, Vector3(4.6, 0, 0))
		await frames(2)
		await build("h_floor", Vector3(1.6, 3.4, 0.0), Vector3(2.3, 0.0, 0.0))
		check(parts("h_floor").size() == 3 and fits().size() == 1, "Winkel %.2f: Boden im Keil passt sich an" % turn)
		await shot("keil_%s_vorher" % turn, Vector3(2.6, 3.0, 5.5), Vector3(2.2, 1.0, 0))
		for side in [1.0, -1.0]:
			var a := Vector3(1.5, 1.4, 1.5 * side)
			var b := Vector3(4.6, 1.4, 0) + Vector3(-1.5, 0, 1.5 * side).rotated(Vector3.UP, turn)
			for i in 2:
				await build("h_wall", (a + b) / 2 + Vector3(0, 0.3, 3.0 * side), (a + b) / 2)
				if _shut(a, b) == 0:
					break
			check(_shut(a, b) == 0, "Winkel %.2f, Seite %d: Lücke zwischen den Ecken zu, offen %d" % [turn, side, _shut(a, b)])
		await shot("keil_%s" % turn, Vector3(2.6, 3.0, 5.5), Vector3(2.2, 1.0, 0))

func _shut(a: Vector3, b: Vector3) -> int:
	var d := b - a
	var mid := (a + b) / 2
	return open_spots(Vector3(mid.x, 0.12, mid.z), atan2(-d.z, d.x), Vector2(d.x, d.z).length() - 0.06, 2.55)

func roof(at: Vector3, yaw := 0.0) -> void:
	put("h_roof", at, yaw)

## Ein Dach nur in eine Richtung: hinten bleibt ein hohes Rechteck offen, an den Seiten ein Dreieck
func pultdach() -> void:
	reset()
	hut(1, 2)
	roof(Vector3(0, 2.7, 3))
	roof(Vector3(0, 4.8, 0))
	await frames(2)
	await shot("pultdach_vorher", Vector3(5.5, 4.2, -5.0), Vector3(0, 3.0, 1))
	var n := 0
	for i in 3:   # Rückseite, 4,2 m hoch
		await build("h_wall", Vector3(0, 3.0 + i, -5.0), Vector3(0, 3.2 + i * 1.5, -1.5))
	check(open_spots(Vector3(0, 2.75, -1.5), 0.0, 2.9, 4.1) == 0, "Hohe Rückseite zu, offen %d" % open_spots(Vector3(0, 2.75, -1.5), 0.0, 2.9, 4.1))
	for side in [1.0, -1.0]:
		for q in [Vector2(3.2, 3.6), Vector2(3.6, 0.0), Vector2(5.8, -1.0), Vector2(4.0, 1.0), Vector2(5.2, -0.4)]:
			await build("h_wall", Vector3(5.0 * side, q.x, q.y), Vector3(1.5 * side, q.x, q.y))
		n += _under(side)
	check(n == 0, "Beide schrägen Seiten zu, offen %d" % n)
	print("        ", parts("h_gable").size(), " Giebel, ", fits().size(), " Passstücke")
	await shot("pultdach", Vector3(5.5, 4.2, -5.0), Vector3(0, 3.0, 1))
	await shot("pultdach2", Vector3(5.8, 3.6, 6.0), Vector3(0, 3.0, 1))

## Offene Stellen unter der Schräge
func _under(side: float) -> int:
	var n := 0
	var space := g.get_world_3d().direct_space_state
	for i in 58:
		var z := -1.387 + i * 0.1
		var top := 2.7 + (4.5 - z) * 0.7 - 0.08
		var y := 2.72
		while y < top:
			var q := o + Vector3(1.5 * side, y, z)
			var r := PhysicsRayQueryParameters3D.create(q + Vector3.RIGHT * 0.4, q + Vector3.LEFT * 0.4, Catalog.L_STRUCT)
			r.hit_from_inside = true
			if space.intersect_ray(r).is_empty():
				n += 1
				if Net.args.has("laut"):
					print("        offen ", q - o)
			y += 0.06
	return n

## Drei Felder tief: Zwischen den Dächern bleibt oben ein Streifen und an den Enden ein Rechteck
func flacher_first() -> void:
	reset()
	hut(2, 3)
	for x in 2:
		roof(Vector3(x * 3, 2.7, 6))
		roof(Vector3(x * 3, 2.7, 0), PI)
	put("h_gable", Vector3(4.5, 2.7, 6), -PI / 2)
	put("h_gable", Vector3(4.5, 2.7, 0), PI / 2)
	await frames(2)
	await shot("first_vorher", Vector3(9.5, 5.5, 9.5), Vector3(2, 2.5, 3))
	for x in 2:
		var s := await build("h_floor", Vector3(x * 3, 6.6, 3.4), Vector3(x * 3, 4.8, 3))
		print("        ", s.get("why"), " ", s.get("pos", Vector3.ZERO) - o)
	check(parts("h_floor").size() == 8, "Streifen am First ist zu")
	var e := await build("h_wall", Vector3(8.0, 3.6, 3), Vector3(4.5, 3.6, 3))
	check(open_spots(Vector3(4.5, 2.75, 3), PI / 2, 2.9, 2.0) == 0, "Rechteck zwischen den Giebeln zu (%s)" % e.get("why"))
	await shot("first", Vector3(9.5, 5.5, 9.5), Vector3(2, 2.5, 3))

## Zwei Stockwerke Wand ohne Decke dazwischen, und ein Loch zwischen Wand, Wand und Decke
func aufgesetzt() -> void:
	reset()
	put("h_floor", Vector3(0, 0, -1.5))
	put("h_wall", Vector3(0, 0.1, 0))
	g._spawn("h_wall", o + Vector3(0, 2.8, 0), 0.0, parts("h_wall")[0].id, 1.0, null, 1)
	await frames(2)
	check(open_spots(Vector3(0, 2.6, 0), 0.0, 2.9, 0.3, 0.03) == 0, "Schlitz zwischen zwei Stockwerken zu")
	# Fehlende Wand in einer Ecke, darüber Decke: das normale Teil, kein Passstück
	reset()
	hut(2, 2, ["v1"])
	put("h_floor", Vector3(3, 2.7, 3))
	await frames(2)
	await build("h_wall", Vector3(3, 1.6, 7.6), Vector3(3, 1.4, 4.5))
	check(fits().is_empty() and parts("h_wall").size() == 8, "Ein ganzes Feld bekommt die normale Wand")
	reset()
	hut(2, 2, ["v1"])
	await frames(2)
	await build("h_doorway", Vector3(3, 1.6, 7.6), Vector3(3, 1.4, 4.5))
	check(parts("h_doorway").size() == 1, "Tür im ganzen Feld geht weiter")

## Decke und Dach mit Spalt
func boden_und_dach() -> void:
	reset()
	hut(1, 1)
	hut(1, 1, [], 0.0, Vector3(3.7, 0, 0))
	put("h_floor", Vector3(0, 2.7, 0))
	put("h_floor", Vector3(3.7, 2.7, 0))
	await frames(2)
	await build("h_floor", Vector3(1.85, 5.2, 1.0), Vector3(1.85, 2.7, 0.2))
	check(fits().size() == 1, "Deckenspalt von 0,7 m zu")
	reset()
	hut(1, 1)
	hut(1, 1, [], 0.0, Vector3(3.7, 0, 0))
	roof(Vector3(0, 2.7, 0))
	roof(Vector3(3.7, 2.7, 0))
	await frames(2)
	await build("h_roof", Vector3(1.85, 5.0, 3.6), Vector3(1.85, 3.8, 0.1))
	check(fits().size() == 1 and fits()[0].type == "h_roof", "Dachspalt von 0,7 m zu")
	await shot("dachspalt", Vector3(3.0, 5.2, 5.0), Vector3(1.8, 2.6, 0))
	# Lehm in der Hand schließt Lücken auch
	take("clay")
	await look(Vector3(1.85, 0, 3.6), Vector3(1.85, 1.4, 1.5))
	print("        ", hud.prompt.text)
	await mouse(MOUSE_BUTTON_LEFT)
	check(parts("h_clay_fill").size() == 1, "Lehm in der Hand schließt den Spalt")
	await shot("lehmspalt", Vector3(3.0, 2.4, 5.0), Vector3(1.8, 1.4, 0))

## Zufällig versetzte und gedrehte Nachbarhäuser: Jede Lücke zwischen zwei Ecken muss sich schließen lassen
func zufall() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var good := 0
	var all := 0
	var bad := []
	for i in range(int(Net.args.get("ab", "0")), 24, 3):
		reset()
		var turn := r.randf_range(-0.7, 0.7)
		var at := Vector3(r.randf_range(3.9, 5.2), r.randf_range(-0.12, 0.12), r.randf_range(-0.8, 0.8))
		hut(1, 1, ["r0"])
		hut(1, 1, ["l0"], turn, at)
		await frames(2)
		for side in [1.0, -1.0]:
			var a := Vector3(1.5, 1.4, 1.5 * side)
			var b := Vector3(at.x, 1.4, at.z) + Vector3(-1.5, 0, 1.5 * side).rotated(Vector3.UP, turn)
			if b.x - a.x < 0.15 or a.distance_to(b) > 2.9:
				continue
			all += 1
			for k in 3:
				var d: Vector3 = b - a
				var out: Vector3 = Vector3(-d.z, 0, d.x).normalized() * side
				await build("h_wall", (a + b) / 2 + out * 3.0 + Vector3.UP * 0.2, (a + b) / 2)
				if _shut(a, b) <= 2:
					break
			if _shut(a, b) <= 2:
				good += 1
			else:
				bad.append([i, side, snappedf(turn, 0.01), at, _shut(a, b), p.spot.get("why")])
	check(good == all, "Zufällige Lücken geschlossen: %d von %d %s" % [good, all, bad])

func abreissen() -> void:
	reset()
	put("h_wall", Vector3(0, 0.1, 0))
	put("h_floor", Vector3(0, 0, -1.5))
	put("h_wall", Vector3(4.0, 0.1, 0))
	put("h_floor", Vector3(4.0, 0, -1.5))
	await frames(2)
	var wood := g.bag.count("wood")
	await build("h_wall", Vector3(2, 1.5, 3), Vector3(2, 1.4, 0))
	var paid := wood - g.bag.count("wood")
	var rocks := g.bag.count("stone")
	await build("h_stone_low", Vector3(2, 1.5, 3), Vector3(2, 1.4, 0))
	var low := parts("h_stone_low")
	check(low.size() == 1 and Fit.fitted(low[0]) and rocks - g.bag.count("stone") < 4, "Halbhohe Steinwand auch vor dem Passstück, für %d Stein" % (rocks - g.bag.count("stone")))
	await shot("passstueck_stein", Vector3(3.4, 2.0, 3.6), Vector3(2, 1.2, 0))
	var f: Thing = fits().filter(func(t): return t.type == "h_wall")[0]
	g.srv_demolish(f.id)
	check(g.bag.count("stone") == rocks and g.things.has(f.id), "Zuerst fällt der Stein und kommt ganz zurück")
	g.srv_demolish(f.id)
	check(g.bag.count("wood") == wood and paid > 0 and paid < 4, "Passstück gibt genau die bezahlten %d Holz zurück" % paid)
	# Ein Nachbar fällt: Das Passstück hält am anderen
	await build("h_wall", Vector3(2, 1.5, 3), Vector3(2, 1.4, 0))
	var near: Thing = g.things.values().filter(func(t): return t.type == "h_floor")[0]
	g.srv_demolish(near.id)
	check(fits().size() == 1, "Fällt das eine Haus, hält das Passstück am anderen")
	for t in parts("h_floor") + parts("h_wall").filter(func(t): return not Fit.fitted(t)):
		g.srv_demolish(t.id)
	check(g.things.values().filter(func(t): return t.def.kind == "build").is_empty(), "Ohne Halt fällt es mit")

## Speichern, laden: derselbe Umriss
func laden() -> void:
	reset()
	put("h_wall", Vector3(0, 0.1, 0))
	put("h_floor", Vector3(0, 0, -1.5))
	put("h_wall", Vector3(4.0, 0.1, 0.2))
	await frames(2)
	await build("h_wall", Vector3(2, 1.5, 3), Vector3(2, 1.4, 0.1))
	var line := Fit.shape(fits()[0]) if fits().size() == 1 else PackedVector2Array()
	g.save_path = "user://haustest.dat"
	g.save()
	var d := Game.saved(g.save_path)
	var back = null
	for t in d.things:
		if t[1] == "h_wall" and t[6] is Dictionary:
			back = t[6].fit
	check(line.size() > 2 and back == line, "Spielstand enthält das Passstück")
	DirAccess.remove_absolute(g.save_path)

## Bilder mit Anzeige: Baumenü vor einer Lücke, halbhohe Steinwand, Lehm in der Hand
func anzeige() -> void:
	reset()
	hut(1, 1, ["r0"])
	hut(1, 1, ["l0"], 0.35, Vector3(4.4, 0, 0))
	await frames(2)
	p.set_building(true)
	for e in [["h_wall", Vector3(2.2, 0.0, 5.2), Vector3(2.2, 1.0, 1.5)], ["h_stone_low", Vector3(0.6, 0.0, 4.6), Vector3(0, 1.0, 1.5)], ["", Vector3(0.6, 0.0, 4.6), Vector3(0, 1.5, 1.5)]]:
		if e[0] == "":
			take("clay")
		else:
			p.piece = Catalog.BUILD_BAR.find(e[0])
		await look(e[1], e[2])
		await frames(40)
		RenderingServer.render_loop_enabled = true
		for i in 3:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_jpg("%s/anzeige_%s.jpg" % [shots, e[0]], 0.9)
		RenderingServer.render_loop_enabled = false

## Wie lange das Einpassen in einem grossen Haus dauert
func tempo() -> void:
	reset()
	hut(5, 5)
	for x in 5:
		for z in 5:
			put("h_floor", Vector3(x * 3, 2.7, z * 3))
	for e in _ring(5, 5):
		put("h_wall", e[1] + Vector3.UP * 2.7, e[2])
	await frames(2)
	var most := 0
	var sum := 0
	for i in 40:
		var dir := Vector3.FORWARD.rotated(Vector3.RIGHT, 0.1).rotated(Vector3.UP, i * 0.157)
		var t := Time.get_ticks_usec()
		Building.aim(g, "h_wall", o + Vector3(6, 1.6, 6), dir, o, 0.0, 7.0)
		t = Time.get_ticks_usec() - t
		most = maxi(most, t)
		sum += t
	print("        Einpassen bei ", g.things.values().filter(func(t): return t.def.kind == "build").size(), " Bauteilen: im Mittel ", sum / 40000.0, " ms, höchstens ", most / 1000.0, " ms")
	check(sum / 40 < 6000, "Schnell genug")
