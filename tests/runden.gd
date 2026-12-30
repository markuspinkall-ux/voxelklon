extends Node
## Spielt die ganze Kette ohne Grafik durch: stranden, ernten, Werkzeuge, Krabbe, Feuer, essen, Tisch, Schiff, ablegen.
## Dazu Hausbau, Fische, Haie, Tod, Speichern und Laden.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --bot=res://tests/runden.gd
var g: Game
var p: Player
var fails := 0

func check(ok: bool, what: String) -> void:
	print(("ok      " if ok else "FEHLER  ") + what)
	fails += int(not ok)

func wait(s: float) -> void:
	for i in maxi(1, int(s * 60)):
		await get_tree().physics_frame

func inv() -> Inv:
	return g.stats[1].inv

func put(at: Vector3) -> void:
	p.position = at
	p.net_pos = at
	p.velocity = Vector3.ZERO

func all(f: Callable) -> Array:
	return g.things.values().filter(f)

## Gegenstand auf den ersten Platz der Schnellleiste holen
func hold(item: String) -> int:
	for i in Inv.SIZE:
		if inv().item_at(i) == item:
			if i > 0:
				g.srv_inv("left", i)
				g.srv_inv("left", 0)
				g.srv_inv("left", i)
			return 0
	return -1

## Schlägt so lange auf Dinge einer Art, bis genug von einem Gegenstand da ist
func harvest(type: String, item: String, n: int, tool: String) -> bool:
	for tries in 3000:
		if inv().count(item) >= n:
			return true
		var list := all(func(t): return t.type == type)
		if list.is_empty():
			return false
		var t: Thing = list[0]
		put(t.position + Vector3(1, 0.2, 0))
		g.stats[1].hit_t = 0.0
		g.srv_hit(t.id, hold(tool) if tool != "" else 8)
	return false

func collect(item: String, n: int) -> void:
	for t in all(func(o): return o.type == "p_" + item):
		if inv().count(item) >= n:
			return
		put(t.position)
		g.srv_use(t.id, 0)

## Steinwände: nur an passenden Holzwänden, eine je Seite, zuerst fällt der Stein
func _stones() -> void:
	inv().slots[30] = ["stone", 40]
	inv().slots[31] = null
	var fits := {"h_stone": "h_wall", "h_stone_door": "h_doorway", "h_stone_window": "h_window"}
	for k in fits:
		var w: Thing = all(func(o): return o.type == fits[k])[0]
		put(w.position + Vector3(0, 0.3, 0) + w.basis.z * -1.2)
		g.srv_place(k, w.position, w.rotation.y, 0, 0)
		check(all(func(o): return o.type == k).is_empty(), "%s braucht eine Holzwand" % Catalog.THINGS[k].name)
		var other: Thing = all(func(o): return o.def.get("slot", "") == "wall" and o.type != fits[k])[0]
		g.srv_place(k, other.position, other.rotation.y, other.id, 0)
		var before := inv().count("stone")
		g.srv_place(k, w.position, w.rotation.y, w.id, 0)
		g.srv_place(k + "_low", w.position, w.rotation.y, w.id, 0)
		var s := all(func(o): return o.type == k)
		check(s.size() == 1 and before - inv().count("stone") == Catalog.THINGS[k].cost.stone, "%s für %d Steine, nur eine je Seite" % [Catalog.THINGS[k].name, Catalog.THINGS[k].cost.stone])
	var wall: Thing = all(func(o): return o.type == "h_doorway")[0]
	var had := [inv().count("stone"), inv().count("wood")]
	g.srv_demolish(wall.id)
	check(g.things.has(wall.id) and inv().count("stone") == had[0] + 6 and inv().count("wood") == had[1], "Abreißen nimmt zuerst die Steinwand, die Holzwand dahinter bleibt")

func _store(d: Dictionary) -> void:
	var file := FileAccess.open(g.save_path, FileAccess.WRITE)
	file.store_var(d)
	file.close()

func craft(item: String) -> bool:
	for i in Catalog.RECIPES.size():
		if Catalog.RECIPES[i].out == item:
			g.srv_inv("craft", i)
	return inv().count(item) > 0

