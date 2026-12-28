extends Node
## Mitspieler ohne Bedienung für den Netzwerktest. Zwei davon treten einem echten Server bei:
## godot --headless --path . -- --join=127.0.0.1:PORT --name=A --bot=res://tests/netz.gd
var main: Node
var fails := 0
var g: Game
var p: Player

func check(ok: bool, what: String) -> void:
	print(("ok      " if ok else "FEHLER  ") + Cfg.player_name + ": " + what)
	fails += int(not ok)

func until(f: Callable, secs: float) -> bool:
	var end := Time.get_ticks_msec() + secs * 1000
	while Time.get_ticks_msec() < end:
		if f.call():
			return true
		await get_tree().create_timer(0.05, true, false, true).timeout
	return false

func wait(s: float) -> void:
	await until(func(): return false, s)

## Jeder beginnt allein. A lädt ein, bis size zusammen sind, wer sonst kommt, nimmt an
func enlist(size := 2) -> void:
	if not await until(func(): return main.game and main.game.ready_to_play and main.game.players.has(main.game.me), 30):
		return
	var o: Game = main.game
	var mine := func() -> int: return o.crews.get(o.crew_of(o.me), {}).get("count", 1)
	if Cfg.player_name == "A":
		var end := Time.get_ticks_msec() + 40000
		while mine.call() < size and Time.get_ticks_msec() < end:
			for id in o.roster:
				if o.crew_of(id) != o.crew_of(o.me) and not id in o.sent:
					o.srv_invite.rpc_id(1, id, "Crew A")
			await wait(0.3)
	elif mine.call() < 2:
		await until(func(): return not o.invited.is_empty(), 40)
		o.srv_accept.rpc_id(1, true)
		await until(func(): return mine.call() > 1, 10)

func things(type: String) -> Array:
	return g.things.values().filter(func(t): return t.type == type)

func go(at: Vector3) -> void:
	p.position = at
	await wait(0.25)

## Hingehen und schlagen, bis genug da ist
func harvest(type: String, item: String, n: int, sel: int) -> bool:
	for i in 60:
		if g.bag.count(item) >= n:
			return true
		var l := things(type)
		if l.is_empty():
			return false
		await go(l[0].position + Vector3(1.0, 0.2, 0))
		g.srv_hit.rpc_id(1, l[0].id, sel)
		await wait(0.35)
	return false

