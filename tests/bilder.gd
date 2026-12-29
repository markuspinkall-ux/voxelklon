extends Node
## Testhilfe: stellt Szenen nach und speichert Bilder.
## xvfb-run godot --path . --rendering-method gl_compatibility --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/bilder.gd --out=/tmp/bilder --view=strand,haus
var g: Game
var p: Player
var cam: Camera3D

func _ready() -> void:
	await get_tree().create_timer(0.3).timeout
	g = get_node("/root/Main").game
	p = g.players[1]
	var out: String = Net.args.get("out", "/tmp/bilder")
	DirAccess.make_dir_recursive_absolute(out)
	# Zeichnen nur kurz vor jedem Bild, das spart ohne Grafikkarte viel Zeit. Braucht --fixed-fps 60
	# und muss weg, falls das Spiel einmal GPU-Partikel bekommt.
	RenderingServer.render_loop_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for v in Net.args.get("view", "strand").split(","):
		await call("v_" + v)
		await frames(int(Net.args.get("warten", "40")))
		RenderingServer.render_loop_enabled = true
		for i in 6:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [out, v], 0.9)
		RenderingServer.render_loop_enabled = false
		print("Bild ", v, ", Dreiecke ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), ", Aufrufe ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	get_tree().quit()

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func hud(on: bool) -> void:
	get_node("/root/Main").hud.visible = on

func stand(at: Vector3, to: Vector3) -> void:
	p.position = at + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	var d := to - (p.position + Vector3.UP * Player.EYE)
	p.rotation.y = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())

## Freie Kamera ohne Hand und Anzeige
func free_cam(at: Vector3, to: Vector3) -> void:
	hud(false)
	if cam == null:
		cam = Camera3D.new()
		cam.fov = 70
		cam.far = 1600
		g.add_child(cam)
	cam.look_at_from_position(at, to)
	cam.make_current()

func own_cam() -> void:
	hud(true)
	p.cam.make_current()

func give(d: Dictionary) -> void:
	for k in d:
		g.stats[1].inv.add(k, d[k])
	g._send_inv(1)

func hold(item: String) -> void:
	if g.bag.count(item) == 0:
		give({item: 1})
	for i in Inv.SIZE:
		if g.bag.item_at(i) == item:
			if i >= Inv.BAR:
				g.srv_inv("left", i)
				g.srv_inv("left", 8)
				g.srv_inv("left", i)
				i = 8
			p.select(i)
			return

func shore(turn: float, inland: float) -> Vector3:
	var a := Vector2(g.camp.x, g.camp.z).angle() + turn
	var d := Vector2.from_angle(a) * (g.terrain.shore(a) - inland)
	return g.terrain.at(d.x, d.y)

func clear(at: Vector3, r: float) -> void:
	for t in g.things.values():
		if t.def.kind in ["node", "pickup", "deco", "chest"] and t.position.distance_to(at) < r:
			g.cl_gone(t.id, false)

func v_strand() -> void:
	own_cam()
	hold("pistol")
	stand(g.camp, shore(0.5, 6.0) + Vector3.UP * 2.0)

func v_luft() -> void:
	free_cam(Vector3(20, 95, 110), Vector3(0, 0, 8))

func v_insel() -> void:
	own_cam()
	hold("pick")
	stand(shore(0.0, 22.0), Vector3(0, 5, 0))

func v_speer() -> void:
	own_cam()
	hold("spear")
	var at := shore(0.05, 3.0)
	stand(at, at + (shore(0.12, 3.0) - at).normalized() * 3.0)
	var c: Crab = g.crabs.values()[0]
	c.position = g.terrain.at((at + p.basis.z * -2.6).x, (at + p.basis.z * -2.6).z)
	c.wait = 99.0
	c.rotation.y = 1.0

func _hand(i: String) -> void:
	own_cam()
	stand(g.camp, shore(-0.4, 9.0) + Vector3.UP * 1.0)
	hold(i)
func v_h_pistol() -> void: _hand("pistol")
func v_h_blueprint() -> void: _hand("blueprint")
func v_h_spear() -> void: _hand("spear")
func v_h_pick() -> void: _hand("pick")
func v_h_wood() -> void: _hand("wood")
func v_h_bamboo() -> void: _hand("bamboo")
func v_h_crab() -> void: _hand("crab_cooked")
func v_h_pitcher() -> void: _hand("pitcher")
func v_h_fish() -> void: _hand("fish_raw")
func v_h_grass() -> void: _hand("grass")

func v_inventar() -> void:
	own_cam()
	give({"wood": 22, "grass": 7, "stone": 5, "bamboo": 3, "rope": 4, "flint": 2, "coconut": 3, "crab_raw": 2, "leaf": 6})
	stand(g.camp, shore(0.5, 6.0) + Vector3.UP * 2.0)
	get_node("/root/Main").hud.open_furnace()

func v_feuer() -> void:
	get_node("/root/Main").hud.open_bag(false)
	own_cam()
	g.clock = Catalog.DAY * 0.8
	var at := g.terrain.at(shore(0.0, 14.0).x, shore(0.0, 14.0).z)
	clear(at, 4.0)
	g._spawn("fire", at, 0.0, 0, 1.0, [["crab_raw", 6.0], ["crab_raw", 0.0], ["fish_raw", 4.0]], 1)
	hold("crab_raw")
	var q := shore(0.0, 11.8)
	stand(q, at)

func house(at: Vector3) -> void:
	clear(at, 8.0)
	var y := at.y
	for x in 2:
		for z in 2:
			y = maxf(y, g.terrain.height(at.x + x * 3.0, at.z + z * 3.0) + 0.25)
	var o := Vector3(at.x, y, at.z)
	var add := func(t: String, off: Vector3, yaw: float) -> void:
		g._spawn(t, o + off, yaw, 0, 1.0, null, 1)
	for x in 2:
		for z in 2:
			add.call("h_floor", Vector3(x * 3, 0, z * 3), 0.0)
	for i in 2:
		add.call("h_window" if i == 0 else "h_doorway", Vector3(i * 3, 0.1, 4.5), 0.0)
		add.call("h_wall", Vector3(i * 3, 0.1, -1.5), PI)
		add.call("h_wall", Vector3(4.5, 0.1, i * 3), PI / 2)
		add.call("h_window" if i == 0 else "h_wall", Vector3(-1.5, 0.1, i * 3), -PI / 2)
		add.call("h_roof", Vector3(i * 3, 2.8, 3), 0.0)
		add.call("h_roof", Vector3(i * 3, 2.8, 0), PI)

## Haus, vorn und rechts mit Stein verstärkt
func stone_house(at: Vector3, half := false) -> void:
	house(at)
	for t in g.things.values():
		if t.def.get("slot", "") == "wall" and (t.rotation.y == 0.0 or absf(t.rotation.y - PI / 2) < 0.01):
			for k in Catalog.STONES:
				if Catalog.THINGS[k].on == t.type and k.ends_with("_low") == half:
					g._spawn(k, t.position, t.rotation.y, t.id, 1.0, null, 1)

func v_steinhaus() -> void:
	g.clock = Catalog.DAY * 0.2
	var at := shore(0.5, 26.0)
	stone_house(at)
	free_cam(at + Vector3(8, 3.0, 11), at + Vector3(2.0, 1.5, 2.5))

func v_steinhaus_halb() -> void:
	g.clock = Catalog.DAY * 0.2
	var at := shore(0.5, 26.0)
	stone_house(at, true)
	free_cam(at + Vector3(6.5, 2.4, 9), at + Vector3(1.5, 1.3, 2.5))
func v_muscheln() -> void:
	g.clock = Catalog.DAY * 0.2
	var t: Thing = g.things.values().filter(func(o): return o.type == "p_mussel_raw" and o.position.y > -0.8)[0]
	free_cam(t.position + Vector3(0.45, 0.42, 0.45), t.position)
func v_h_muscheln() -> void: _hand("mussel_raw")
func v_h_muscheln_gar() -> void: _hand("mussel_cooked")
func _wet(kind: int, from: Vector3, to: Vector3) -> void:
	Net.args["wetter"] = str(kind)
	g.clock = Catalog.DAY * 0.2
	free_cam(from, to)
	await frames(60)
	g.weather.soaked = 1.0 if kind > 1 else 0.0
	RenderingServer.render_loop_enabled = true
	await frames(3)
func v_regen() -> void: await _wet(2, shore(0.5, 12.0) + Vector3.UP * 1.8, shore(1.2, 4.0) + Vector3.UP * 1.5)
func v_gewitter() -> void:
	await _wet(3, shore(0.5, 8.0) + Vector3.UP * 1.8, shore(0.5, -90.0) + Vector3.UP * 28.0)
	var d := -cam.global_basis.z
	var a := atan2(d.z, d.x) + 0.2
	g.weather.strike(cam.global_position, a, 330.0)
	g.weather.set_process(false)
	g.weather.bolt.visible = true
	g.weather.flash = 0.8
