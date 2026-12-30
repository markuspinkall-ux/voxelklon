extends "res://tests/ofen.gd"
## Wer auf einer fremden Insel stirbt, wacht zu Hause auf, und das Schiff bleibt samt Ladung liegen, wo es war.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/schiff_bleibt.gd

const LOAD := [["wood", 40], null, ["ball", 7]]

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.big):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	p.frozen = true
	g.save_path = ""
	await wait(0.3)
	await _row_there()
	for how in [[false, false, 0], [true, false, 0], [false, true, 0], [true, true, 3]]:
		await _case(how[0], how[1], how[2])
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))

## Mit dem Fischerboot von zu Hause zum Schiff vor der Nachbarinsel, und nicht weiter
func _row_there() -> void:
	var s := g.ship()
	var t: Terrain = g.isles[1]
	for o in g.isles.slice(2,Isles.COUNT+1):
		if o.mid.length() < t.mid.length():
			t = o
	var way := Vector3(t.mid.x, 0, t.mid.y).normalized()
	var from := g.terrain.coast_at(g.terrain.angle_of(way * 50.0), 16.0)
	from.y = Catalog.BOAT_Y
	var b: Thing = g.things[g._spawn("boat", from, 0.0, 0, 1.0, [], 1)]
	put(from)
	g.srv_use(b.id, 8)
	check(g.boat_of(1) == b, "Im Fischerboot")
	p.set_physics_process(true)
	b.rotation.y = atan2(-way.x, -way.z)
	p.bot_wish = Vector3(0, 0, -1)
	await wait(35.0)
	check(g.terrain.from_mid(b.position) < Catalog.BOAT_LIMIT + 1.0, "Liegt das Schiff zu Hause, bleibt das Boot an der Küste (%d m)" % g.terrain.from_mid(b.position))
	var side := Vector3(t.mid.x, Catalog.SHIP_Y, t.mid.y) - way * 100.0
	g._all("cl_halt", [s.id, side, 0.7])
	var secs := 0
	while secs < 500 and b.position.distance_to(s.position) > 14.0:
		var d := s.position - b.position
		var off := angle_difference(b.rotation.y, atan2(-d.x, -d.z))
		p.bot_wish = Vector3(-clampf(off * 3.0, -1.0, 1.0), 0, -1.0)
		await wait(1.0)
		secs += 1
	p.bot_wish = Vector3.ZERO
	check(b.position.distance_to(s.position) <= 14.0, "Mit dem Boot in %d s zum Schiff gerudert, %d m weit" % [secs, from.distance_to(s.position)])
	await until(func(): return t.state == Terrain.AWAKE and g.waiting.is_empty(), 20)
	g.srv_leave()
	put(s.position + Vector3(4.5, 0.5, 0).rotated(Vector3.UP, 0.7))
	g.srv_use(s.id, 8)
	check(g.aboard(1), "Umgestiegen")
	g._leave_ship(1)

func _case(anchor: bool, bed: bool, leaks: int) -> void:
	var what := "%s, %s, %d Lecks" % ["Anker unten" if anchor else "ohne Anker", "mit Hängematte" if bed else "ohne Hängematte", leaks]
	var t: Terrain = g.isles[1 + leaks]
	var home := g.terrain.coast_at(2.0, -12.0)
	var s := g.ship()
	g.stats[1].bed = g._spawn("hammock", home + Vector3(0, Catalog.HANG_H, 0), 0.0, 0, 1.0, {"walls": [], "len": 3.0}, 1) if bed else 0
	put(s.position + Vector3(3, 1, 0))
	g._board(1, s)
	var holes := []
	for i in leaks:
		holes.append(Vector3(2.0, 1.0, i))
	g.battle._change(s, {"anchor": anchor, "guns": {0: true, 3: true}, "store": LOAD.duplicate(true), "leaks": holes, "water": 0.4 if leaks > 0 else 0.0})
	# Vor die fremde Insel gelegt, wie nach einer Fahrt
	var way := -t.mid.normalized()
	var berth := Vector3(t.mid.x + way.x * 95.0, Catalog.SHIP_Y, t.mid.y + way.y * 95.0)
	g._all("cl_halt", [s.id, berth, 0.7])
	p.net_pos = berth
	await until(func(): return t.state == Terrain.AWAKE and g.waiting.is_empty(), 25)
	g.srv_ashore()
	check(not g.aboard(1), "%s: von Bord bei „%s“" % [what, t.form.name])
	put(t.coast_at(0.5, -4.0) + Vector3.UP * 0.2)
	await wait(0.5)
	var id := s.id
	g.hurt_player(1, 999.0, p.position)
	await wait(9.0)
	check(g.stats[1].alive and g.terrain.from_mid(p.net_pos) < 130.0, "zu Hause aufgewacht")
	await until(func(): return t.state == Terrain.ASLEEP, 10)
	await wait(150.0 if leaks > 0 else 5.0)
	_same(id, berth, what)
	# Neustart
	g.save_path = "user://test_bleibt.dat"
	var pid: String = g.stats[1].pid
	g.save()
	g._clear()
	var ok := g._load()
	g.stats.clear()
	g.roster.clear()
	g._add_player(1, "Spieler", pid)
	g.save_path = ""
	p = g.players[1]
	p.frozen = true
	t = g.isles[1 + leaks]
	await wait(1.0)
	check(ok, "neu geladen")
	_same(id, berth, what + ", nach dem Neustart")
	DirAccess.remove_absolute("user://test_bleibt.dat")
	# Und beim Wiederkommen steht es da und nimmt einen mit
	put(berth + Vector3(4.5, 0.5, 0).rotated(Vector3.UP, 0.7))
	await until(func(): return t.state == Terrain.AWAKE and g.waiting.is_empty(), 25)
	g.srv_use(id, 8)
	check(g.aboard(1), "wieder an Bord")
	g._leave_ship(1)

func _same(id: int, berth: Vector3, what: String) -> void:
	var s: Thing = g.things.get(id)
	check(s != null and g.ship() == s and s.position.distance_to(berth) < 0.5, "%s: das Schiff liegt noch dort" % what)
	if s:
		check(s.data.guns.size() == 2 and s.data.store[0] == ["wood", 40] and s.data.store[2] == ["ball", 7] and not s.data.has("sinking"), "Kanonen und Ladung sind da")
