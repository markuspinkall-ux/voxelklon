extends "res://tests/seebilder.gd"
## Bilder und Film aus der Seemonster-Zone.
## xvfb-run godot --path . --resolution 1280x720 --rendering-method gl_compatibility --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/seemonsterbilder.gd --view=kampf --out=/tmp/monster
## view: linie, frage, karte, kampf, schlag, griff, nah, luke, fern

var z: Dictionary
var k: Giant
var out: String

func _ready() -> void:
	await get_tree().create_timer(0.5).timeout
	g = get_node("/root/Main").game
	p = g.players[1]
	g.save_path = ""
	s = g.big
	g.battle.calm = 1e9
	z = g.zones.list[0]
	out = Net.args.get("out", "/tmp/monster")
	DirAccess.make_dir_recursive_absolute(out)
	RenderingServer.render_loop_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	g._board(1, s)
	var d: Dictionary = s.data.duplicate(true)
	d.merge({"guns": {0: true, 1: true, 2: true, 3: true, 4: true, 5: true}, "store": [["ball", 32], ["ball", 28], ["wood", 60]]}, true)
	g._set_data(s.id, d)
	g.clock = float(Net.args.get("uhr", "130"))
	p.deck = ShipDeck.HELM
	await frames(30)
	g.srv_helm(true)
	await frames(5)
	if Net.args.has("film"):
		await film(Net.args.film)
		get_tree().quit()
		return
	for v in Net.args.get("view", "kampf").split(","):
		if v in ["linie", "frage", "karte"]:
			g.cl_halt(s.id, Vector3(z.mid.x + z.r + (24 if v != "linie" else 60), Catalog.SHIP_Y, z.mid.y), -PI / 2 + 0.25)
			await frames(20)
			p.rotation.y = s.rotation.y + PI
			p.pitch = -0.05
			get_node("/root/Main").hud.map.visible = v == "karte"
			await frames(20)
			await shot(v)
			continue
		await fight()
		if v in ["schlag", "griff"]:
			for i in (1 if v == "schlag" else 3):
				k._act(k._nearest(s)[i], Giant.SLAM if v == "schlag" else Giant.GRIP, 4.2 if v == "schlag" else i, 0.0 if v == "schlag" else Giant.HOLD)
			await frames(int(float(Net.args.get("sekunde", "2.6" if v == "schlag" else "7")) * 60))
		await view(Net.args.get("blick", "seite"))
		await shot(v)
		print(v, " ", k.net_pos.distance_to(s.net_pos), " Bones ", k.skel.get_bone_count(), " heads ", k.heads)
	get_tree().quit()

func fight() -> void:
	if k:
		k.acts.clear()
		return
	g.zones.state[0] = {"crew": s.crew, "free": 0.0, "won": false}
	g.cl_halt(s.id, Vector3(z.mid.x + 30, Catalog.SHIP_Y, z.mid.y), 0.3)
	g.zones.cl_beast(0, true)
	k = g.zones.beasts[0]
	k.mode_t = 15.0
	await frames(400)
	k.wait = 1e9
	await frames(60)

func view(v: String) -> void:
	var to: Vector3 = k.global_position
	match v:
		"steuer":
			own_cam()
			p.rotation.y = atan2(p.global_position.x - to.x, p.global_position.z - to.z)
			p.pitch = 0.12
			await frames(3)
		"seite":
			free_cam(s.global_position + Vector3(-k.side * 26, 16, 34).rotated(Vector3.UP, s.rotation.y), (s.global_position + to) / 2 + Vector3.UP * 8)
		"fern":
			free_cam(s.global_position + Vector3(-10, 22, 95).rotated(Vector3.UP, s.rotation.y), (s.global_position + to) / 2 + Vector3.UP * 8)
		"gesicht":
			free_cam(to + Vector3(9, 9, 24).rotated(Vector3.UP, k.rotation.y), to + Vector3.UP * 9)
		"hinten":
			free_cam(to + Vector3(-30, 20, -40).rotated(Vector3.UP, k.rotation.y), to + Vector3.UP * 9)