func v_regen_haus() -> void:
	var at := shore(2.0, 26.0)
	house(at)
	var o: Vector3 = g.things.values().filter(func(t): return t.type == "h_window")[0].position
	await _wet(2, o + Vector3(1.6, 1.7, 1.2), o + Vector3(-3, 1.4, 0))
func v_bewoelkt() -> void: await _wet(1, shore(0.5, 12.0) + Vector3.UP * 1.8, shore(1.2, 4.0) + Vector3.UP * 1.5)
func _spring(from: Vector3, to: Vector3) -> void:
	g.clock = Catalog.DAY * 0.2
	var s: Thing = g.things.values().filter(func(t): return t.type == "spring")[0]
	clear(s.position + s.basis * from * 0.6, 2.2)
	free_cam(s.to_global(from), s.to_global(to))
func v_quelle() -> void: _spring(Vector3(1.4, 1.75, 3.0), Vector3(0, 0.4, -0.3))
func v_quelle_weit() -> void: _spring(Vector3(-3.4, 2.4, 6.0), Vector3(0, 0.5, 0))

func v_stein_nah() -> void:
	g.clock = Catalog.DAY * 0.2
	var at := shore(0.5, 26.0)
	stone_house(at)
	var o: Vector3 = g.things.values().filter(func(t): return t.type == "h_stone_door")[0].position
	free_cam(o + Vector3(1.6, 1.7, 2.6), o + Vector3(-0.8, 1.2, 0))

func v_steinbau() -> void:
	own_cam()
	var at := shore(0.5, 26.0)
	house(at)
	give({"stone": 24, "wood": 12})
	var o: Vector3 = g.things.values().filter(func(t): return t.type == "h_window")[0].position
	for i in 2:
		g._spawn("h_floor", o + Vector3(0, -0.1, 1.5 + i * 3), 0.0, 0, 1.0, null, 1)
	stand(o + Vector3(0.3, 0.1, 3.6), o + Vector3(0, 1.3, 0))
	p.set_building(true)
	p.piece = Catalog.BUILD_BAR.find("h_stone")

func v_abriss() -> void:
	own_cam()
	var at := shore(0.5, 26.0)
	stone_house(at)
	var o: Vector3 = g.things.values().filter(func(t): return t.type == "h_stone_window")[0].position
	for i in 2:
		g._spawn("h_floor", o + Vector3(0, -0.1, 1.5 + i * 3), 0.0, 0, 1.0, null, 1)
	stand(o + Vector3(0.6, 0.1, 3.4), o + Vector3(-1.1, 1.3, 0))
	p.set_building(true)
	p.piece = Catalog.BUILD_BAR.size()

func _mine(from: Vector3, to: Vector3, own := false) -> void:
	g.clock = Catalog.DAY * 0.2
	var t := g.terrain
	if own:
		give({"pick": 1})
		own_cam()
		stand(t.mine_spot(from), t.mine_spot(to))
		for i in 9:
			if g.bag.item_at(i) == "pick":
				p.sel = i
	else:
		p.position = t.mine_spot(Vector3(0, 0, 3))
		free_cam(t.mine_spot(from), t.mine_spot(to))
func v_stollen() -> void: _mine(Vector3(5.5, 2.6, 10), Vector3(0, 1.3, 0))
func v_stollen_weit() -> void: _mine(Vector3(-14, 9, 22), Vector3(2, 1.5, -8))
func v_stollen_vorn() -> void: _mine(Vector3(0.2, 0.1, 3.6), Vector3(0.2, 1.4, -6), true)
func v_stollen_gang() -> void: _mine(Vector3(-0.2, 0.1, -1.6), Vector3(0.6, 0.6, -6), true)
func v_stollen_ende() -> void: _mine(Vector3(8.0, -0.2, -20.4), Vector3(12.0, 1.1, -20.3), true)
func v_stollen_ende2() -> void: _mine(Vector3(11.0, -0.2, -20.4), Vector3(12.6, 1.0, -20.0), true)
func v_stollen_hinten() -> void: _mine(Vector3(1.8, -0.2, -18.0), Vector3(6.5, 0.3, -21), true)
func v_haus() -> void:
	g.clock = Catalog.DAY * 0.2
	var at := shore(0.5, 26.0)
	house(at)
	free_cam(at + Vector3(9, 4.0, 13), at + Vector3(1.5, 1.8, 1.5))

## Fenster von aussen und schräg, dann der Blick von innen hinaus
func _window(from: Vector3, to: Vector3) -> void:
	g.clock = Catalog.DAY * 0.2
	var at := shore(0.5, 26.0)
	house(at)
	var o: Vector3 = g.things.values().filter(func(t): return t.type == "h_window")[0].position
	free_cam(o + from, o + to)
func v_fenster() -> void: _window(Vector3(0.3, 1.6, 2.2), Vector3(0, 1.45, 0))
func v_fenster_schraeg() -> void: _window(Vector3(2.2, 1.7, 1.3), Vector3(0, 1.45, 0))
func v_fenster_innen() -> void: _window(Vector3(0.2, 1.6, -2.2), Vector3(0, 1.5, 0))

func v_bauen() -> void:
	own_cam()
	var at := shore(-0.5, 24.0)
	clear(at, 7.0)
	give({"wood": 60})
	var y := g.terrain.height(at.x, at.z) + 0.4
	g._spawn("h_floor", Vector3(at.x, y, at.z), 0.0, 0, 1.0, null, 1)
	stand(at + Vector3(1.2, 0.0, 5.2), Vector3(at.x, y + 0.6, at.z - 1.0))
	p.set_building(true)
	p.piece = 2

func ship_at(stage: int) -> Thing:
	if g.ship():
		g.cl_gone(g.ship().id, false)
	var s := g.ship_spot(shore(0.9, 2.0))
	clear(s.pos, 14.0)
	g._spawn("ship", s.pos, s.yaw, 0, 1.0, {"stage": stage, "have": {}, "aboard": [], "helm": 0}, 1)
	return g.ship()

func _stage(n: int) -> void:
	g.clock = Catalog.DAY * 0.2
	var s := ship_at(n)
	free_cam(s.to_global(Vector3(20, 9.0, -17)), s.to_global(Vector3(0, 6, 0)))
func v_schiff0() -> void: _stage(0)
func v_schiff2() -> void: _stage(2)
func v_schiff4() -> void: _stage(4)
func v_schiff5() -> void: _stage(5)

func v_ablegen() -> void:
	await _sea(0.62, 40.0)
	p.pitch = 0.02

## Mit dem fertigen Schiff auf See, m: Meter vom Heimatstrand
func _sea(time: float, m: float, at_helm := true) -> Thing:
	g.clock = Catalog.DAY * time
	var s := ship_at(5)
	s.position += s.basis.z * m
	s.position.y = Catalog.SHIP_Y
	s.net_pos = s.position
	own_cam()
	g._board(1, g.big)
	if at_helm:
		p.deck = ShipDeck.HELM
		g.srv_helm(true)
	else:
		p.deck = Vector3(-1.5, ShipDeck.MAIN, 5.0)
	p.sail = 0.8
	p.way = 8.0
	await frames(100)
	return s

func _next() -> Terrain:
	var t: Terrain = g.isles[1]
	for o in g.isles.slice(2):
		if o.from_mid(g.big.position) < t.from_mid(g.big.position):
			t = o
	return t

func v_steuer() -> void:
	var s: Thing = await _sea(0.2, 45.0)
	s.rotation.y = atan2(_next().mid.x - s.position.x, _next().mid.y - s.position.z)
	p.pitch = 0.0
	g.message.emit("Ihr habt „Möweninsel“ entdeckt, 1 von 30 Inseln.", Color(1, 0.9, 0.5))

func v_karte() -> void:
	await _sea(0.2, 45.0)
	for i in [2, 5, 7]:
		g.isles[i].seen = true
	g.base = g.camp
	get_node("/root/Main").hud.map.visible = true

func v_schiff_see() -> void:
	var s: Thing = await _sea(0.3, 50.0)
	free_cam(s.to_global(Vector3(17, 7, 19)), s.to_global(Vector3(0, 7.5, 0)))

## Auf See, von einem Punkt im Schiff zu einem anderen
func _deck(from: Vector3, to: Vector3, time := 0.25) -> Thing:
	var s: Thing = await _sea(time, 50.0, false)
	free_cam(s.to_global(from), s.to_global(to))
	return s

func v_schiff_nah() -> void: await _deck(Vector3(14, 7, 12), Vector3(0, 4.5, 0))
func v_schiff_heck() -> void: await _deck(Vector3(5, 7.5, -17), Vector3(0, 5.8, -8))
func v_schiff_seite() -> void: await _deck(Vector3(6.5, 7.0, -9.5), Vector3(2.5, 6.2, -9.0))
func v_schiff_deck() -> void: await _deck(Vector3(0.5, 8.2, -7.0), Vector3(0, 4.6, 3.0))
func v_schiff_luke() -> void: await _deck(Vector3(1.4, 6.2, 6.2), Vector3(0, 4.0, 1.5))
func v_schiff_tuer() -> void: await _deck(Vector3(1.3, 6.0, 0.4), Vector3(0, 5.0, -4.5))
func v_schiff_koje() -> void: await _deck(Vector3(0.1, 5.8, -4.6), Vector3(0, 5.5, -9.0))
func v_schiff_koje2() -> void: await _deck(Vector3(0.9, 6.0, -8.9), Vector3(-0.6, 5.3, -5.0))
func v_schiff_unten() -> void: await _deck(Vector3(1.2, 3.2, -3.2), Vector3(-0.3, 2.4, 5.0))
func v_schiff_unten2() -> void: await _deck(Vector3(-1.4, 3.2, 6.4), Vector3(0.3, 2.4, -2.0))
func _armed() -> void:
	var d: Dictionary = g.big.data.duplicate(true)
	d["guns"] = {2: 0.0, 5: 0.0, 1: 0.0}
	g._set_data(g.big.id, d)
