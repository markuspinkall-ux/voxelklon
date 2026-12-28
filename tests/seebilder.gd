extends "res://tests/bilder.gd"
## Bilder und Film vom Seegang. Mit --film=<Name> entstehen fortlaufende Bilder für ffmpeg statt eines einzelnen.
## xvfb-run godot --path . --resolution 1280x720 --rendering-method gl_compatibility --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/seebilder.gd --wetter=0 --view=steuer --sekunde=0.4 --out=/tmp/see

var s: Thing

func _ready() -> void:
	await get_tree().create_timer(0.5).timeout
	g = get_node("/root/Main").game
	p = g.players[1]
	g.save_path = ""
	s = g.big
	g.battle.calm = 1e9
	var out: String = Net.args.get("out", "/tmp/see")
	DirAccess.make_dir_recursive_absolute(out)
	RenderingServer.render_loop_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	g._board(1, s)
	await frames(5)
	s.data["water"] = float(Net.args.get("wasser", "0"))
	g.clock = float(Net.args.get("uhr", "130"))
	var at := Vector3(0, Catalog.SHIP_Y, 0)
	for r in range(150, 1500, 10):
		at = Vector3(cos(0.4) * r, Catalog.SHIP_Y, sin(0.4) * r)
		if Waves.open(at.x, at.z) == 1.0 and Waves.open(at.x + 120, at.z) == 1.0 and Waves.open(at.x, at.z + 120) == 1.0:
			break
	# Kurs schräg zur See, die Brecher kommen dann von vorn seitlich
	g.cl_halt(s.id, at, PI / 2 - Waves.heading + PI - float(Net.args.get("kurs", "0.9")))
	s.net_speed = float(Net.args.get("fahrt", "0"))
	await frames(10)
	var second := float(Net.args.get("sekunde", "0.5"))
	var film := int(Net.args.get("film", "0"))   # Anzahl der Bilder, je zwei Schritte eins
	for v in Net.args.get("view", "steuer").split(","):
		place(v)
		await frames(60)
		var b := {}
		var t := g.clock + 3.0   # die Uhr kurz vor den nächsten Brecher stellen
		while true:
			t += 0.05
			Waves.clock = t
			b = Waves.breaker(s.id, s.position)
			if not b.is_empty() and b.since > second and b.since < second + 0.1:
				break
		g.clock = t - 2.5
		for i in 150:
			await get_tree().process_frame
			place(v)
		for i in maxi(film, 1):
			RenderingServer.render_loop_enabled = true
			place(v)
			await get_tree().process_frame
			if film == 0:
				for k in 3:
					await get_tree().process_frame
			await RenderingServer.frame_post_draw
			RenderingServer.render_loop_enabled = false
			if film:
				await get_tree().process_frame   # zwei Schritte je Bild ergeben 30 Bilder je Sekunde
			if film and i % 30 == 0:
				print("Bild Film ", i, " Uhr ", g.clock)
			var img := get_viewport().get_texture().get_image()
			img.save_jpg("%s/%s%s.jpg" % [out, v, "_%04d" % i if film else ""], 0.92)
		print("Bild ", v, " ", Waves.breaker(s.id, s.position), ", Dreiecke ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit()

## Standorte an Bord. Blick im Schiff gemessen: 0 zum Bug
func place(v: String) -> void:
	var spots := {"steuer": [ShipDeck.HELM, 0.12, -0.12], "deck": [Vector3(1.6, ShipDeck.MAIN, -2.6), 0.0, -0.1], "laderaum": [Vector3(0.9, ShipDeck.HOLD, 4.2), PI, -0.05], "luke": [Vector3(1.3, ShipDeck.HOLD, 0.5), -PI / 2, 0.0], "ausguck": [ShipDeck.NEST, 0.2, -0.45], "koje": [Vector3(0, 4.5, -6.0), PI, 0.0], "treppe": [Vector3(0, ShipDeck.HOLD, 5.6), PI, 0.35]}
	if spots.has(v):
		p.deck = spots[v][0]
		p.rotation.y = s.rotation.y + PI + spots[v][1]
		p.pitch = spots[v][2]
		p.cam.make_current()
	elif v == "luv":   # von der Seite, von der die See kommt
		var q := s.global_position + Vector3(17, 0, 15).rotated(Vector3.UP, s.rotation.y)
		q.y = g.water(q) + 4.5
		free_cam(q, s.global_position * Vector3(1, 0, 1) + Vector3.UP * 3.0)
	elif v == "aussen" or v == "weit":
		var q := s.global_position + Vector3(-15 if v == "aussen" else -34, 0, 21 if v == "aussen" else 40).rotated(Vector3.UP, s.rotation.y)
		q.y = g.water(q) + (4.0 if v == "aussen" else 6.0)
		free_cam(q, s.global_position * Vector3(1, 0, 1) + Vector3.UP * 4.0)
