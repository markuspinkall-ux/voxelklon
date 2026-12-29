extends "res://tests/schatz.gd"
## Die Flagge nehmen und anderswo aufstellen, mit Maus und Tastatur: Boden, Hausboden, verbotene Stellen, Abbrechen, Neustart.
## xvfb-run godot --path . --rendering-method gl_compatibility --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/versetzen.gd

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
	await _move()
	print("ERGEBNIS: %d Fehler" % fails)
	get_tree().quit(mini(fails, 1))

## Stellt sich vor den Mast und schaut ihn an
func face_mast() -> void:
	var f := g.my_flag()
	for k in 16:
		var d := Vector2.from_angle(k * TAU / 16) * 2.4
		p.position = g.at(f.position.x + d.x, f.position.z + d.y) + Vector3.UP * 0.15
		await frames(12)
		await aim(Vector3(f.position.x, p.cam.global_position.y - 0.1, f.position.z))
		await frames(3)
		if hud.prompt.text == "E  Flagge versetzen":
			return

func _move() -> void:
	mine().flag = {"ground": 8, "sign": 4, "ink": 5, "named": true, "paint": PackedByteArray()}
	pack({})
	await go_to(g.camp)
	g._hoist()
	var at := Vector3.ZERO
	for i in 400:
		at = g.home.coast_at(i * 0.7, -14.0 - i % 5 * 2.0)
		if at.y > 1.5 and g.home.slope(at.x, at.z, 5.0) < 1.2 and not g.home.at_mouth(at.x, at.z, 6.0) and at.distance_to(g.camp) > 15.0:
			break
	for t in g.things.values():
		if t.def.kind in ["node", "deco", "pickup"] and t.position.distance_to(at) < 14.0:
			g.cl_gone(t.id, false)
	var o := at + Vector3.UP * 0.5
	g._spawn("h_floor", o, 0.0, 0, 1.0, null, 1)
	g._spawn("h_wall", o + Vector3(1.5, 0.1, 0), PI / 2, 0, 1.0, null, 1)
	await frames(70)
	var f := g.my_flag()
	check(f.position.distance_to(at) < 12.0 and not f.placed, "Sie weht neben dem Haus")
	await face_mast()
	check(hud.prompt.text == "E  Flagge versetzen", "Am Mast steht: %s" % hud.prompt.text)
	var was := f.position
	await key(KEY_E)
	await frames(4)
	check(p.lifting and not f.visible and p.ghost is Flag, "E nimmt sie in die Hand")
	await mouse(MOUSE_BUTTON_RIGHT)
	await frames(70)
	check(not p.lifting and f.visible and p.ghost == null and f.position == was, "Rechtsklick lässt sie stehen")
	# auf den Boden, gedreht
	hud.show_flag(true)
	await frames(4)
	check(not hud.flag.move.disabled, "Auch das Gestalten bietet das Versetzen an")
	await click(hud.flag.move)
	await frames(6)
	check(p.lifting and not hud.flag.visible, "Von dort geht es sofort los")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var side := (at - Vector3(g.home.mid.x, 0, g.home.mid.y)).normalized().cross(Vector3.UP) * 6.0
	await go(at, side)
	await aim(g.at(p.position.x + side.normalized().x * 3.0, p.position.z + side.normalized().z * 3.0))
	await frames(4)
	var yaw: float = p.spot.yaw
	await key(KEY_R)
	await frames(4)
	check(absf(angle_difference(yaw, p.spot.yaw)) > 0.7 and p.spot.why == "" and "hier aufstellen" in hud.prompt.text, "R dreht sie, der Platz ist frei: %s" % hud.prompt.text)
	var want: Vector3 = p.spot.pos
	await mouse(MOUSE_BUTTON_LEFT)
	await frames(70)
	check(not p.lifting and f.visible and g.my_flag().position.distance_to(want) < 0.1 and absf(angle_difference(g.my_flag().rotation.y, yaw + PI / 4)) < 0.02, "Klick stellt sie dort auf")
	g._spawn("h_floor", o + Vector3(0, 0, 3), 0.0, 0, 1.0, null, 1)
	await frames(70)
	check(g.my_flag().position.distance_to(want) < 0.1, "Sie bleibt, auch wenn weitergebaut wird")
	# verbotene Stellen
	var crew := g.crew_of(1)
	for bad in [[g.home.coast_at(1.0, 6.0), 0, "im Meer"], [want + Vector3.UP * 3.0, 0, "in der Luft"], [want, 999999, "auf nichts"], [g.isles[1].at(g.isles[1].mid.x, g.isles[1].mid.y), 0, "auf fremdem Land"]]:
		check(g.check_post(crew, bad[0], bad[1], bad[0]) != "", "Nicht %s: %s" % [bad[2], g.check_post(crew, bad[0], bad[1], bad[0])])
	g.srv_post(want + Vector3(30, 0, 0), 0.0, 0)
	g.srv_post(Vector3(NAN, 0, 0), 0.0, 0)
	check(mine().posts[0].at.distance_to(want) < 0.1, "Der Server lehnt ab, was zu weit weg oder Unsinn ist")
	# auf den Hausboden und, wenn er weg ist, auf die Erde darunter
	p.lift_flag(true)
	await go(o, Vector3(-3.4, 0, 0))
	await aim(o + Vector3(0, 0.1, 0))
	await frames(4)
	check(p.spot.on != 0 and p.spot.why == "", "Der Hausboden trägt sie: %s" % p.spot.why)
	await mouse(MOUSE_BUTTON_LEFT)
	await frames(70)
	check(g.my_flag().position.y > g.height(o.x, o.z) + 0.3, "Sie steht auf dem Hausboden")
	var stood := g.my_flag().position
	g.save_path = "user://test_versetzen.dat"
	g.save()
	g._clear()
	await frames(3)
	check(g._load(), "Spielstand geladen")
	for i in 200:
		await frames(5)
		if g.waiting.is_empty() and g.flags.has(0) and g.things.has(mine().posts[0].on):
			break
	await frames(70)
	check(g.flags[0].position.distance_to(stood) < 0.01 and g.flags[0].placed, "Nach dem Neustart steht sie genau dort")
	DirAccess.remove_absolute(g.save_path)
	g.save_path = ""
	g.cl_gone(mine().posts[0].on, false)
	await frames(70)
	check(absf(g.flags[0].position.y - g.height(stood.x, stood.z)) < 0.01, "Ohne Hausboden steht sie auf der Erde")