func _ready() -> void:
	await wait(0.5)
	g = get_node("/root/Main").game
	p = g.players[1]
	p.frozen = true
	# Mehrere Inseln: überall muss genug zu finden sein und das Schiff einen Platz haben
	for i in int(Net.args.get("maps", "6")):
		g._new_island()
		var n := {}
		for t in g.things.values():
			n[t.type] = n.get(t.type, 0) + 1
		var spots := 0
		for k in 24:
			var a := k * TAU / 24
			var d := Vector2.from_angle(a) * (g.terrain.shore(a) - 2.0)
			var s := g.ship_spot(Vector3(d.x, 0, d.y))
			if g.terrain.height(s.pos.x, s.pos.z) < s.pos.y + 1.2:
				spots += 1
		check(n.get("palm", 0) >= 50 and n.get("bamboo", 0) >= 15 and n.get("pile", 0) >= 8 and n.get("tuft", 0) >= 40 and n.get("spring", 0) == 1 and n.get("p_stone", 0) >= 20 and g.crabs.size() >= 8 and g.fishes.size() == 40 and n.get("skull", 0) + n.get("hoard", 0) + n.get("p_gold", 0) == 0 and spots >= 12,
			"Insel %d: %d Palmen, %d Bambus, %d Steinhaufen, %d Gras, %d Krabben, %d von 24 Uferstellen für das Schiff" % [i + 1, n.get("palm", 0), n.get("bamboo", 0), n.get("pile", 0), n.get("tuft", 0), g.crabs.size(), spots])
	g._put(1, g.spawn_point(1))
	await wait(0.5)
	check(inv().count("pistol") == 1 and inv().count("blueprint") == 1 and g.stats[1].loaded, "Start mit Pistole, einer Kugel und Blaupause")
	# Laufen: am Hang nicht schneller als in der Ebene, niedrige Kanten ohne Sprung
	var top := 0.0
	for k in 4:
		var d := Vector2.from_angle(k * TAU / 4 + 0.2)
		d *= g.terrain.shore(d.angle()) - 3.0
		put(g.terrain.at(d.x, d.y) + Vector3.UP * 0.2)
		p.bot_wish = Vector3(-d.x, 0, -d.y).normalized()
		for i in 42:   # über je zehn Schritte gemittelt
			var from := p.position
			var slid := false   # an einer Kante, die zu steil zum Stehen ist, rutscht man ab
			for f in 10:
				await wait(1.0 / 60.0)
				slid = slid or not p.is_on_floor()
			g.stats[1].hp = 100.0   # wer gebissen wird und stirbt, wacht anderswo auf
			if p.position.y - from.y > (0.0 if slid else -0.5):   # wer eine Kante hinunterfällt, läuft nicht
				top = maxf(top, Vector2(p.position.x - from.x, p.position.z - from.z).length() * 6.0)
	# Sein Tempo ist 4,6. Auf schrägen Steinen und Wurzeln schiebt ihn die Physik beim Herausdrücken bis zu 5 % weiter.
	check(top > 4.0 and top < 5.0, "Lauftempo quer über die Insel höchstens %.1f m/s" % top)
	put(Vector3(0, 50.3, 0))
	var deck: Array[StaticBody3D] = []
	for e in [[Vector3(0, 49.5, 0), Vector3(20, 1, 20)], [Vector3(-4, 50.2, 0), Vector3(4, 0.4, 4)]]:
		var b := StaticBody3D.new()
		var c := CollisionShape3D.new()
		c.shape = BoxShape3D.new()
		c.shape.size = e[1]
		b.collision_layer = Catalog.L_STRUCT
		b.position = e[0]
		b.add_child(c)
		g.add_child(b)
		deck.append(b)
	p.bot_wish = Vector3.ZERO
	await wait(0.5)
	p.bot_wish = Vector3.LEFT
	await wait(0.9)
	check(p.position.y > 50.35 and p.position.x < -2.5, "Kante von 40 cm ohne Sprung genommen")
	p.bot_wish = Vector3.ZERO
	for b in deck:
		b.queue_free()
	g._put(1, g.spawn_point(1))
	await wait(0.3)
	var shallow := g.fishes.values().filter(func(o): return o.kind == "fish" and g.terrain.height(o.position.x, o.position.z) > Terrain.WATER - 1.15).size()
	check(shallow >= 15, "%d Fische dort, wo man stehen kann" % shallow)
	# Werkzeuge
	check(not harvest("palm", "wood", 1, ""), "Ohne Spitzhacke gibt die Palme kein Holz")
	check(all(func(t): return t.type == "p_coconut").size() > 10, "Rütteln an der Palme wirft Kokosnüsse ab")
	check(harvest("tuft", "grass", 12, ""), "Gras geerntet")
	check(harvest("bamboo", "bamboo", 2, ""), "Bambus geerntet")
	collect("stone", 3)
	check(inv().count("stone") >= 3, "Steine aufgehoben")
	for i in 4:
		craft("rope")
	check(inv().count("rope") == 4 and inv().count("grass") <= 1, "Seil aus Gras")
	check(craft("spear"), "Speer aus Stein, Seil und Bambus")
	var pile: Thing = all(func(t): return t.type == "pile")[0]
	put(pile.position + Vector3(1, 0.2, 0))
	g.srv_hit(pile.id, hold("spear"))
	check(pile.hp == 9 and inv().count("flint") == 0, "Steinhaufen braucht die Spitzhacke")
	check(craft("pick"), "Spitzhacke aus zwei Steinen, Seil und Bambus")
	check(harvest("pile", "flint", 1, "pick"), "Feuerstein aus dem Steinhaufen")
	check(harvest("palm", "wood", 12, "pick"), "Holz aus Palmen")
	check(craft("campfire"), "Lagerfeuer aus Holz und Feuerstein")
	# Krabbe
	var cid: int = g.crabs.keys()[0]
	var stabs := 0
	while g.crabs.has(cid) and stabs < 10:
		var c: Crab = g.crabs[cid]
		put(c.position + Vector3(1.5, 0.1, 0))
		g.stats[1].hit_t = 0.0
		g.srv_stab(cid, hold("spear"))
		stabs += 1
		await wait(0.05)
	check(stabs == 2, "Krabbe mit %d Speerstichen erlegt" % stabs)
	collect("crab_raw", 1)
	check(inv().count("crab_raw") == 1, "Rohe Krabbe eingesammelt")
	g._spawn("p_fish_raw", p.position, 0.0)
	collect("fish_raw", 1)
	# Feuer
	put(g.terrain.at(g.camp.x, g.camp.z))
	var at := Vector3.ZERO
	for k in 24:
		var q := p.position + Vector3(2.5, 0, 0).rotated(Vector3.UP, k * TAU / 24)
		at = g.terrain.at(q.x, q.z)
		if g.check_place("fire", at, 0.0, 0, p.position) == "":
			break
	g.srv_place("fire", at, 0.0, 0, hold("campfire"))
	var fires := all(func(t): return t.type == "fire")
	check(fires.size() == 1 and inv().count("campfire") == 0, "Lagerfeuer aufgestellt")
	var fire: Thing = fires[0]
	g.srv_use(fire.id, hold("crab_raw"))
	g.srv_use(fire.id, hold("fish_raw"))
	await wait(9.5)
	g.srv_use(fire.id, 8)
	check(inv().count("crab_cooked") == 0, "Nach 9,5 Sekunden ist die Krabbe noch nicht fertig")
	await wait(1.0)
	g.srv_use(fire.id, 8)
	g.srv_use(fire.id, 8)
	check(inv().count("crab_cooked") == 1 and inv().count("fish_cooked") == 1, "Nach 10 Sekunden sind Krabbe und Fisch gebraten")
	# Muscheln aus dem flachen Wasser
	var bank := all(func(t): return t.type == "p_mussel_raw")
	check(bank.size() >= 8 and bank.all(func(t): return t.position.y < -0.25 and t.position.y > -1.6), "%d Muschelbänke im flachen Wasser" % bank.size())
	collect("mussel_raw", 1)
	put(fire.position + Vector3(1.2, 0.2, 0))
	g.srv_use(fire.id, hold("mussel_raw"))
	await wait(10.5)
	g.srv_use(fire.id, 8)
	g.stats[1].hunger = 20.0
	g.srv_eat(hold("mussel_cooked"))
	check(g.stats[1].hunger > 35.0, "Muscheln gesammelt, gebraten und gegessen")
	g.stats[1].hunger = 20.0
	g.stats[1].thirst = 20.0
	g.srv_eat(hold("crab_cooked"))
	check(g.stats[1].hunger > 60.0 and g.stats[1].thirst > 45.0 and inv().count("crab_cooked") == 0, "Essen füllt Hunger und Wasser auf")
	# Quelle und Krug
	var spring: Thing = all(func(t): return t.type == "spring")[0]
	collect("pitcher", 1)
	put(spring.position + Vector3(1.5, 0.3, 0))
	g.srv_use(spring.id, hold("pitcher"))
	check(inv().count("pitcher_full") == 1, "Krug an der Quelle gefüllt")
	g.stats[1].thirst = 20.0
	g.srv_eat(hold("pitcher_full"))
	check(g.stats[1].thirst > 75.0 and inv().count("pitcher") == 1, "Trinken leert den Krug")
	# Fische und Haie
	var f: Fish = g.fishes.values().filter(func(o): return o.kind == "fish")[0]
	var fid := f.id
	put(f.position + Vector3(1.5, -0.5, 0))
	g.stats[1].hit_t = 0.0
	g.srv_stab(fid, hold("pick"))
	check(g.fishes.has(fid), "Ohne Speer kein Fisch")
	g.stats[1].hit_t = 0.0
	g.srv_stab(fid, hold("spear"))
	check(inv().count("fish_raw") == 1 and not g.fishes.has(fid), "Fisch mit dem Speer erlegt")
	var shark: Fish = g.fishes.values().filter(func(o): return o.kind == "shark")[0]
	var out := shark._sea(0.3, 14.0)
	p.set_physics_process(false)
	put(Vector3(out.x, -1.25, out.z))
	shark.position = shark._sea(0.45, 16.0)
	shark.tired = 0.0
	g.stats[1].hp = 100.0
	var t := 0.0
	while g.stats[1].hp > 90.0 and t < 15.0:
		await wait(0.25)
		t += 0.25
	check(g.stats[1].hp < 80.0, "Hai greift im Wasser nach %.1f s an" % t)
	shark.tired = 0.0
	shark.position = p.position + Vector3(4, 0, 0)
	await wait(0.1)
	g.stats[1].hit_t = 0.0
	g.srv_stab(shark.id, hold("spear"))
	check(shark.tired > 3.0 and shark.prey == 0, "Speerstich vertreibt den Hai")
	# Tauchen
	for s in g.fishes.values():
		s.tired = 500.0
	g.stats[1].hp = 100.0
	put(Vector3(out.x, -3.0, out.z))
	await wait(30.0)
	check(g.stats[1].hp > 95.0 and g.stats[1].air < 20.0, "30 Sekunden Luft beim Tauchen")
	await wait(8.0)
	check(g.stats[1].hp < 85.0, "Danach wird die Luft knapp")
	put(g.terrain.at(g.camp.x, g.camp.z))
	for s in g.fishes.values():
		s.tired = 0.0
	g.stats[1].hp = 100.0
	await wait(6.0)
	check(g.stats[1].hp > 99.0, "An Land greift kein Hai an")
	p.set_physics_process(true)
	# Fischerboot
	inv().slots[30] = ["wood", 5]
	while inv().count("rope") < 1:
		harvest("tuft", "grass", 3, "")
		craft("rope")
	check(craft("boat"), "Fischerboot aus 5 Holz und einem Seil")
	put(g.terrain.at(g.camp.x, g.camp.z))
	check(g.check_place("boat", p.position + Vector3(1, 0, 0), 0.0, 0, p.position) != "", "An Land lässt es sich nicht absetzen")
	# Random shore shapes can put the camp-facing launch point almost at
	# BOAT_LIMIT. Choose a real navigable bay with room for the full rowing
	# assertion, then still test the limit and grounding below.
	var ba := Vector2(g.camp.x, g.camp.z).angle()
	var away := Vector2.from_angle(ba)
	var bay := Vector2.ZERO
	var navigable := false
	for i in 64:
		var angle := ba + TAU * i / 64.0
		var candidate_dir := Vector2.from_angle(angle)
		var radius := g.terrain.shore(angle) + 7.0
		if radius + 14.0 >= Catalog.BOAT_LIMIT:
			continue
		var candidate := candidate_dir * radius
		var yaw := atan2(-candidate_dir.x, -candidate_dir.y)
		var clear := true
		for d in range(15):
			var q := candidate + candidate_dir * d
			if g.boat_room(Vector3(q.x, 0, q.y), yaw) < 0.0:
				clear = false
				break
		if clear:
			away = candidate_dir
			bay = candidate
			navigable = true
			break
	check(navigable, "Fischerboot: freie Fahrrinne vor dem Strand")
	if not navigable:
		get_tree().quit(1)
		return
	put(Vector3(bay.x - away.x * 5.0, 0, bay.y - away.y * 5.0))
	g.srv_place("boat", Vector3(bay.x, 0, bay.y), atan2(-away.x, -away.y), 0, hold("boat"))
	check(g.boats.size() == 1, "Boot liegt im Wasser")
	if g.boats.size() == 1:
		var boat: Thing = g.boats.values()[0]
		g.srv_use(boat.id, 8)
		check(g.boat_of(1) == boat, "Eingestiegen")
		var start := boat.position
		p.bot_wish = Vector3(0, 0, -1)   # rudern
		await wait(3.0)
		check(boat.position.distance_to(start) > 8.0 and p.position.distance_to(boat.position) < 2.0, "Boot fährt %.1f m und nimmt mit" % boat.position.distance_to(start))
		for e in g.fishes.values():
			if e.kind == "shark":
				e.position = boat.position + Vector3(3, -1, 0)
				e.tired = 0.0
		g.stats[1].hp = 100.0
		await wait(4.0)
		check(g.stats[1].hp > 99.0, "Im Boot greift kein Hai an")
		await wait(8.0)
		check(Vector2(boat.position.x, boat.position.z).length() < Catalog.BOAT_LIMIT + 1.0, "Weit draußen ist Schluss")
		p.bot_wish = Vector3(1, 0, 0)
		var dir := boat.rotation.y
		await wait(1.0)
		check(absf(angle_difference(dir, boat.rotation.y)) > 0.5, "Boot lässt sich lenken")
		boat.rotation.y = atan2(away.x, away.y)   # zurück zum Strand
		p.bot_wish = Vector3(0, 0, -1)
		await wait(12.0)
		check(g.boat_room(boat.position, boat.rotation.y) > -0.4 and p.row == 0.0, "Am Strand läuft es auf")
		g.srv_demolish(boat.id)
		check(g.boats.size() == 1, "Besetztes Boot lässt sich nicht einpacken")
		p.bot_wish = Vector3.ZERO
		g.srv_leave()
		await wait(1.0)
		check(g.boat_of(1) == null and p.position.distance_to(boat.position) > 1.0, "Ausgestiegen")
		g.srv_demolish(boat.id)
		check(g.boats.is_empty() and inv().count("boat") == 1, "Boot wieder eingepackt")
	inv().slots[hold("boat")] = null
	# Haus: Boden, vier Wände, Dach
	inv().slots[30] = ["wood", 64]
	inv().slots[31] = ["wood", 64]
	var base := Vector3.INF
	for r in [15.0, 22.0, 30.0, 38.0]:
		for k in 24:
			var q: Vector2 = Vector2.from_angle(k * TAU / 24) * r
			var y := g.terrain.height(q.x, q.y) + 0.45
			# Am Hang ragte sonst die Erde durch den Hausboden, und Fallengelassenes läge auf ihr
			var peak := -INF
			for i in 77:
				peak = maxf(peak, g.terrain.height(q.x + (i % 7) * 0.5 - 1.5, q.y + (i / 7) * 0.6 - 1.5))
			y = maxf(y, peak)
			put(Vector3(q.x + 2.5, y, q.y))
			var here := Vector3(q.x, y, q.y)
			if base != Vector3.INF or g.check_place("h_floor", here, 0.0, 0, p.position) != "":
				continue
			# Daneben muss noch ein zweiter Boden passen
			var probe := g._spawn("h_floor", here, 0.0, 0)
			if g.check_place("h_floor", here + Vector3(0, 0, 3), 0.0, probe, p.position) == "":
				base = here
			g.cl_gone(probe, false)
	check(base != Vector3.INF, "Bauplatz für das Haus gefunden")
	put(base + Vector3(2.5, 0.3, 0))
	g.srv_place("h_floor", base, 0.0, 0, 0)
	for e in [["h_floor", Vector3(0, 0, 3)], ["h_wall", Vector3(0, 0.1, -1.5)], ["h_doorway", Vector3(-1.5, 0.1, 0)], ["h_window", Vector3(1.5, 0.1, 0)], ["h_wall", Vector3(1.5, 0.1, 3)], ["h_wall", Vector3(-1.5, 0.1, 3)], ["h_wall", Vector3(0, 0.1, 4.5)], ["h_roof", Vector3(0, 2.8, 0)], ["h_roof", Vector3(0, 2.8, 3)]]:
		# Wie im Spiel: über das Anvisieren, damit das Teil einrastet
		var want: Vector3 = base + e[1]
		var spot := {}
		for q in Building.places(g.things, e[0], want):
			if q[0].distance_to(want) < 0.25 and g.check_place(e[0], q[0], q[1], q[2], p.position) == "":
				spot = {"pos": q[0], "yaw": q[1], "parent": q[2]}
				break
		if spot.is_empty():
			check(false, "%s rastet nicht ein bei %s" % [e[0], e[1]])
		else:
			g.srv_place(e[0], spot.pos, spot.yaw, spot.parent, 0)
	var parts := all(func(o): return o.def.kind == "build")
	check(parts.size() == 10, "Haus aus %d Teilen gebaut" % parts.size())
	check(parts.all(func(o): return o.crew == 1), "Gebautes gehört dem Bündnis")
	# Hängematte zwischen den Wänden bei x = 1,5 und -1,5
	while inv().count("grass") < 10 and harvest("tuft", "grass", 10, ""):
		pass
	var had := inv().count("grass")
	check(craft("hammock"), "Hängematte gemacht")
	check(had - inv().count("grass") == 10, "kostet genau 10 Gras")
	put(base + Vector3(0, 0.3, 2.2))
	check(g.check_place("hammock", base + Vector3(0, 0.8, -0.3), 0.0, 0, p.position).contains("Wände"), "Hinweis, wo keine Wände gegenüberstehen")
	g.srv_place("hammock", base + Vector3(0.3, 0.6, 3.2), 0.0, 0, hold("hammock"))
	var nets := all(func(o): return o.type == "hammock")
	check(nets.size() == 1 and nets[0].position.distance_to(base + Vector3(0, 0.75, 3)) < 0.1, "Hängematte hängt zwischen den Wänden")
	g.srv_use(nets[0].id, 8)
	put(base + Vector3(20, 3, 0))
	g.hurt_player(1, 500.0, Vector3.ZERO)
	await wait(8.5)
	check(p.position.distance_to(nets[0].position) < 2.0, "wacht nach dem Tod an der Hängematte auf")
	_stones()
	var side := all(func(o): return o.type == "h_wall" and o.id in nets[0].data.walls)
	g.srv_demolish(side[0].id)
	check(all(func(o): return o.type == "hammock").is_empty() and all(func(o): return o.type == "p_hammock").size() == 1, "ohne Wand fällt sie herunter")
	g.hurt_player(1, 500.0, Vector3.ZERO)
	await wait(8.5)
	check(p.position.distance_to(g.camp) < 4.0, "ohne Hängematte wacht man wieder am Strand auf")
	# Schatztruhen
	var chests := all(func(o): return o.type == "chest")
	check(chests.size() == Catalog.CHESTS, "%d Schatztruhen auf der Insel" % chests.size())
	var money := inv().count("gold")
	var stock := [inv().count("wood"), inv().count("rope")]
	put(chests[0].position + Vector3(1.2, 0.2, 0))
	g.srv_use(chests[0].id, 8)
	check(inv().count("gold") > money and inv().count("wood") > stock[0] and inv().count("rope") > stock[1] and chests[0].data != null, "Truhe gibt Gold, Holz und Seile")
	money = inv().count("gold")
	g.srv_use(chests[0].id, 8)
	check(inv().count("gold") == money, "aber nur einmal")
	put(base + Vector3(2.5, 0.3, 0))
	var door: Thing = all(func(o): return o.type == "h_doorway")[0]
	g.srv_use(door.id, 8)
	check(door.data == true, "Tür geht auf")
	# Zweite Spitzhacke
	for e in [["stone", 4], ["rope", 2], ["bamboo", 2]]:
		inv().add(e[0], e[1])
	check(inv().missing(0) == {} or inv().missing(0).has("grass"), "Fehlendes Material wird benannt")
	var picks := inv().count("pick")
	var nr := Catalog.RECIPES.find(Catalog.RECIPES.filter(func(r): return r.out == "pick")[0])
	for i in 2:
		g.srv_inv("craft", nr)
	check(inv().count("pick") == picks + 2, "Zwei Spitzhacken nacheinander gemacht")
	# Alter Stand mit Resten im Handwerksfeld, und ein voller Rucksack
	var packed := []
	packed.resize(46)
	packed[0] = ["grass", 4]
	packed[40] = ["stone", 2]
	packed[45] = ["pick", 1]
	var older := Inv.new(packed)
	check(older.count("stone") == 2 and older.count("pick") == 1 and older.slots.size() == Inv.SIZE, "Reste aus dem alten Handwerksfeld landen im Rucksack")
	for i in Inv.PACK:
		older.slots[i] = ["grass", 64]
	check(older.craft(0) == 0 and older.count("grass") == 64 * Inv.PACK, "Voller Rucksack: nichts geht verloren")
	inv().take("pick", 2)
	# Fallen lassen im Haus: Es muss auf dem Boden liegen, im Haus bleiben und sich aufheben lassen
	for k in 6:
		put(base + Vector3(0, 0.15, 0))
		p.net_yaw = k * TAU / 6
		g.srv_inv("drop", hold("pick"))
		var lost: Thing = all(func(o): return o.type == "p_pick")[0]
		await wait(0.1)
		var eye := p.position + Vector3.UP * Player.EYE
		var ray := PhysicsRayQueryParameters3D.create(eye, eye + (lost.position + Vector3.UP * 0.15 - eye) * 1.1, Catalog.SOLID | Catalog.L_PICKUP)
		var seen := g.get_world_3d().direct_space_state.intersect_ray(ray)
		if absf(lost.position.y - base.y - 0.1) > 0.03 or absf(lost.position.x - base.x) > 1.45 or lost.position.z < base.z - 1.45 or not seen.get("collider") is Thing or seen.collider.def.kind != "pickup":   # ein anderes Fundstück davor stört nicht
			check(false, "Spitzhacke liegt erreichbar im Haus, Richtung %d: %s, davor %s" % [k, lost.position - base, seen.collider.type if seen.get("collider") is Thing else "nichts"])
		g.srv_use(lost.id, 8)
	check(inv().count("pick") == 1, "Im Haus Fallengelassenes lässt sich wieder aufheben")
	g._spawn("p_stone", base + Vector3(0.5, -0.4, 0.5), 0.0, 0, 3.0)   # so lag es bis 0.2.1 unter dem Boden
	g._unearth()
	check(all(func(o): return o.type == "p_stone" and o.position.distance_to(base + Vector3(0.5, 0.1, 0.5)) < 0.01 and o.hp == 3.0).size() == 1, "Unter dem Hausboden Begrabenes kommt nach oben")
	var floors := all(func(o): return o.type == "h_floor" and o.parent_id == 0)
	var wood := inv().count("wood")
	for i in range(28, 36):   # Platz für alles, was zurückkommt
		inv().slots[i] = null
	wood = inv().count("wood")
	var rock := inv().count("stone")
	var due := Building.refund(g, Building.fall(g, floors[0].id)[0])
	g.srv_demolish(floors[0].id)
	await wait(0.1)
	check(inv().count("wood") - wood == due.get("wood", 0) and inv().count("stone") - rock == due.get("stone", 0) and due.has("stone"), "Alle Rohstoffe kommen zurück: %s" % Catalog.cost_text(due))
	check(inv().count("wood") > wood, "Abreißen gibt Holz zurück (%d), %d Teile bleiben" % [inv().count("wood") - wood, all(func(o): return o.def.kind == "build").size()])
	# Tisch und Schiff
	var beach := g.terrain.at(g.camp.x, g.camp.z)
	put(beach)
	g.srv_place("ship", Vector3.ZERO, 0.0, 0, hold("blueprint"))
	check(g.ship() == null, "Ohne Tisch kein Schiffsbau")
	while inv().count("rope") < 1:
		harvest("tuft", "grass", 3, "")
		craft("rope")
	check(craft("desk"), "Tisch aus Holz und Seil")
	put(beach)
	for k in 24:
		at = p.position + Vector3(3.0, 0, 0).rotated(Vector3.UP, k * TAU / 24)
		at = g.terrain.at(at.x, at.z)
		if g.check_place("desk", at, 0.0, 0, p.position) == "" and at.y > 0.3:
			break
	g.srv_place("desk", at, 0.0, 0, hold("desk"))
	var desks := all(func(o): return o.type == "desk")
	check(desks.size() == 1, "Tisch aufgestellt")
	g.srv_use(desks[0].id, 8)
	check(g.has_plan(), "Blaupause ausgebreitet")
	for k in 24:   # am Strand entlang, bis der Platz frei ist
		var a := Vector2(g.camp.x, g.camp.z).angle() + k * TAU / 24
		var d := Vector2.from_angle(a) * (g.terrain.shore(a) - 2.0)
		put(g.terrain.at(d.x, d.y))
		g.srv_place("ship", Vector3.ZERO, 0.0, 0, hold("blueprint"))
		if g.ship():
			break
	check(g.ship() != null, "Bauplatz am Strand abgesteckt")
	var here := p.position
	var rounds := 0
	while g.ship_stage() < Catalog.SHIP.size() and rounds < 40:
		rounds += 1
		var cost: Dictionary = Catalog.SHIP[g.ship_stage()].cost
		for k in cost:
			if k == "rope":
				while inv().count("rope") < cost[k] and harvest("tuft", "grass", 3, ""):
					craft("rope")
			elif k == "wood":
				harvest("palm", "wood", cost[k], "pick")
			else:
				for i in 40:
					if inv().count(k) >= cost[k]:
						break
					harvest("palm", "wood", inv().count("wood") + 1, "pick")
				if inv().count(k) < cost[k]:   # liegt schon genug im Rucksack, geht es mit dem Nächsten weiter
					break
		put(here)
		g.srv_use(g.ship().id, 8)
	check(g.ship_stage() == Catalog.SHIP.size(), "Schiff nach %d Lieferungen fertig, %d Palmen stehen noch" % [rounds, all(func(o): return o.type == "palm").size()])
	# Speichern und Laden, mit fertigem Schiff
	g.save_path = "user://test_stand.dat"
	g.stats[1].hunger = 55.0
	var fixed := func(): return all(func(t): return t.type != "p_mussel_raw").size()   # Muscheln wachsen beim Laden nach
	var things: int = fixed.call()
	var gold: int = g.stats[1].gold
	g.save()
	# So sieht ein Stand aus 0.2.1 aus: Totenköpfe und Gold liegen noch herum
	var old := Game.saved(g.save_path)
	old.erase("tidy")
	for e in ["skull", "hoard", "p_gold"]:
		old.things.append([90000 + old.things.size(), e, Vector3.ZERO, 0.0, 1.0, 0, null, 0])
	# Bis 0.2.7 gab es nur eine Insel, und niemand konnte an Bord sein
	var lone: Dictionary = old.duplicate(true)
	for k in ["world", "isles", "crews", "next_crew", "wide"]:
		lone.erase(k)
	for e in lone.things:
		if e[1] == "ship":
			e[6] = {"stage": e[6].stage, "have": {}}
	_store(lone)
	g._clear()
	check(g._load() and g.isles.size() == Isles.COUNT + Isles.HOMES + Isles.NAVY + Isles.HARBOR + 1 and g.ship_stage() == Catalog.SHIP.size() and g.big.data.aboard == [], "Stand aus 0.2.6 bekommt die neuen Inseln dazu")
	# 0.19 had the same world seed but no Navy islands. Old island IDs and saved ship survive.
	var before := Isles.plan(int(old.world))
	var first_navy := Isles.COUNT + Isles.HOMES + 1
	for saved_isle_id in old.isles.keys():
		if saved_isle_id >= first_navy:
			old.isles.erase(saved_isle_id)
	_store(old)
	g._clear()
	var ok := g._load()
	check(ok and g.isles.size() == first_navy + Isles.NAVY + Isles.HARBOR and g.isles[first_navy].form.get("navy", -1) == 0 and g.isles[first_navy+1].form.get("navy", -1) == 1, "Stand aus 0.19 erhält beide Marineinseln")
	var same := true
	for existing_isle_id in range(1, first_navy):
		same = same and g.isles[existing_isle_id].mid == before[existing_isle_id-1].mid
	check(same, "Bestehende Inselkoordinaten bleiben erhalten")
	g.stats.clear()
	g.roster.clear()
	g._add_player(1, "Spieler", Cfg.pid)
	check(ok and fixed.call() == things and g.ship_stage() == Catalog.SHIP.size() and g.stats[1].inv.count("spear") == 1 and absf(g.stats[1].hunger - 55.0) < 1.0 and g.stats[1].gold == gold, "Spielstand geladen: %d Dinge, Schiff und Rucksack sind da" % g.things.size())
	g.stats.clear()
	g._add_player(1, "Fremder", "andere-kennung")
	check(inv().count("spear") == 0, "Andere Kennung bekommt nicht den Rucksack eines anderen")
	# Tod
	g.hurt_player(1, 500.0, Vector3.ZERO)
	check(not g.stats[1].alive, "Tod")
	await wait(9.0)
	check(g.stats[1].alive and g.stats[1].hp >= 70.0, "Nach 8 Sekunden zurück am Strand")
	await _voyage(here)
	await _raid()
	_union()
	g.save_path = ""
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))