func v_kanone() -> void:
	await _deck(Vector3(-0.9, 3.15, 1.7), Vector3(1.75, 2.1, -1.0))
	_armed()
func v_kanone2() -> void:
	await _deck(Vector3(-1.3, 3.25, 3.0), Vector3(3.0, 2.2, 0.2))
	_armed()
func v_kanone_ecke() -> void:
	await _deck(Vector3(0.9, 3.0, -1.4), Vector3(-0.1, 2.1, -3.4))
	_armed()
func v_luke_a() -> void:
	await _deck(Vector3(8, 3.6, 6.5), Vector3(3, 2.6, 5.8))
	_armed()
func v_luke_b() -> void:
	await _deck(Vector3(7, 3.4, 2.3), Vector3(3, 2.6, 0.5))
	_armed()
func v_feind() -> void:
	var s: Thing = await _sea(0.3, 230.0, false)
	_armed()
	g.battle.calm = 1e9
	var r := g.battle.attack(s)
	r.net_pos = s.to_global(Vector3(42, 0, 6)) * Vector3(1, 0, 1) + Vector3(0, Catalog.SHIP_Y, 0)
	r.net_yaw = s.rotation.y + 0.1
	r.wait = 99.0
	free_cam(s.to_global(Vector3(-9, 11, -14)), s.to_global(Vector3(22, 3.5, 5)))
	await frames(60)
	for i in [0, 2, 4]:
		g.battle._fire(s, i, 0.0, 0.05)
	g.battle._fire(r, 1, 0.0, 0.05)
	RenderingServer.render_loop_enabled = true
	await frames(5)
	RenderingServer.render_loop_enabled = false
func v_leck() -> void:
	var s: Thing = await _deck(Vector3(-1.2, 3.2, 1.2), Vector3(2.4, 2.0, -1.2))
	_armed()
	var d: Dictionary = s.data.duplicate(true)
	d.leaks = [Vector3(2.72, 2.05, -0.9), Vector3(2.72, 2.05, 1.7)]
	d.water = 0.22
	g._set_data(s.id, d)
	RenderingServer.render_loop_enabled = true
	await frames(30)
func v_kiste() -> void:
	var s: Thing = await _deck(Vector3(0.9, 3.0, -1.4), Vector3(-0.1, 2.1, -3.4))
	_armed()
	give({"fish_cooked": 6, "powder": 12, "ball": 9, "flint": 5, "stone": 30, "rope": 8})
	own_cam()
	g._leave_ship(1)
	g._board(1, s)
	p.deck = ShipDeck.STORE + Vector3(0, 0, 1.0)
	await frames(30)
	g.battle.srv_store("in", 2)
	p._use_deck()
func v_kanone_aussen() -> void:
	await _deck(Vector3(8.5, 4.2, 9.5), Vector3(3, 2.6, 2.4))
	_armed()
func v_schiff_bug() -> void: await _deck(Vector3(-0.6, 7.0, 5.6), Vector3(1.5, 5.0, 8.4))
func v_schiff_segel() -> void: await _deck(Vector3(6, 14, 7), Vector3(0, 12.0, -1))
func v_ausguck() -> void:
	var s: Thing = await _sea(0.25, 50.0, false)
	p.deck = ShipDeck.NEST
	p.position = s.to_global(p.deck)
	p.pitch = -0.12
	await frames(200)

## Eine unbewohnte Insel vom Schiff aus und am Strand
func _abroad(n: int) -> void:
	g.clock = Catalog.DAY * 0.25
	var t := g.isles[n]
	var s := ship_at(5)
	s.position = t.coast_at(0.8, 22.0)
	s.position.y = Catalog.SHIP_Y
	s.net_pos = s.position
	s.rotation.y = PI / 2 - 0.8 + PI
	own_cam()
	p.position = t.coast_at(0.8, 3.0) + Vector3.UP
	for i in 40:
		await frames(20)
		if t.state == Terrain.AWAKE and g.waiting.is_empty() and t.decorated:
			break
	await frames(60)
	stand(t.coast_at(0.95, -2.0), t.coast_at(0.55, -16.0) + Vector3.UP * 2.0)
	hold("spear")

func _of(kind: int) -> int:
	for i in range(1, g.isles.size()):
		if g.isles[i].form.kind == kind:
			return i
	return 1

func v_fremd0() -> void: await _abroad(_of(0))
func v_fremd1() -> void: await _abroad(_of(1))
func v_fremd2() -> void: await _abroad(_of(2))
func v_fremd3() -> void: await _abroad(_of(3))
func v_fremd4() -> void: await _abroad(_of(4))

func v_tisch() -> void:
	own_cam()
	var at := shore(0.2, 13.0)
	clear(at, 4.0)
	g._spawn("desk", at, 0.4, 0, 1.0, true, 1)
	hold("blueprint")
	stand(at + Vector3(1.9, 0, 0.6), at + Vector3.UP * 0.9)

func _fish(k: String) -> Fish:
	return g.fishes.values().filter(func(f): return f.kind == k)[0]

func v_fischen() -> void:
	own_cam()
	g.clock = Catalog.DAY * 0.15
	hold("spear")
	var at := shore(0.0, -6.0)
	stand(Vector3(at.x, -1.0, at.z), shore(0.0, -9.5) + Vector3.UP * 0.6)
	p.frozen = true
	for e in [["fish", 2.6, 0.3], ["fish", 3.3, -0.8], ["tuna", 4.5, 0.9]]:
		var f := _fish(e[0])
		g.fishes.erase(f.id)
		f.position = f._depth(p.position + p.basis * Vector3(e[2], 0, -e[1]))
		f.rotation.y = p.rotation.y + 1.3

func v_hai() -> void:
	own_cam()
	hold("spear")
	var at := shore(0.3, -13.0)
	stand(Vector3(at.x, -1.25, at.z), Vector3(at.x, 0, at.z) * 1.12 + Vector3.UP * 0.2)
	var f := _fish("shark")
	f.prey = 1
	f.position = f._depth(p.position + p.basis * Vector3(0.8, 0, -5.5))
	g.fishes.erase(f.id)
	f.rotation.y = p.rotation.y + PI - 0.5

func v_abend() -> void:
	own_cam()
	hold("spear")
	g.clock = Catalog.DAY * 0.665
	stand(shore(0.0, 5.0), shore(0.1, -40.0) + Vector3.UP * 14.0)

func v_nacht() -> void:
	own_cam()
	g.clock = Catalog.DAY * 0.8
	stand(shore(0.0, 5.0), shore(0.1, -40.0) + Vector3.UP * 14.0)

## Hintergrund des Startmenüs, ohne Anzeige
func v_titel() -> void:
	g.clock = Catalog.DAY * 0.66
	var s := ship_at(5)
	s.position += s.basis.z * 9.0
	s.position.y = Terrain.WATER - 1.25
	free_cam(shore(0.62, 5.0) + Vector3.UP * 2.6, shore(0.95, -4.0) + Vector3.UP * 3.0)

## Mitspieler von vorn
func v_mitspieler() -> void:
	own_cam()
	g.clock = Catalog.DAY * 0.2
	hold("pistol")
	stand(shore(0.0, 6.0), shore(0.25, 8.0) + Vector3.UP * 1.0)
	for e in [[7, "Anna", 0, -0.9], [8, "Ben", 1, 0.9]]:
		g.stats[e[0]] = {"pid": "x%d" % e[0], "alive": true, "hp": 100.0, "hunger": 80.0, "thirst": 80.0, "air": 100.0, "respawn": 0.0, "hit_t": 0.0, "gold": 0, "loaded": true, "inv": Inv.new(), "crew": 1}
		var r := g.roster.duplicate()
		r[e[0]] = {"name": e[1], "skin": e[2], "look": Figure.clean({}, e[2]), "crew": 1}
		g.cl_roster(r)
		var o: Player = g.players[e[0]]
		var q := p.position + p.basis * Vector3(e[3], 0, -4.2)
		o.position = g.terrain.at(q.x, q.z)
		o.net_yaw = p.rotation.y + PI + 0.3
		o.net_pos = o.position