func _ready() -> void:
	main = get_node("/root/Main")
	Cfg.pid = "test-" + Cfg.player_name
	if Net.args.has("expect"):
		# Soll abgelehnt werden
		await until(func(): return main.menu and Net.args["expect"] in main.menu.notice, 12)
		check(main.menu and Net.args["expect"] in main.menu.notice, "Abgelehnt mit „%s“" % (main.menu.notice if main.menu else "nichts"))
		return get_tree().quit(fails)
	var back := Net.args.has("zurueck")
	const LOOKS := {"A": {"model": "captain", "hat": "hat_captain", "tone": 4, "vest": 0}, "B": {"model": "pirate", "hat": "hat_tricorn", "tone": 6, "vest": 3}}
	Cfg.look = {} if back else LOOKS.get(Cfg.player_name, {})   # beim zweiten Mal gilt, was der Server gespeichert hat
	await enlist()
	var ok := await until(func(): return main.game and main.game.ready_to_play and main.game.roster.size() == (1 if back else 2), 45)
	check(ok, "beigetreten")
	if not ok:
		return get_tree().quit(1)
	g = main.game
	p = g.players[g.me]
	p.frozen = true
	p.set_physics_process(false)
	var tick := Timer.new()   # meldet wie das echte Spiel zwanzigmal je Sekunde den Ort
	tick.timeout.connect(func(): g.srv_state.rpc_id(1, p.position, 0.0, 0.0, 0, 0))
	add_child(tick)
	tick.start(0.05)
	await until(func(): return not g.bag.slots.all(func(s): return s == null), 5)
	if back:
		# Nach dem Neustart des Servers: Besitz und Bauten sind noch da
		check(g.bag.count("rope") >= 1, "Rucksack hat den Neustart überstanden")
		check(not things("h_floor").is_empty(), "Haus hat den Neustart überstanden")
		check(g.roster[g.me].look == LOOKS.A, "Aussehen hat den Neustart überstanden")
		await wait(0.5)
		print("ERGEBNIS %s: %d Fehler" % [Cfg.player_name, fails])
		return get_tree().quit(mini(fails, 1))
	var other: Player = g.players.values().filter(func(o): return o != p)[0]
	check(g.roster[other.peer].look == LOOKS["B" if Cfg.player_name == "A" else "A"], "sieht das Aussehen des anderen")
	print("PRUEFSUMME ", hash(g.terrain.pack().h))
	check(g.bag.count("pistol") == 1 and g.bag.count("blueprint") == 1, "hat Pistole und Blaupause")
	check(await until(func(): return g.crabs.size() >= 8 and g.fishes.size() >= 10, 5), "sieht %d Krabben, %d Fische und Haie" % [g.crabs.size(), g.fishes.size()])
	var from := other.net_pos
	await go(p.position + Vector3(2, 0, 0))
	check(await until(func(): return other.net_pos.distance_to(from) > 0.5, 10), "sieht den anderen laufen")
	if Cfg.player_name == "A":
		check(await harvest("tuft", "grass", 3, 5), "Gras geerntet")
		g.srv_inv.rpc_id(1, "craftall", 0)
		check(await until(func(): return g.bag.count("rope") >= 1, 5), "Seil gemacht")
		# Ablegen und mit der Taste E wieder aufheben
		g.srv_inv.rpc_id(1, "drop", range(Inv.SIZE).filter(func(i): return g.bag.item_at(i) == "rope")[0])
		check(await until(func(): return not things("p_rope").is_empty(), 5), "Abgelegtes liegt am Boden")
		await wait(0.2)
		for t in things("p_rope"):
			p.cam.look_at(t.position + Vector3.UP * 0.1)
			p._aim_at()
			p.use()
		check(await until(func(): return things("p_rope").is_empty() and g.bag.count("rope") >= 1, 5), "und kommt zurück in den Rucksack")
		# Holz einsammeln und einen Boden bauen
		for t in things("p_wood"):
			if g.bag.count("wood") >= 4:
				break
			await go(t.position)
			g.srv_use.rpc_id(1, t.id, 0)
			await wait(0.2)
		check(await until(func(): return g.bag.count("wood") >= 4, 5), "Treibholz aufgehoben")
		var done := false
		for r in [15.0, 25.0, 35.0]:
			for k in 24:
				var q: Vector2 = Vector2.from_angle(k * TAU / 24) * r
				var at := Vector3(q.x, g.terrain.height(q.x, q.y) + 0.4, q.y)
				if not done and g.check_place("h_floor", at, 0.0, 0, at + Vector3(2.4, 0, 0)) == "":
					done = true
					await go(at + Vector3(2.4, 0, 0))
					g.srv_place.rpc_id(1, "h_floor", at, 0.0, 0, 0)
	# B geht beim Warten hin und her. A sieht ihn sonst nur laufen, wenn beide im selben Moment anfangen
	var spot := p.position
	check(await until(func():
		if Cfg.player_name == "B":
			p.position = spot + Vector3(sin(Time.get_ticks_msec() * 0.002) * 1.5, 0, 0)
		return not things("h_floor").is_empty(), 30), "sieht den gebauten Boden")
	if Cfg.player_name == "B":
		# Eine Krabbe stechen: beide sehen dasselbe Ende
		var c: Crab = g.crabs.values()[0]
		var cid := c.id
		for i in 30:
			if not g.crabs.has(cid):
				break
			await go(g.crabs[cid].position + Vector3(1, 0, 0))
			g.srv_stab.rpc_id(1, cid, 8)
			await wait(0.35)
		check(not g.crabs.has(cid), "Krabbe erlegt")
	check(await until(func(): return not things("p_crab_raw").is_empty(), 25), "sieht die erlegte Krabbe liegen")
	# Zusammen Boot fahren
	if Cfg.player_name == "A":
		await harvest("tuft", "grass", 3, 5)
		g.srv_inv.rpc_id(1, "craftall", 0)
		for t in things("p_wood"):
			if g.bag.count("wood") >= 5:
				break
			await go(t.position)
			g.srv_use.rpc_id(1, t.id, 0)
			await wait(0.2)
		var r := 0
		while Catalog.RECIPES[r].out != "boat":
			r += 1
		g.srv_inv.rpc_id(1, "craft", r)
		check(await until(func(): return g.bag.count("boat") == 1, 5), "Fischerboot gemacht")
		for i in Inv.BAR:
			if g.bag.item_at(i) == "boat":
				var out := Vector2.from_angle(0.5)
				var q: Vector2 = out * (g.terrain.shore(0.5) + 8.0)
				await go(Vector3(q.x - out.x * 4.0, 0, q.y - out.y * 4.0))
				g.srv_place.rpc_id(1, "boat", Vector3(q.x, 0, q.y), atan2(-out.x, -out.y), 0, i)
	check(await until(func(): return g.boats.size() == 1, 30), "sieht das Boot")
	if g.boats.size() == 1:
		var b: Thing = g.boats.values()[0]
		var start := b.position
		if Cfg.player_name == "B":
			await until(func(): return b.data.size() == 1, 10)
			await go(b.position + Vector3(1.5, 0, 0))
		# Nach einem Ruckler kommt E vor dem neuen Ort beim Server an, dann drückt man eben noch einmal
		for i in 12:
			if g.boat_of(g.me) == null:
				g.srv_use.rpc_id(1, b.id, 0)
			if await until(func(): return b.data.size() == 2, 1):
				break
		check(b.data.size() == 2, "beide sitzen im Boot")
		if Cfg.player_name == "A":
			for i in 40:
				b.position += Vector3(cos(0.5), 0, sin(0.5)) * 0.25
				g.srv_boat.rpc_id(1, b.position, b.rotation.y)
				await wait(0.05)
		check(await until(func(): return b.position.distance_to(start) > 7.0, 12), "Boot fährt")
		check(other.position.distance_to(b.position) < 2.5, "der andere fährt mit")
		await wait(1.0)
		g.srv_leave.rpc_id(1)
		check(await until(func(): return b.data.is_empty(), 10), "beide ausgestiegen")
	await wait(1.5)
	print("ERGEBNIS %s: %d Fehler" % [Cfg.player_name, fails])
	get_tree().quit(mini(fails, 1))