## Steuern wie ein Spieler: Bug auf das Ziel, dicht davor Segel einholen.
## Vor den größten Inseln ist es schon knapp 100 m vor der Mitte zu flach, dort gilt das Ziel als erreicht.
func _sail_to(goal: Vector2, stop: float) -> bool:
	for i in 1600:
		var b := g.big
		var d := goal - Vector2(b.position.x, b.position.z)
		if d.length() < stop or (i > 20 and p.way == 0.0 and d.length() < stop + 70.0):
			break
		var off := angle_difference(b.rotation.y, atan2(d.x, d.y))
		p.bot_wish = Vector3(-clampf(off * 3.0, -1.0, 1.0), 0, -1.0 if absf(off) < 0.6 else (1.0 if p.sail > 0.1 else -0.001))
		await wait(0.25)
	p.bot_wish = Vector3(0, 0, 1)
	for i in 40:
		await wait(0.1)
		if p.sail <= 0.0:
			break
	p.bot_wish = Vector3.ZERO
	await wait(5.0)
	return Vector2(g.big.position.x, g.big.position.z).distance_to(goal) < stop + 75.0

func _helm() -> void:
	p.deck = ShipDeck.HELM
	await wait(0.3)
	g.srv_helm(true)
	await wait(0.2)

## Mit dem Einmaster zu einer unbewohnten Insel und zurück. Die Heimat bleibt dabei, wie sie war.
func _voyage(here: Vector3) -> void:
	p.set_physics_process(true)
	check(g.isles.size() == Isles.COUNT + Isles.HOMES + Isles.NAVY + Isles.HARBOR + 1, "%d Inseln ringsum" % (g.isles.size() - 1))
	var tight := 1e9
	var harbor_tight := 1e9
	for a in g.isles:
		for b in g.isles:
			if a != b:
				if a.form.has("harbor") or b.form.has("harbor"):
					harbor_tight=minf(harbor_tight,a.mid.distance_to(b.mid))
				else:tight=minf(tight,a.mid.distance_to(b.mid))
	check(tight >= Isles.GAP - 1.5, "Zwischen den normalen Inseln liegen mindestens %d m" % tight)
	check(harbor_tight>=Isles.HARBOR_GAP, "Zentraler neutraler Hafen: %d m Abstand, keine überlappenden Inseln" % harbor_tight)
	var home := all(func(o): return o.def.kind in ["build", "desk", "fire"]).size()
	put(here)
	g.srv_use(g.ship().id, 8)
	await wait(0.2)
	check(g.aboard(1) and g.helmsman() == 0 and absf(p.position.y - g.big.position.y - ShipDeck.MAIN) < 0.2, "An Bord, noch steuert niemand")
	await _helm()
	check(g.helmsman() == 1, "Am Steuer")
	var t: Terrain = g.isles[1]
	var front := g.big.to_global(Vector3(0, 0, 150))   # die Insel, die vor dem Bug liegt
	for o in g.isles.slice(2,Isles.COUNT+1):
		if o.from_mid(front) < t.from_mid(front):
			t = o
	var nr := g.isles.find(t)
	var start := g.big.position
	check(t.mid.length() < 960.0, "Nächste Insel „%s“ liegt %d m entfernt" % [t.form.name, t.mid.length()])
	p.bot_wish = Vector3(0, 0, -1)   # erst vom Strand weg
	await wait(4.0)
	check(await _sail_to(t.mid, 30.0), "Hingesegelt, %d m weit" % start.distance_to(g.big.position))
	check(t.state == Terrain.AWAKE and g.waiting.is_empty(), "Die Insel ist aufgewacht")
	var there := func(o): return g.isle_of(o.position) == g.isles[nr] and o.def.kind != "ship"
	check(all(there).size() > 20 and g.crabs.values().any(func(c): return c.isle == t) and g.fishes.values().any(func(c): return c.isle == t), "Dort gibt es %d Dinge, Krabben und Fische" % all(there).size())
	check(p.way == 0.0 and g.ship_room(g.big.position, g.big.rotation.y) > -0.1, "Vor dem Strand ist es zu flach zum Weiterfahren")
	g.srv_ashore()
	await wait(0.5)
	check(not g.aboard(1) and g.helmsman() == 0 and t.from_mid(p.position) < 100.0, "Von Bord gegangen, %.1f m tief" % -t.height(p.position.x, p.position.z))
	var ta := t.angle_of(p.position)
	put(t.coast_at(ta, -3.0) + Vector3.UP * 0.2)
	await wait(1.5)
	check(t.seen and p.is_on_floor(), "Insel entdeckt, der Boden trägt")
	inv().slots[8] = null
	var loot: Thing = null
	for o in all(there):
		if o.type == "p_stone":
			loot = o
	var before := inv().count("stone")
	put(loot.position + Vector3.UP * 0.2)
	g.srv_use(loot.id, 8)
	check(inv().count("stone") > before, "Fremde Steine eingesammelt")
	var cid := loot.id
	var left := all(there).size()
	# Unterwegs speichern und laden
	g.save_path = "user://test_stand.dat"
	var berth := g.big.position
	var pid: String = g.stats[1].pid
	g.save()
	g._clear()
	var ok := g._load()
	t = g.isles[nr]
	g.stats.clear()
	g.roster.clear()
	g._add_player(1, "Spieler", pid)
	p = g.players[1]
	p.frozen = true
	await wait(4.0)
	check(ok and g.isle_of(p.position) == t and p.is_on_floor() and t.seen and g.big.position.distance_to(berth) < 0.5, "Nach dem Laden wieder auf der fremden Insel, das Schiff wartet")
	check(all(there).size() == left and not g.things.has(cid), "Dort liegt noch genau, was liegen blieb (%d von %d)" % [all(there).size(), left])
	# Heim
	put(g.big.position + Vector3(3, 1, 0))
	g.srv_use(g.big.id, 8)
	await wait(0.2)
	await _helm()
	p.bot_wish = Vector3(0, 0, 1)   # rückwärts vom Strand weg
	await wait(9.0)
	check(g.big.position.distance_to(berth) > 5.0, "Rückwärts vom Strand gelöst")
	check(await _sail_to(Vector2.ZERO, 30.0), "Zurück zur Heimatinsel")
	p.bot_wish = Vector3.ZERO
	g.srv_ashore()
	put(g.terrain.at(-t.mid.normalized().x * 45.0, -t.mid.normalized().y * 45.0))
	await wait(1.5)
	check(t.state == Terrain.ASLEEP and t.stored.size() == left and all(there).is_empty(), "Die fremde Insel schläft und behält ihre Dinge")
	check(all(func(o): return o.def.kind in ["build", "desk", "fire"]).size() == home, "Zu Hause steht alles noch")
	# Der Rand der Karte
	put(Vector3(1900, 0, 1900))
	await wait(0.3)
	check(p.position.length() < 2900.0, "Ein Schwimmer weit draußen lebt")
	DirAccess.remove_absolute("user://test_stand.dat")