func v_tauchen() -> void:
	own_cam()
	g.clock = Catalog.DAY * 0.15
	hold("spear")
	var best := Vector3.ZERO
	for m in g.terrain.get_children():
		if m is MeshInstance3D and m.visibility_range_end > 0 and m.position.y < -3.0:
			var n := 0
			for o in g.terrain.get_children():
				n += int(o is MeshInstance3D and o.visibility_range_end > 0 and o.position.distance_to(m.position) < 7.0)
			if n > best.y or best == Vector3.ZERO:
				best = Vector3(m.position.x, n, m.position.z)
	var at := g.terrain.at(best.x, best.z)
	var land := (Vector3.ZERO - at).normalized()
	p.set_physics_process(false)
	stand(at + land * 5.5 + Vector3.UP * 0.7, at + Vector3.UP * 0.6)
	for e in [["fish", 3.0, 0.5], ["fish", 4.2, -1.2], ["tuna", 5.5, 1.8], ["shark", 9.0, -3.0]]:
		var f := _fish(e[0])
		g.fishes.erase(f.id)
		f.position = p.cam.global_position + p.basis * Vector3(e[2], 0.3, -e[1])
		f.rotation.y = p.rotation.y + 1.3

func v_haengematte() -> void:
	own_cam()
	g.clock = Catalog.DAY * 0.2
	var at := shore(0.9, 24.0)
	clear(at, 7.0)
	var o := Vector3(at.x, g.terrain.height(at.x, at.z) + 0.6, at.z)
	g._spawn("h_floor", o, 0.0, 0, 1.0, null, 1)
	g._spawn("h_wall", o + Vector3(1.5, 0.1, 0), PI / 2, 0, 1.0, null, 1)
	g._spawn("h_wall", o + Vector3(-1.5, 0.1, 0), -PI / 2, 0, 1.0, null, 1)
	var h := Building.hang(g, o, 0.0)
	g._spawn("hammock", h.pos, h.yaw, 0, 1.0, h.data, 1)
	p.select(7)
	stand(o + Vector3(0.5, 0.1, 4.0), h.pos)

func v_haengen() -> void:   # Vorschau beim Setzen
	await v_haengematte()
	for t in g.things.values():
		if t.type == "hammock":
			g.cl_gone(t.id, false)
	hold("hammock")

func v_truhe() -> void:
	own_cam()
	g.clock = Catalog.DAY * 0.2
	var at := shore(0.3, 9.0)
	clear(at, 5.0)
	g._spawn("chest", at + Vector3(-0.8, 0, 0), 0.2)
	g._spawn("chest", at + Vector3(0.8, 0, 0), -0.2, 0, 1.0, g.clock)
	p.select(7)
	stand(at + Vector3(0, 0, 2.4), at + Vector3(0, 0.4, 0))
	await frames(60)

func v_h_spyglass() -> void: _hand("spyglass")

func _spy(at: Vector3, to: Vector3) -> void:
	own_cam()
	hold("spyglass")
	stand(at, to)
	p.scope_wish = true
	p.frozen = true
	p.set_physics_process(false)

func v_wal() -> void:   # vom Strand durchs Fernglas
	hud(true)
	g.clock = 240.0 + 27.0
	var w := Sealife.whale(g.clock + 2.2)
	var a := Vector2(w.x, w.z).angle()
	var d := Vector2.from_angle(a) * (g.terrain.shore(a) - 2.0)
	_spy(g.terrain.at(d.x, d.y), w + Vector3.UP * 2.0)
	await frames(60)
	print("Wal ", Sealife.whale(g.clock), " Kamera ", p.cam.global_position, " Blick ", -p.cam.global_basis.z)

func v_delfine() -> void:
	var t := 298.95   # Delfin 1 ist mitten im Sprung
	g.clock = t - 1.77
	var w := Sealife.dolphin(1, t)
	free_cam(Vector3(w.x * 0.92, 1.3, w.z * 0.92), w + Vector3.UP * 0.2)
	await frames(60)

func _boat(who: int) -> Thing:
	var a := Vector2(g.camp.x, g.camp.z).angle() + 0.35
	var d := Vector2.from_angle(a) * (g.terrain.shore(a) + 9.0)
	var id := g._spawn("boat", Vector3(d.x, Catalog.BOAT_Y, d.y), a + 0.4, 0, 1.0, [who] if who else [], 1)
	return g.things[id]

func v_boot() -> void:
	g.clock = Catalog.DAY * 0.2
	var b := _boat(0)
	free_cam(b.position + Vector3(-3.2, 2.4, 3.6), b.position + Vector3(0, 0.3, 0))

func v_rudern() -> void:   # Blick aus dem Boot, Speer in der Hand
	own_cam()
	g.clock = Catalog.DAY * 0.2
	for b in g.boats.keys():
		g.cl_gone(b, false)
	var b := _boat(1)
	hold("spear")
	p.rotation.y = b.rotation.y
	p.pitch = -0.35

## Blick auf die dichteste Gruppe eines Modells aus der Zierde
func _near(model: String, back: float, up: float) -> void:
	g.clock = Catalog.DAY * 0.15
	var src := Catalog.scene(model)
	var mesh: Mesh = src.find_children("*", "MeshInstance3D", true, false)[0].mesh
	src.free()
	var list := g.terrain.get_children().filter(func(o): return o is MeshInstance3D and o.mesh == mesh)
	var best: Node3D = list[0]
	var most := 0
	for m in list:
		var n := list.filter(func(o): return o.position.distance_to(m.position) < 4.0).size()
		if n > most:
			most = n
			best = m
	print("%s: %d Stück, %d beieinander" % [model, list.size(), most])
	var land := (Vector3.ZERO - best.position) * Vector3(1, 0, 1)
	var at := best.position + land.normalized() * back
	free_cam(Vector3(at.x, maxf(g.terrain.height(at.x, at.z) + up, best.position.y + up * 0.5), at.z), best.position)

func v_farn() -> void: _near("fern", 4.5, 1.6)
func v_wildgras() -> void: _near("wildgrass", 4.0, 1.5)
func v_seestern() -> void: _near("starfish", 1.6, 1.1)
func v_seepferd() -> void: _near("seahorse", 1.3, 0.5)

func v_nixe() -> void:
	g.clock = Catalog.DAY * 0.15
	var at := Sealife.mermaid_at(g.terrain, g.clock)
	free_cam(at + (Vector3.ZERO - at).normalized() * 4.0 + Vector3.UP * 0.6, at + Vector3.UP * 1.0)

func v_seicht() -> void:   # im flachen Wasser stehen und nach Fischen schauen
	own_cam()
	hold("spear")
	g.clock = Catalog.DAY * 0.15
	var fish := g.fishes.values().filter(func(o): return o.kind == "fish" and not o.shy)
	var f: Fish = fish[0]
	var most := 0
	for o in fish:
		var n := fish.filter(func(q): return q.position.distance_to(o.position) < 9.0).size()
		if n > most:
			most = n
			f = o
	var out := Vector2(f.position.x, f.position.z)
	var d := out.normalized() * (out.length() - 4.0)
	stand(g.terrain.at(d.x, d.y), f.position)

func _foes() -> int:
	for n in ["Die Haifische", "Schwarze Möwen"]:
		g._found(n)
	return 2

## Mitspieler, die es nur für das Bild gibt: [Name, Bündnis]
func _guests(list: Array) -> void:
	g.set_physics_process(false)   # für sie gibt es keine Verbindung
	for i in list.size():
		g.roster[100 + i] = {"name": list[i][0], "skin": 0, "look": {}, "crew": list[i][1]}
		g.known["bild%d" % i] = {"crew": list[i][1]}

func _crews_open() -> void:
	stand(g.camp, shore(0.5, 6.0) + Vector3.UP * 2.0)
	get_node("/root/Main").hud.show_crews(true)

func v_buendnis_leer() -> void:
	own_cam()
	_crews_open()

func v_buendnis() -> void:
	own_cam()
	_guests([["Anna", g._found("Anna")], ["Jonas", g._found("Jonas")], ["Kalle", g._found("Schwarze Möwen")]])
	g.known["bild9"] = {"crew": g.next_crew - 1}
	_crews_open()
	var c: CrewPanel = get_node("/root/Main").hud.crews
	await frames(2)
	c.new_name.text = "Die Rumpiraten"
	c.list.select(0)
	c._ready_to_ask()

func v_einladung_hinweis() -> void:
	own_cam()
	g.invited = {"by": "Anna", "name": "Die Rumpiraten"}
	stand(g.camp, shore(0.5, 6.0) + Vector3.UP * 2.0)

func v_einladung() -> void:
	v_einladung_hinweis()
	_crews_open()

func _allies() -> void:
	g.crews[1].name = "Die Rumpiraten"
	_guests([["Anna", 1], ["Jonas", g._found("Jonas")]])
	g._hoist()

func v_buendnis_drin() -> void:
	own_cam()
	_allies()
	_crews_open()

func v_flagge() -> void:
	_allies()
	var f: Flag = g.flags[0]
	clear(f.position, 9.0)
	var side := f.global_basis.z
	free_cam(f.position + f.global_basis.x * 1.2 + side * 6.0 + Vector3.UP * 2.6, f.position + f.global_basis.x * 0.8 + Vector3.UP * 3.6)