func shot(v: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [out, v, Net.args.get("blick", "")], 0.92)
	print("Bild ", v, ", Dreiecke ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	RenderingServer.render_loop_enabled = false

## Eine Szene als Bilderfolge, 15 je Sekunde: --film=frage, auftauchen, breitseite, schlag, griff oder ende
func film(name_: String) -> void:
	var secs: float = {"frage": 4.6, "auftauchen": 5.5, "breitseite": 4.4, "schlag": 5.2, "griff": 6.0, "ende": 6.0}[name_]
	var main := get_node("/root/Main")
	main.hud.prompt.modulate.a = 0.0
	if name_ == "frage":
		p.deck = ShipDeck.HELM
		await frames(20)
		g.srv_helm(true)
		g.cl_halt(s.id, Vector3(z.mid.x + z.r + 37, Catalog.SHIP_Y, z.mid.y), -PI / 2 + 0.1)
		p.way = 7.0
		p.sail = 0.7
		p.bot_wish = Vector3(0, 0, -1)
		p.rotation.y = s.rotation.y + PI
		p.pitch = -0.06
	else:
		await fight()
		if name_ == "auftauchen":
			k._set_mode(Giant.LURK)
			k.mode_t = 14.0
			k._emerge(s)
			k.mode_t = 0.0
		elif name_ == "ende":
			k.hp = 1
		elif name_ in ["schlag", "breitseite"]:
			k.hp = 17
		elif name_ == "griff":
			k.hp = 11
	for i in int(secs * 15):
		var t := i / 15.0
		var side := k.side if k else 1.0
		var at: Vector3 = k.net_pos if k else Vector3.ZERO
		match name_:
			"frage":
				p.rotation.y = s.rotation.y + PI
				if i == 48:
					g.zones.answer(true)
			"auftauchen":
				look_from(ShipDeck.HELM, at + Vector3.UP * lerpf(3.0, 13.0, smoothstep(0.5, 4.0, t)))
			"breitseite":
				if i in [6, 42]:
					g.battle.loading.clear()
					p.deck = ShipDeck.HELM
					for n in ShipDeck.GUNS.size():
						if signf(ShipDeck.GUNS[n].x) == side:
							var a := g.battle._aim(s, n)
							g.battle._fire(s, n, a.x, a.y + 0.06)
				look_from(ShipDeck.HELM, at + Vector3.UP * 9.0)
			"schlag":
				if i == 2:
					k._act(k._nearest(s)[0], Giant.SLAM, 3.6, 0.0)
				var deck := smoothstep(0.6, 2.4, t) * (1.0 - smoothstep(2.9, 3.3, t))
				look_from(ShipDeck.HELM, (s.to_global(Vector3(side * 3.0, 6.0, 3.6))).lerp(at + Vector3.UP * 20.0, 0.25 + 0.5 * deck))
			"griff":
				if i == 2:
					for n in 3:
						k._act(k._nearest(s)[n], Giant.GRIP, n, Giant.HOLD)
				free_cam(s.global_position * Vector3(1, 0, 1) + Vector3(-side * 24, 15, 34).rotated(Vector3.UP, s.rotation.y + t * 0.05), (s.global_position * Vector3(1, 0, 1) + at) / 2 + Vector3.UP * 7)
				main.hud.visible = true
			"ende":
				if i == 8:
					k.wound(at + Vector3.UP * 12, s.id)
				free_cam(s.global_position * Vector3(1, 0, 1) + Vector3(-side * 22, 13, 30).rotated(Vector3.UP, s.rotation.y + t * 0.04), (s.global_position * Vector3(1, 0, 1) + at) / 2 + Vector3.UP * 7)
				main.hud.visible = true
		RenderingServer.render_loop_enabled = true
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		RenderingServer.render_loop_enabled = false
		await frames(3)   # vier Schritte je Bild
		get_viewport().get_texture().get_image().save_jpg("%s/%s_%04d.jpg" % [out, name_, i], 0.9)

func look_from(at: Vector3, to: Vector3) -> void:
	p.deck = at
	if get_viewport().get_camera_3d() != p.cam:
		own_cam()
	var d := to - p.cam.global_position
	p.rotation.y = lerp_angle(p.rotation.y, atan2(-d.x, -d.z), 0.45)
	p.pitch = lerpf(p.pitch, atan2(d.y, Vector2(d.x, d.z).length()), 0.45)