## Jemand kommt samt schlafender Insel und Schiff dazu, der Server startet neu, und beim Verlassen geht alles zurück
func _union() -> void:
	put(g.camp + Vector3.UP * 0.3)
	g.save_path = "user://test_stand.dat"
	var c := g._found("Anna")
	var nr: int = g.crews[c].isle
	g.known["anna"] = {"crew": c}
	g.crews[c].seen = [3, 5]
	g.isles[nr].stored = [[80001, "h_floor", g.crews[c].camp, 0.0, 1.0, 0, null, c], [80002, "palm", g.crews[c].camp, 0.0, 1.0, 0, null, 0]]
	g.isles[nr].known = true
	var boat := g._spawn("ship", g.crews[c].camp + Vector3(60, 0, 0), 0.0, 0, 1.0, {"stage": 1, "have": {}, "aboard": [], "helm": 0}, c)
	var own := g.crew_ship(1)
	var old := g.crews.duplicate(true)   # Stand vor 0.7.1: Bündnisse kennen noch keine weiteren Inseln
	check(not old[1].has("also") and g._members(c).size() == 1, "Bündnis aus einem älteren Stand")
	g._merge(c, 1, "anna")
	g.known.anna.crew = 1
	check(not g.crews.has(c) and g.owner_of(nr) == 1 and g.isles[nr].stored[0][7] == 1 and g.isles[nr].stored[1][7] == 0, "Die schlafende Insel gehört jetzt dem Bündnis, Palmen niemandem")
	check(g.things[boat].crew == 1 and g.crew_ship(1) == own and 5 in g.crews[1].seen and nr in g.crews[1].seen, "Beide Schiffe gehören dazu, das fertige zählt, die Karte ist gemeinsam")
	g.save()
	g._clear()
	check(g._load() and g.crews[1].also[nr].pid == "anna" and g.owner_of(nr) == 1 and g.things[boat].crew == 1 and g.isles[nr].stored.any(func(d): return d[1] == "h_floor" and d[7] == 1), "Nach dem Neustart des Servers noch immer")
	var n := g._take_back(1, "anna", "Anna")
	check(n != 0 and g.crews[n].isle == nr and g.owner_of(nr) == n and g.things[boat].crew == n and g.isles[nr].stored.any(func(d): return d[1] == "h_floor" and d[7] == n) and g.crews[1].also.is_empty(), "Wer geht, bekommt Insel, Haus und Schiff zurück")
	check(g._take_back(1, "ben", "Ben") == 0, "Wer nichts mitgebracht hat, bekommt eine neue Insel")
	# Mehr Spieler als Heimatinseln
	var used := {}
	for i in 40:
		var k := g._found("Gast %d" % i)
		if k != 0:
			used[g.crews[k].isle] = true
			g._spawn("fire", g.crews[k].camp, 0.0, 0, 1.0, [], k)   # hat etwas gebaut, die Insel bleibt vergeben
	var wild := used.keys().filter(func(i): return i > 0 and i <= Isles.COUNT)
	check(used.size() + 2 >= 20 and wild.size() > 0, "Platz für %d Bündnisse, %d davon auf bisher unbewohnten Inseln" % [used.size() + 2, wild.size()])
	check(wild.all(func(i): return Isles.stock(g.isles[i]).any(func(e): return e[0] == "spring") and Isles.stock(g.isles[i]).any(func(e): return e[0] == "bamboo")), "Dort gibt es Wasser und Bambus")
	var last: int = g.crews.keys()[-1]
	for t in g.things.values():
		if t.crew == last:
			g.cl_gone(t.id, false)
	var free: int = g.crews[last].isle
	var next := g._found("Nachzügler")
	check(next != 0 and g.crews[next].isle == free and not g.crews.has(last), "Zuletzt wird die Insel eines Abwesenden frei, der nichts gebaut hat")
	check(g._found("Zu viel") == 0 or not g.crews.has(next), "Bebaute Inseln werden nie neu vergeben")
	DirAccess.remove_absolute("user://test_stand.dat")