## Ein Entwurf mit Gemaltem: Sonne und Wellen
func _design() -> Dictionary:
	var f := FlagPanel.new()
	f.dots.resize(FlagFace.W * FlagFace.H)
	f.color = 5
	f.wide = 17.0
	f.stroke(Vector2(212, 36), Vector2(212, 36))
	f.wide = 2.0
	for i in 12:
		var d := Vector2.from_angle(i * TAU / 12)
		f.stroke(Vector2(212, 36) + d * 22, Vector2(212, 36) + d * 29)
	f.wide = 3.0
	for e in [[7, 146.0], [9, 154.0]]:
		f.color = e[0]
		for x in range(0, 256, 2):
			f.stroke(Vector2(x, e[1] + sin(x * 0.12) * 4.0), Vector2(x + 2, e[1] + sin((x + 2) * 0.12) * 4.0))
	var out := {"ground": 8, "sign": 4, "ink": 1, "named": true, "paint": FlagFace.pack(f.dots)}
	f.free()
	return out

func v_eigene_flagge() -> void:
	g.crews[1].flag = _design()
	v_flagge()

func v_flagge_basis() -> void:   # neben Haus und Hängematte
	g.clock = Catalog.DAY * 0.2
	g.crews[1].flag = _design()
	_allies()
	var at := shore(0.5, 20.0)
	house(at)
	var h := Building.hang(g, g.things.values().filter(func(t): return t.type == "h_floor")[0].position, 0.0)
	if h.get("why", "") == "":
		g._spawn("hammock", h.pos, h.yaw, 0, 1.0, h.data, 1)
	g._hoist()
	var f: Flag = g.flags[0]
	var mid := (f.position + at + Vector3(1.5, 0, 1.5)) / 2
	var side := (f.position - at) * Vector3(1, 0, 1)
	side = side.normalized().rotated(Vector3.UP, PI / 2)
	if (mid + side).length() < mid.length():   # von der Seeseite
		side = -side
	free_cam(mid + side * 13.0 + Vector3.UP * 3.6, mid + Vector3.UP * 2.8)

func v_flagge_gestalten() -> void:
	own_cam()
	_allies()
	g.crews[1].flag = _design()
	stand(g.camp, shore(0.5, 6.0) + Vector3.UP * 2.0)
	give({"ink": 2})
	get_node("/root/Main").hud.show_flag(true)

func v_flagge_umbenennen() -> void:   # mitten im Tippen
	await v_flagge_gestalten()
	var f: FlagPanel = get_node("/root/Main").hud.flag
	await frames(4)
	f.title.text = "Schrecken der Meere"
	f.title.grab_focus()
	f.title.caret_column = 19
	f.title.text_changed.emit(f.title.text)

func v_allein_karte() -> void:   # allein und selbst benannt
	get_node("/root/Main").hud.show_flag(false)
	g.srv_rename("Schrecken der Meere")
	v_karte_fremd()

func v_radar_flagge() -> void:   # ohne Schiff, nur mit Haus und Hängematte
	await v_flagge_basis()
	own_cam()
	var h: Array = g.things.values().filter(func(t): return t.type == "hammock")
	g.base = h[0].position if h else g.things.values().filter(func(t): return t.type == "h_floor")[0].position
	var f: Flag = g.flags[0]
	var way := (g.camp - f.position) * Vector3(1, 0, 1)
	var at := f.position + way.normalized() * 11.0
	stand(g.at(at.x, at.z), f.position + Vector3.UP * 3.0)
	var hud_: Hud = get_node("/root/Main").hud
	await frames(4)
	hud_.set_process(false)   # das Radar gibt es erst mit einem Schiff
	hud_.radar.visible = true

func v_flagge_versetzen() -> void:   # in der Hand, vor dem Haus
	await v_flagge_basis()
	own_cam()
	var f: Flag = g.flags[0]
	var o: Vector3 = g.things.values().filter(func(t): return t.type == "h_floor")[0].position
	var way := (g.camp - o) * Vector3(1, 0, 1)
	var at := o + way.normalized() * 13.0
	clear(g.at(at.x, at.z), 8.0)
	stand(g.at(at.x, at.z), g.at(at.x, at.z) + (f.position - at).normalized() * 5.0)
	await frames(10)
	p.turn = PI
	p.lift_flag(true)
	p.turn = PI
	p.lifting = true
	p.pitch = -0.1

func v_flagge_dach() -> void:   # auf dem Dach
	var o: Vector3 = g.things.values().filter(func(t): return t.type == "h_floor")[0].position
	get_node("/root/Main").hud.show_flag(false)
	p.lift_flag(false)
	var top: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(o + Vector3(1.5, 12, 1.4), o + Vector3(1.5, 3, 1.4), Catalog.SOLID))
	print("Dach: ", top.get("collider"), " ", g.check_post(1, top.position, top.collider.id, top.position))
	g.crews[1].posts = {0: {"at": top.position, "yaw": 0.4, "on": top.collider.id}}
	g._hoist()
	free_cam(o + Vector3(12, 3.5, 14), o + Vector3(2, 4.0, 1))

func v_flagge_seekarte() -> void:
	own_cam()
	g.base = g.things.values().filter(func(t): return t.type == "h_floor")[0].position
	v_karte_fremd()

func v_hilfe() -> void:
	own_cam()
	get_node("/root/Main").hud.show_flag(false)
	get_node("/root/Main").hud.help.visible = true

func v_flagge_karte() -> void:
	get_node("/root/Main").hud.help.visible = false
	get_node("/root/Main").hud.show_flag(false)
	g.crews[1].flag = _design()
	_allies()
	give({"map": 1})
	g.treasure.ensure(1)
	v_karte_fremd()
	g.crews.values().filter(func(c): return g.isles[c.isle].seen and c != g.crews[1])[0].flag = {"ground": 5, "sign": 2, "ink": 0, "named": false, "paint": PackedByteArray()}
	g._hoist()

func v_zeichen() -> void:   # alle Zeichen auf einen Blick
	hud(false)
	var l := CanvasLayer.new()
	add_child(l)
	for i in FlagFace.SIGNS.size():
		var f := FlagFace.new()
		f.position = Vector2(5 + (i % 3) * 425, 2 + i / 3 * 240)
		f.scale = Vector2.ONE * 0.48
		l.add_child(f)
		f.show_design({"ground": [2, 0, 5, 7, 8, 6, 10, 9, 1][i], "sign": i, "ink": [1, 1, 0, 1, 5, 1, 5, 1, 3][i], "named": i < 5, "paint": PackedByteArray()}, "Die Rumpiraten")

func _on_isle() -> Dictionary:
	hold("map")
	g.treasure.ensure(1)
	var m: Dictionary = g.crews[1].map
	var t := g.isles[m.nr]
	for i in 2000:
		p.position = m.at + Vector3.UP * 2.0
		p.velocity = Vector3.ZERO
		await get_tree().physics_frame
		if t.state == Terrain.AWAKE and g.waiting.is_empty() and t.decorated:
			break
	await frames(300)
	return m

func v_schatzkarte() -> void:
	own_cam()
	var m: Dictionary = await _on_isle()
	var way := Vector3(m.coast.x - m.at.x, 0, m.coast.y - m.at.z).normalized() * 9.0
	stand(g.at(m.at.x + way.x, m.at.z + way.z), m.at + Vector3.UP)
	get_node("/root/Main").hud.sheet.visible = true

func v_karte_hand() -> void:
	get_node("/root/Main").hud.sheet.visible = false
	var m: Dictionary = await _on_isle()
	stand(g.at(m.at.x + 6.0, m.at.z), m.at + Vector3.UP * 1.4)

func v_ausgegraben() -> void:
	var m: Dictionary = await _on_isle()
	give({"shovel": 1})
	hold("shovel")
	var way := Vector3(m.coast.x - m.at.x, 0, m.coast.y - m.at.z).normalized() * 2.7
	stand(g.at(m.at.x + way.x, m.at.z + way.z), m.at + Vector3.UP * 0.3)
	await frames(10)
	for i in Treasure.DIGS:
		g.stats[1].hit_t = 0.0
		g.srv_dig(m.at, p.sel)

func v_karte_flagge() -> void:
	_allies()
	v_karte_fremd()

func v_karte_fremd() -> void:
	own_cam()
	var c := _foes()
	var ship_at := g.ship_spot(shore(0.0, 0.0))
	if g.ship() == null:
		g._spawn("ship", ship_at.pos, ship_at.yaw, 0, 1.0, {"stage": Catalog.SHIP.size(), "have": {}, "aboard": [], "helm": 0}, 1)
	for nr in [1, 4, 7, 12, g.crews[c].isle]:
		g.isles[nr].seen = true
	stand(g.camp, shore(0.5, 6.0) + Vector3.UP * 2.0)
	get_node("/root/Main").hud.map.visible = true

