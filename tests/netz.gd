extends Node
## Mitspieler ohne Bedienung für den Netzwerktest. Zwei davon treten einem echten Server bei:
## godot --headless --path . --fixed-fps 60 -- --join=127.0.0.1:PORT --name=A --bot=res://tests/netz.gd
var main: Node
var fails := 0
var ended := ""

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

func _ready() -> void:
	main = get_node("/root/Main")
	Net.failed.connect(func(w): ended = w)
	Net.lost.connect(func(w): ended = w)
	if Net.args.has("expect"):
		# Soll abgelehnt werden
		await until(func(): return main.menu and Net.args["expect"] in main.menu.notice, 12)
		check(main.menu and Net.args["expect"] in main.menu.notice, "Abgelehnt mit „%s“" % (main.menu.notice if main.menu else "nichts"))
		return get_tree().quit(fails)
	var ok := await until(func(): return main.game and main.game.ready_to_play and main.game.roster.size() == 2, 25)
	check(ok, "beigetreten, beide Spieler da")
	if not ok:
		return get_tree().quit(1)
	var g: Game = main.game
	var p: Player = g.players[g.me]
	p.frozen = true
	var other: Player = g.players.values().filter(func(o): return o != p)[0]
	print("PRUEFSUMME ", hash(g.terrain.pack().h), " ", g.things.size(), " ", g.base)
	g.srv_ready.rpc_id(1)
	check(await until(func(): return g.phase == Game.BUILD, 10), "beide bereit, Vorbereitung läuft")
	if Cfg.player_name == "A":
		# Aufheben: hingehen und E
		var it: Array = g.things.values().filter(func(t): return t.type == "p_stone")
		it.sort_custom(func(a, b): return a.position.length() < b.position.length())
		var id: int = it[0].id
		p.position = it[0].position + Vector3(0.6, 0.3, 0)
		await until(func(): return false, 0.6)
		var had: int = g.stash.stone
		g.srv_use.rpc_id(1, id)
		check(await until(func(): return not g.things.has(id) and g.stash.stone == had + 2, 5), "Stein aufgehoben, liegt im gemeinsamen Lager")
		# Bauen: freien Platz suchen
		for a in 24:
			var q := p.position + Vector3.FORWARD.rotated(Vector3.UP, a * TAU / 24) * 3
			var at := g.terrain.at(q.x, q.z)
			if g.check_place("stone_wall", at, 0.0, 0, p.position) == "":
				g.srv_build.rpc_id(1, "stone_wall", at, 0.0, 0)
				break
	check(await until(func(): return g.things.values().any(func(t): return t.type == "stone_wall"), 12), "sieht die gebaute Steinwand")
	var from := other.net_pos
	p.position = Vector3(2.6, 0.2, 0.5) if Cfg.player_name == "A" else Vector3(-2.6, 0.2, 0.5)
	check(await until(func(): return other.net_pos.distance_to(from) > 0.5 or other.net_pos.length() < 3, 6), "sieht den anderen laufen")
	# Welle: Gegner sehen und abschießen
	g.srv_ready.rpc_id(1)
	check(await until(func(): return g.phase == Game.WAVE, 10), "Welle beginnt")
	check(await until(func(): return g.aliens.size() > 0, 15), "sieht Gegner")
	p.on_got("p_rifle")
	var shots := 0
	var t0 := Time.get_ticks_msec()
	while g.phase == Game.WAVE and Time.get_ticks_msec() - t0 < 60000:
		for a in g.aliens.values():
			g.srv_fire.rpc_id(1, 3, p.position, PackedVector3Array([a.position]), [[a.id, 1, true]])
			shots += 1
			break
		await get_tree().create_timer(0.09, true, false, true).timeout
	check(g.phase == Game.WON, "Welle abgewehrt nach %d Schüssen, Abschüsse %d (Phase %s)" % [shots, g.roster[g.me].kills, Game.PHASE_NAME[g.phase]])
	var old := hash(g.terrain.pack().h)
	check(await until(func(): return g.phase == Game.LOBBY and hash(g.terrain.pack().h) != old, 40), "neue Runde auf neuer Karte")
	print("PRUEFSUMME2 ", hash(g.terrain.pack().h), " ", g.things.size(), " ", g.base)
	await until(func(): return false, 1.0)
	print("ERGEBNIS %s: %d Fehler" % [Cfg.player_name, fails])
	get_tree().quit(mini(fails, 1))