## Zweites Bündnis mit eigener Insel: Haus verschlossen, aber aufzuschlagen, alles andere lässt sich klauen
func _raid() -> void:
	var c := g._found("Die Anderen")
	var t: Terrain = g.isles[g.crews[c].isle]
	check(c == 2 and t.form.kind < 0 and t.height(g.crews[c].camp.x, g.crews[c].camp.z) > 0.0, "Zweites Bündnis bekommt „%s“, %d m entfernt" % [t.form.name, t.mid.length()])
	put(g.crews[c].camp + Vector3.UP * 0.3)
	await until(func(): return t.state == Terrain.AWAKE and g.waiting.is_empty(), 20)
	await wait(1.2)
	var there := func(type): return all(func(o): return o.type == type and g.isle_of(o.position) == t).size()
	check(there.call("spring") == 1 and there.call("palm") > 50 and there.call("bamboo") > 15 and there.call("pile") > 8 and there.call("p_stone") > 20, "Die neue Heimat hat Quelle, %d Palmen, %d Bambus, %d Steinhaufen" % [there.call("palm"), there.call("bamboo"), there.call("pile")])
	check(t.seen and g.seen_count() == g.crews[1].seen.filter(func(n): return n <= Isles.COUNT).size(), "Fremde Heimat entdeckt, sie zählt nicht zu den 30")
	var at: Vector3 = g.crews[c].camp + Vector3(0, 0.5, 0)
	var f := g._spawn("h_floor", at, 0.0, 0, 1.0, null, c)
	var w := g._spawn("h_doorway", at + Vector3(0, 0.1, 1.5), 0.0, f, 1.0, null, c)
	var s := g._spawn("h_stone_door", at + Vector3(0, 0.1, 1.5), 0.0, w, 1.0, null, c)
	var b := g._spawn("fire", at + Vector3(4, 0, 0), 0.0, 0, 1.0, [], c)
	put(at + Vector3(0, 0.2, 3.5))
	g.srv_use(w, 8)
	check(g.things[w].data != true, "Fremde Tür ist verschlossen")
	g.srv_demolish(w)
	check(g.things.has(w), "Das Abrisswerkzeug hilft bei fremden Häusern nicht")
	inv().slots.fill(null)
	inv().add("pick", 1)
	var hits := 0
	while g.things.has(w) and hits < 99:
		hits += 1
		g.stats[1].hit_t = 0.0
		g.srv_hit(w, hold("pick"))
		if hits == 23:
			check(g.things.has(s), "Die Steinwand hält 23 Schläge")
	check(hits == 32 and not g.things.has(s) and g.things.has(f), "Verstärkte Wand nach %d Schlägen eingeschlagen" % hits)
	var loot: int = Catalog.THINGS.h_stone_door.cost.stone / 2
	check(inv().count("stone") == loot, "Beute: %d Stein und %d Holz" % [inv().count("stone"), inv().count("wood")])
	g.srv_demolish(b)
	check(not g.things.has(b) and inv().count("campfire") == 1, "Fremdes Lagerfeuer geklaut")
	var own := g.ship()
	var other := g._spawn("ship", own.position + Vector3(400, 0, 0), 0.0, 0, 1.0, {"stage": Catalog.SHIP.size(), "have": {}, "aboard": [], "helm": 0}, c)
	check(g.ship() == own and g.crew_ship(c).id == other, "Jedes Bündnis hat seinen eigenen Einmaster")
	put(g.things[other].position + Vector3(3, 1, 0))
	g.srv_use(other, 8)
	check(not g.aboard(1), "Ein fremdes Schiff nimmt einen nicht mit")
	g.crews.erase(c)
	g.srv_use(other, 8)
	check(g.ship_of(1) == g.things[other], "Ein herrenloses schon")
	g._leave_ship(1)

func until(f: Callable, secs: float) -> void:
	for i in int(secs * 20):
		if f.call():
			return
		await wait(0.05)