func v_fremdes_haus() -> void:
	own_cam()
	var at := shore(0.5, 26.0)
	stone_house(at)
	for t in g.things.values():
		if t.def.kind == "build":
			t.crew = 2
	_foes()
	give({"pick": 1})
	var o: Vector3 = g.things.values().filter(func(t): return t.type == "h_doorway")[0].position
	g._spawn("h_floor", o + Vector3(0, -0.1, 1.5), 0.0, 0, 1.0, null, 1)
	stand(o + Vector3(0.3, 0.1, 2.4), o + Vector3(0, 1.3, 0))

## Neue Tiere am Strand, bei Tag
func v_tiere() -> void:
	g.clock = Catalog.DAY * 0.25
	var at := shore(0.5, 9.0)
	clear(at, 8.0)
	put_away(at)
	var side := Vector3(at.z, 0, -at.x).normalized()
	for e in [["snake", 3.0], ["crab", -2.4]]:
		var q: Vector3 = g.terrain.at(at.x + side.x * e[1], at.z + side.z * e[1])
		var c: Crab = g._make_crab(9000 + int(e[1] * 10), q) if e[0] == "crab" else g._make_beast(9000 + int(e[1] * 10), e[0], q)
		c.rotation.y = 0.0
		c.wait = 99.0
	free_cam(at + Vector3(1.8, 1.7, 4.4), at + Vector3(0, 0.3, 0))
	await frames(20)

## Krokodil am Ufer: mit offenem Maul und beim Zubeißen
func v_krokodil() -> void:
	g.clock = Catalog.DAY * 0.25
	var at := shore(0.5, 5.0)
	clear(at, 8.0)
	put_away(at)
	var c := g._make_beast(9100, "crocodile", at)
	c.rotation.y = 0.0
	c.wait = 99.0
	await frames(30)
	free_cam(at + Vector3(2.2, 1.3, 3.6), at + Vector3(0, 0.35, 0.3))

## Kein Los für heute: Es geht ins Meer
func v_krokodil_geht() -> void:
	g.clock = Catalog.DAY * 0.25
	while g.has_croc(0):
		g.clock += Catalog.DAY
	var at := shore(0.5, 4.0)
	clear(at, 8.0)
	put_away(at)
	g._make_beast(9100, "crocodile", at).leaving = true
	var c: Beast = g.crabs[9100]
	for i in 900:
		if c.position.y < -0.3:
			break
		await get_tree().physics_frame
	var way := (c.goal - c.position).normalized() * Vector3(1, 0, 1)
	free_cam(c.position * Vector3(1, 0, 1) - way * 4.5 + way.cross(Vector3.UP) * 2.5 + Vector3.UP * 1.9, c.position + way * 1.5)

func v_krokodil_hand() -> void:
	g.clock = Catalog.DAY * 0.25
	own_cam()
	hold("spear")
	var at := shore(0.5, 7.0)
	clear(at, 8.0)
	stand(at, at + Vector3(0, 0.4, 4.0))
	g.stats[1].hp = 100.0
	var c := g._make_beast(9100, "crocodile", g.terrain.at(at.x, at.z + 4.2))
	c.rotation.y = PI
	await frames(30)

func v_schlange() -> void:
	await v_tiere()
	var b: Crab = g.crabs[9030]
	free_cam(b.position + Vector3(0.9, 1.1, 1.4), b.position + Vector3(0, 0.1, 0.2))

func put_away(at: Vector3) -> void:
	p.position = at + Vector3(0, 0.5, 18)
	p.net_pos = p.position

func v_sand() -> void:
	g.clock = Catalog.DAY * 0.22
	var at := shore(0.7, 5.0)
	free_cam(at + Vector3.UP * 1.7, shore(1.05, 3.0) + Vector3.UP * 0.6)

func v_sand_nah() -> void:
	g.clock = Catalog.DAY * 0.22
	var at := shore(0.7, 6.0)
	free_cam(at + Vector3.UP * 0.9, shore(0.76, 5.0))

## Aras: einer in der Krone, einer im Flug
func v_ara() -> void:
	await frames(20)
	var b: Parrots.Bird = g.parrots.birds[0]
	b.wait = 99.0
	b.node.rotation.y = 0.6
	free_cam(b.node.position + Vector3(4.2, 1.8, 4.6), b.node.position)   # näher dran flöge er weg
	cam.fov = 28

func v_araflug() -> void:
	var b: Parrots.Bird = g.parrots.birds[1]
	g.parrots.fly(b)
	await frames(70)
	var to := b.way.sample_baked(b.gone + Parrots.SPEED * 0.75)
	free_cam(to + Vector3(1.6, -1.6, 2.4), to)

func v_araweit() -> void:
	for i in 3:
		g.parrots.fly(g.parrots.birds[i])
	await frames(60)
	var c: Vector3 = g.parrots.birds[0].node.position
	free_cam(Vector3(c.x * 1.2, 0, c.z * 1.2) + Vector3.UP * (c.y - 3.0) + Vector3(5, 0, 5), c)

func _base(at: Vector3) -> Thing:
	g._spawn("h_floor", at, 0.0, 0, 1.0, null, 1)
	return g.things.values().filter(func(t): return t.type == "h_floor").back()

func _dry_spot() -> Vector3:
	g.clock = Catalog.DAY * 0.22
	for i in 400:
		var q: Vector3 = g.terrain.coast_at(i * 0.37, -13.0 - (i % 13))
		if q.y > 1.9 and g.terrain.slope(q.x, q.z, 4.0) < 0.6 and not g.terrain.at_mouth(q.x, q.z, 9.0):
			clear(q, 8.0)
			put_away(q)
			return q
	return g.terrain.coast_at(0.0, -15.0)

## Schmelzofen mit Erzhaufen
func v_ofen() -> void:
	var at := _dry_spot()
	g._spawn("furnace", at, 0.5, 0, 1.0, null, 1)
	g._spawn("ore_pile", g.terrain.at(at.x + 2.6, at.z - 0.6), 0.4)
	var b := Catalog.item_model("bucket_full")
	g.add_child(b)
	b.position = g.terrain.at(at.x - 1.5, at.z + 1.0)
	free_cam(at + Vector3(2.2, 1.9, 5.2), at + Vector3(0.4, 0.6, 0.4))

## Haus: Holzwand mit Lehm, Tür mit Lehm, offene Seite und Giebel mit Lehm geschlossen, eine Wand noch aus Holz
func v_lehm() -> void:
	var at := _dry_spot()
	at.y = Building._ground(g, at, 0.0)[1] + 0.05
	var f := _base(at)
	for e in [["h_wall", 0.0], ["h_doorway", PI / 2], ["h_clay_fill", PI], ["h_wall", -PI / 2]]:
		g._spawn(e[0], at + Vector3(0, 0.1, 1.5).rotated(Vector3.UP, e[1]), e[1], f.id, 1.0, null, 1)
	for t in g.things.values():
		if t.type == "h_doorway":
			g._spawn("h_clay_door", t.position, t.rotation.y, t.id, 1.0, null, 1)
			g._spawn("h_clay_gable", t.position + Vector3.UP * (Catalog.WALL_H - 0.1), t.rotation.y, t.id, 1.0, null, 1)
	free_cam(at + Vector3(5.6, 2.8, 5.0), at + Vector3(0, 1.4, 0))

## Skelett auf dem Strand und an der Palme
func v_knochen() -> void:
	_bones("bones")

func v_knochen_baum() -> void:
	_bones("bones_tree")

func _bones(type: String) -> void:
	g.clock = Catalog.DAY * 0.22
	for t in g.things.values():
		if t.def.has("lean"):
			t.queue_free()
			g.things.erase(t.id)
	var list: Array = g.things.values().map(func(t): return [t.type, t.position])
	var rng := RandomNumberGenerator.new()
	for i in 40:
		rng.seed = i
		var e: Array = Isles.bones(g.terrain, rng, list)
		if not e.is_empty() and e[0][0] == type:
			g._spawn(type, e[0][1], e[0][2])
			free_cam(e[0][1] + Vector3(1.4, 1.3, 2.4).rotated(Vector3.UP, e[0][2]), e[0][1] + Vector3(0, 0.3, 0.2).rotated(Vector3.UP, e[0][2]))
			return

## Arnis Wurstfinger in der Hand
func v_finger() -> void:
	_dry_spot()
	hold("finger")

## Rucksack mit der Rezeptliste
func v_rezepte() -> void:
	var at := _dry_spot()
	g._spawn("furnace", at, 0.0, 0, 1.0, null, 1)
	own_cam()
	stand(at + Vector3(0, 0, 3.0), at + Vector3(0, 0.8, 0))
	give({"stone": 9, "bamboo": 3, "ore": 5, "earth": 9, "bucket_full": 1, "clay": 7, "shovel": 1, "finger": 1})
	g._send_inv(1)
	get_node("/root/Main").hud.open_furnace()
	await frames(20)

## Fester Ort auf der Insel, unabhängig vom Lager
func _inland(a: float, way: float) -> Vector3:
	var d: Vector2 = Vector2.from_angle(a) * (g.terrain.shore(a) - way)
	return g.terrain.at(d.x, d.y)

## Der Bewuchs im Inneren der Insel, auf Augenhöhe und von oben
func v_wald() -> void:
	free_cam(_inland(1.2, 16.0) + Vector3.UP * 1.65, _inland(1.9, 40.0) + Vector3.UP * 1.4)

func v_lichtung() -> void:
	free_cam(_inland(4.0, 20.0) + Vector3.UP * 1.65, _inland(4.9, 24.0) + Vector3.UP * 0.8)

func v_huegel() -> void:
	free_cam(_inland(2.6, 10.0) + Vector3.UP * 7.0, g.terrain.at(0, 0) + Vector3.UP * 1.0)

## Holzkiste zum Selberbauen, davor ein angeschlagenes Haus
func v_holzkiste() -> void:
	own_cam()
	var at := _inland(4.6, 30.0)
	clear(at, 6.0)
	g._spawn("box", at, 0.4, 0, 1.0, [["wood", 40], ["coconut", 6]], 1)
	g.terrain.clear(at, 3.0)
	give({"pick": 1})
	hold("pick")
	stand(at + Vector3(0.9, 0, 1.9), at + Vector3.UP * 0.2)

func v_risse() -> void:
	var at := _inland(4.6, 30.0) + Vector3.UP * 0.6
	clear(at, 7.0)
	var f := g._spawn("h_floor", at, 0.0, 0, 1.0, null, 1)
	var a := g._spawn("h_wall", at + Vector3(0, 0.1, 1.5), 0.0, f, 1.0, null, 1)
	var f2 := g._spawn("h_floor", at + Vector3(3, 0, 0), 0.0, 0, 1.0, null, 1)
	var b := g._spawn("h_doorway", at + Vector3(3, 0.1, 1.5), 0.0, f2, 1.0, null, 1)
	g.things[a].crack(0.4)
	g.things[b].crack(0.9)
	if Crate.cells.get_image() == null:
		await Crate.cells.changed   # das Muster entsteht nebenher
	free_cam(at + Vector3(1.5, 1.6, 5.0), at + Vector3(1.5, 1.3, 0))

func v_kiste_deck() -> void:
	await _deck(Vector3(0.2, 3.1, 6.2), Vector3(0.9, 1.6, 2.2))
	var d: Dictionary = g.big.data.duplicate(true)
	d["boxes"] = [[1, Vector3(1.9, ShipDeck.HOLD, 3.2), -PI / 2, []], [2, Vector3(-1.9, ShipDeck.HOLD, 3.2), PI / 2, []], [3, Vector3(1.0, ShipDeck.HOLD, 6.6), 0.0, []]]
	g._set_data(g.big.id, d)

## Der Krake im tiefen Wasser, beim Lauern und beim Schlag
func _kraken(clip: String, t: float) -> Fish:
	g.clock = Catalog.DAY * 0.15
	var q: Vector3 = g.terrain.coast_at(0.9, 34.0)
	var f := g._make_fish(9200, "kraken", Vector3(q.x, q.y + 1.6, q.z))
	g.fishes.erase(9200)
	f.set_process(false)
	f.rotation.y = 0.4
	f.anim.play(clip)
	f.anim.seek(t, true)
	f.anim.pause()
	return f

func v_krake() -> void:
	var f := _kraken("swim", 1.0)
	free_cam(f.position + Vector3(-3.4, 0.2, -4.4).rotated(Vector3.UP, 0.4), f.position + Vector3.UP * 0.6)

func v_krake_schlag() -> void:
	var f := _kraken("attack", 2.4)
	free_cam(f.position + Vector3(-2.4, 0.5, -4.2).rotated(Vector3.UP, 0.4), f.position)

func v_tinte() -> void:
	own_cam()
	stand(g.camp, shore(-0.4, 9.0) + Vector3.UP * 1.0)
	give({"ink": 2, "box": 1, "wood": 31, "ore": 4})
	hold("ink")
	get_node("/root/Main").hud.open_bag(true)

func v_h_tinte() -> void:
	get_node("/root/Main").hud.open_bag(false)
	_hand("ink")
func v_h_kiste() -> void: _hand("box")

func v_kiste_offen() -> void:
	v_holzkiste()
	await frames(5)
	for t in g.things.values():
		if t.type == "box":
			get_node("/root/Main").hud.open_store(t.id)

func v_pfad() -> void:
	free_cam(_inland(5.4, 24.0) + Vector3.UP * 3.0, _inland(6.1, 34.0) + Vector3.UP * 0.6)

func v_hang() -> void:
	free_cam(_inland(0.4, 8.0) + Vector3.UP * 4.0, _inland(0.9, 40.0) + Vector3.UP * 1.0)

func v_speer_liegt() -> void:
	own_cam()
	var at := _inland(3.4, 30.0)
	clear(at, 5.0)
	give({"pick": 1})
	hold("pick")
	g._spawn("p_spear", at, 1.0)
	stand(at + Vector3(0.3, 0, 1.9), at + Vector3.UP * 0.1)

func v_fass() -> void:
	own_cam()
	give({"pick": 1})
	hold("pick")
	var keg: Thing = null
	for t in g.things.values():
		if t.type == "crate" and (keg == null or t.position.distance_to(g.landing) < keg.position.distance_to(g.landing)):
			keg = t
	var at := keg.position
	g._all("cl_gone", [keg.id, false])
	g._spill([["rope", 2], ["wood", 3], ["flint", 1]], at)
	g._spawn("barrel", at + Vector3(-1.5, 0, -0.6), 0.4)
	stand(at + Vector3(0.2, 0.2, 2.6), at + Vector3(-0.4, 0.2, 0))

func v_karte_schiff() -> void:
	own_cam()
	if g.ship() == null:
		g._gift()
	for i in range(1, 9):
		g.isles[i].seen = true
	g.base = g.terrain.coast_at(1.0, -12.0)
	var t := g.isles[3]
	g._all("cl_halt", [g.big.id, Vector3(t.mid.x + 90.0, Catalog.SHIP_Y, t.mid.y), 0.4])
	give({"pick": 1})
	hold("pick")
	stand(g.terrain.coast_at(1.0, -9.0), g.terrain.coast_at(1.0, 20.0))
	await frames(10)
	get_node("/root/Main").hud.map.visible = true

func v_saebel() -> void:
	_dry_spot()
	hold("saber")

func v_hieb() -> void:
	_dry_spot()
	hold("saber")
	await frames(20)
	p.swing = 0.5
	await frames(1)
	p.set_process(false)

func v_patrone() -> void:
	_dry_spot()
	hold("cartridge")

func v_laden() -> void:
	_dry_spot()
	g.stats[1].loaded = false
	give({"cartridge": 3})
	hold("pistol")
	await frames(10)
	p.reload()
	p.loading = 2.2

func v_rum() -> void:
	_dry_spot()
	hold("rum")

## Nach einem Schluck Rum
func v_verschwommen() -> void:
	_dry_spot()
	hold("rum")
	await frames(20)
	p.drunk = 4.0
	await frames(3)

## Alles Neue nebeneinander im Sand
func v_neues() -> void:
	_dry_spot()
	var at: Vector3 = g.terrain.coast_at(0.5, -5.0)
	clear(at, 5.0)
	var i := 0
	for item in ["saber", "bullet", "paper", "cartridge", "rum"]:
		var q := at + Vector3((i - 2) * 0.42, 0, 0)
		g._spawn("p_" + item, g.terrain.at(q.x, q.z), 0.4)
		i += 1
	free_cam(at + Vector3(0, 0.75, 0.95), at + Vector3(0, 0.05, 0))

## Der Pulverfelsen im Stollen
func v_pulver() -> void:
	var o: Thing = g.things.values().filter(func(t): return t.type == "powder")[0]
	var out: Vector3 = (g.terrain.mine_spot(Vector3(0, 1.4, -3)) - o.position) * Vector3(1, 0, 1)
	free_cam(o.position + out.normalized() * 2.4 + Vector3.UP * 1.3, o.position + Vector3.UP * 0.35)

## Mit dem Eimer am Strand
func v_schoepfen() -> void:
	g.bag.slots[0] = ["bucket", 1]
	p.select(0)
	p.position = g.home.coast_at(1.0, -1.5) + Vector3.UP * 0.1
	var to: Vector3 = g.home.coast_at(1.0, 2.5) - p.position
	p.rotation.y = atan2(-to.x, -to.z)
	p.pitch = -0.38

## Ein Zierschwarm neben der Kamera: Art, Blick vom Schwarm aus, Taucher im Bild
func _shoal(kind: String, eye: Vector3, under := true) -> void:
	g.clock = Catalog.DAY * 0.15
	var sh: Shoals = g.find_children("*", "Shoals", false, false)[0]
	var at := shore(0.0, -6.5)   # shore zählt nach innen
	p.frozen = true
	p.position = g.terrain.at(0, 0)
	free_cam(at + Vector3(1, 1, 1), at)
	await frames(10)
	var n := 0
	for s in sh.shoals:
		if kind == "" or s.kind == kind:
			sh.place(s, at + Vector3(n * 0.9 - 0.6, 0, n * 0.7 - 0.4))
			n += 1
			if kind != "" or n == 4:
				break
	await frames(50)
	var mid := Vector3.ZERO
	var s0: Shoals.Shoal = sh.shoals.filter(func(s): return kind == "" or s.kind == kind)[0]
	for q in s0.pos:
		mid += q / s0.pos.size()
	var land := (Vector3(g.terrain.mid.x, 0, g.terrain.mid.y) - mid).normalized()
	var right := Vector3(-land.z, 0, land.x)
	var from := mid + right * eye.x + land * eye.z + Vector3.UP * eye.y
	if under:
		from.y = clampf(from.y, g.terrain.height(from.x, from.z) + 0.25, Terrain.WATER - 0.25)
	free_cam(from, mid)

func v_schwarm_gelb() -> void: await _shoal("tang_yellow", Vector3(1.0, 0.0, -1.9))
func v_schwarm_blau() -> void: await _shoal("tang_blue", Vector3(1.0, 0.0, -1.9))
func v_schwarm_halfter() -> void: await _shoal("idol", Vector3(0.8, 0.0, -1.5))
func v_schwarm_clown() -> void: await _shoal("clownfish", Vector3(0.5, 0.0, -1.0))
func v_schwarm_bunt() -> void: await _shoal("", Vector3(1.4, 0.1, -2.4))
func v_schwarm_ufer() -> void: await _shoal("", Vector3(1.0, 1.9, 2.6), false)

func v_h_harpoon() -> void: _hand("harpoon")
func v_h_shark_raw() -> void: _hand("shark_raw")
func v_h_shark_cooked() -> void: _hand("shark_cooked")

## Unter Wasser auf einen Hai geschossen, der Pfeil steckt, das Seil ist gespannt
func v_harpune_schuss() -> void:
	own_cam()
	g.clock = Catalog.DAY * 0.15
	hold("harpoon")
	var at := shore(0.3, -13.0)
	p.set_physics_process(false)
	stand(Vector3(at.x, -2.4, at.z), Vector3(at.x, -0.6, at.z) * Vector3(1.12, 1, 1.12))
	var f := _fish("shark")
	g.fishes.erase(f.id)
	f.position = p.cam.global_position + p.basis * Vector3(0.9, -0.1, -6.5)
	f.rotation.y = p.rotation.y + 1.2
	await frames(20)
	_stuck(p, f)

## Pfeil im Flug anhalten, damit er im Bild ist
func _stuck(who: Player, f: Fish, part := 1.0) -> void:
	var b := Bolt.new()
	b.by = who
	b.from = who.muzzle()
	b.to = f.position + Vector3.UP * 0.1 if f else b.from - who.global_basis.z * 12.0
	g.add_child(b)
	b.t = b.way * part + 0.01
	b._process(0.0)
	b.set_process(false)

## Vom Boot aus auf die Flosse
func v_harpune_boot() -> void:
	own_cam()
	g.clock = Catalog.DAY * 0.15
	hold("harpoon")
	var at := shore(0.3, -12.0)
	p.set_physics_process(false)
	stand(Vector3(at.x, -0.3, at.z), Vector3(at.x, -2.0, at.z) * Vector3(1.2, 1, 1.2))
	var f := _fish("shark")
	g.fishes.erase(f.id)
	f.position = p.position + p.basis * Vector3(-0.6, 0, -9.0)
	f.position.y = Terrain.WATER - 0.45
	f.rotation.y = p.rotation.y + 1.9
	await frames(20)
	_stuck(p, f)

## Ein Mitspieler mit der Harpune am Strand
func v_harpune_mitspieler() -> void:
	await v_mitspieler()
	var o: Player = g.players[7]
	o.net_yaw = p.rotation.y + PI / 2 + 0.5
	o.flags = 2
	await frames(20)
	_stuck(o, null, 0.7)

func v_harpune_boden() -> void:
	var at: Vector3 = g.terrain.coast_at(0.5, -5.0)
	clear(at, 5.0)
	var i := 0
	for item in ["harpoon", "shark_raw", "shark_cooked"]:
		var q := at + Vector3((i - 1) * 0.6, 0, 0)
		g._spawn("p_" + item, g.terrain.at(q.x, q.z), 0.4)
		i += 1
	free_cam(at + Vector3(0, 0.9, 1.1), at + Vector3(0, 0.05, 0))

func v_harpune_rezept() -> void:
	own_cam()
	stand(g.camp, shore(0.5, 6.0) + Vector3.UP * 2.0)
	give({"ore": 8, "wood": 3, "bamboo": 1, "rope": 2, "shark_raw": 1, "shark_cooked": 2, "harpoon": 1})
	g._spawn("furnace", p.position + Vector3(1.8, -0.1, 0), 0.0, 0, 1.0, null, 1)
	await frames(5)
	get_node("/root/Main").hud.open_furnace()
	await frames(3)
	get_node("/root/Main").hud.recipes.scroll_vertical = 640

func v_harpune_feuer() -> void:
	own_cam()
	g.clock = Catalog.DAY * 0.2
	var at := shore(0.2, 8.0)
	clear(at, 5.0)
	p.select(7)
	g._spawn("fire", at, 0.3, 0, 1.0, [["shark_raw", 6.0], ["shark_raw", 0.0]], 1)
	stand(at + Vector3(1.0, 0, 1.0), at + Vector3.UP * 0.3)
	hold("shark_raw")
# --- Löcher ---

## Freie Wiese mit etwas Gefälle
func _meadow(turn := 0.0) -> Vector3:
	for i in 3000:
		var at := shore(turn + i * 0.37, 17.0 + i % 14)
		if at.y > 2.2 and g.terrain.slope(at.x, at.z, 3.0) < 1.1 and at.y > 2.6 and not g.terrain.at_mouth(at.x, at.z, 3.0) and g.things.values().all(func(t): return t.def.has("soft") or t.def.kind == "pickup" or t.position.distance_to(at) > 5.0):
			return at
	return shore(0.0, 18.0)

func _stab(at: Vector3, n: int) -> void:
	g.terrain.clear(at, 2.6)
	for i in n:
		var c := g.terrain.pits.stab(g.terrain, Vector2(at.x, at.z), g.rooted(at))
		if c.why == "":
			g._carve(g.terrain, c)

func v_loch() -> void:
	own_cam()
	var at := _meadow()
	hold("shovel")
	_stab(at, 1)
	stand(at + (at - Vector3(0, at.y, 0)).normalized() * 2.0, at)

func v_loch_tief() -> void:
	own_cam()
	var at := _meadow()
	hold("shovel")
	_stab(at, 6)
	stand(at + (at - Vector3(0, at.y, 0)).normalized() * 2.7, at)

func v_loch_innen() -> void:
	own_cam()
	var at := _meadow()
	hold("shovel")
	_stab(at, 6)
	stand(g.at(at.x, at.z), g.at(at.x, at.z) + Vector3(3, 1.4, 3))

func v_graben() -> void:
	var at := _meadow(1.0)
	var side := at.normalized().cross(Vector3.UP).normalized()
	for i in 9:
		_stab(at + side * (i - 4) * 0.55, 4)
	free_cam(at + Vector3.UP * 3.4 + (at * Vector3(1, 0, 1)).normalized() * 4.4, at)

func v_loecher_viele() -> void:
	var at := _meadow(1.0)
	var r := RandomNumberGenerator.new()
	r.seed = 4
	for i in 60:
		var q := at + Vector3(r.randf_range(-7, 7), 0, r.randf_range(-7, 7))
		if g.terrain.ground(q.x, q.z) > Catalog.DIRT:
			_stab(q, r.randi_range(1, 5))
	free_cam(at + Vector3.UP * 7.0 + (at * Vector3(1, 0, 1)).normalized() * 9.0, at)

## Zeit für einen Stich samt Bild und für ein Bild vor und nach vielen Löchern
func v_loch_zeit() -> void:
	var at := _meadow(1.0)
	free_cam(at + Vector3.UP * 7.0 + (at * Vector3(1, 0, 1)).normalized() * 9.0, at)
	await frames(30)
	var before := await _frame_time()
	var r := RandomNumberGenerator.new()
	r.seed = 4
	var took := []
	for i in 600:
		var q := at + Vector3(r.randf_range(-22, 22), 0, r.randf_range(-22, 22))
		var s := Time.get_ticks_usec()
		if g.terrain.ground(q.x, q.z) > Catalog.DIRT:
			var c := g.terrain.pits.stab(g.terrain, Vector2(q.x, q.z), g.rooted(q))
			if c.why == "":
				g._carve(g.terrain, c)
				took.append((Time.get_ticks_usec() - s) / 1000.0)
	took.sort()
	print("Stiche %d, Mitte %.1f ms, 95 %% unter %.1f ms, höchstens %.1f ms" % [took.size(), took[took.size() / 2], took[took.size() * 95 / 100], took[-1]])
	await frames(10)
	print("Bild vorher %.0f ms, nachher %.0f ms" % [before, await _frame_time()])

func _frame_time() -> float:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await get_tree().process_frame
	var s := Time.get_ticks_usec()
	for i in 12:
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = false
	return (Time.get_ticks_usec() - s) / 12000.0
