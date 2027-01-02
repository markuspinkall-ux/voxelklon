extends Node
## A visual client regression: water stays unchanged; the painted sky retains its cycle, material
## shading applies to both loaded and newly created assets, and the HUD fits.
func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.players.has(1)):
		await get_tree().physics_frame
	var g: Game = main.game
	g.save_path = ""
	var h: Hud = main.hud
	var p: Player = g.players[1]
	assert(g.sea.mat_.shader.code == Sea.SEA.replace("NDC_DEPTH","raw * 2.0 - 1.0" if RenderingServer.get_current_rendering_method() == "gl_compatibility" else "raw"))
	assert(g.env.sky.shader.code == DayNight.SKY)
	assert("cloud_density" in g.env.sky.shader.code and not "sampler2D photo" in g.env.sky.shader.code)
	g.env._apply(1.0)
	assert(is_equal_approx(float(g.env.sky.get_shader_parameter("dark")), 1.0))
	g.env._apply(0.0)
	assert(is_zero_approx(float(g.env.sky.get_shader_parameter("dark"))))
	assert("diffuse_toon" in Terrain.ground_mat.shader.code)
	assert("diffuse_toon" in ShipLook.plain().shader.code)
	assert("diffuse_toon" in CelLook.shader_code(Terrain.LEAVES))
	assert(CelLook.shader_code(CelLook.shader_code(Terrain.GRASS)) == CelLook.shader_code(Terrain.GRASS))
	var model := MeshInstance3D.new()
	model.mesh = BoxMesh.new()
	var solid := StandardMaterial3D.new()
	model.material_override = solid
	g.add_child(model)
	var water := MeshInstance3D.new()
	water.mesh = BoxMesh.new()
	var original := StandardMaterial3D.new()
	water.material_override = original
	water.set_meta("cel_keep",true)
	g.add_child(water)
	for i in 3: await get_tree().process_frame
	assert(solid.diffuse_mode == BaseMaterial3D.DIFFUSE_TOON)
	assert(original.diffuse_mode != BaseMaterial3D.DIFFUSE_TOON)
	model.queue_free()
	water.queue_free()
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	CelLook.material(glass)
	assert(glass.diffuse_mode != BaseMaterial3D.DIFFUSE_TOON)
	# Vitals are authoritative on the server, including solo games.
	# Feed the real state replication path instead of writing client-only fields
	# that are overwritten by the next snapshot.
	g.stats[1].hp = 75.0
	g.stats[1].hunger = 60.0
	g.stats[1].thirst = 40.0
	g.stats[1].air = 50.0
	g._send_state()
	for i in 3: await get_tree().process_frame
	assert(absf(h.bars.hp.value - 75.0) < 2.0)
	assert(absf(h.bars.hunger.value - 60.0) < 2.0)
	assert(absf(h.bars.thirst.value - 40.0) < 2.0)
	assert(h.bars.air.get_parent().visible)
	# The narrow fill must stay inside the decorative wooden track at any value.
	for key in ["hp", "hunger", "thirst"]:
		var fill: ProgressBar = h.bars[key]
		assert(fill.position.is_equal_approx(Vector2(59,24)))
		assert(fill.size.is_equal_approx(Vector2(117,10)), "%s: %s" % [key, fill.size])
		assert(not fill.show_percentage)

	# Exercise the real chat-button signal using a local roster (no network send).
	var was_online := Net.online
	Net.online = true
	h.chat_hint.pressed.emit()
	assert(h.chat_panel.visible)
	h.chat_hint.pressed.emit()
	assert(not h.chat_panel.visible)
	Net.online = was_online
	h.set_process(false)
	h.chat_hint.show()
	h.radar.show()
	h.bars.air.get_parent().show()
	h.root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	for extent in [Vector2(1280,720),Vector2(1920,1080),Vector2(1024,576)]:
		h.root.size = extent
		for i in 6: await get_tree().process_frame
		var vp := Rect2(Vector2.ZERO,extent)
		var panels := [h.status_panel,h.bar_box,h.gear_panel,h.radar,h.gold_panel]
		for i in panels.size():
			var a: Rect2=panels[i].get_global_rect()
			assert(vp.encloses(a), "outside screen: %s %s" % [panels[i].name,a])
			for j in range(i+1,panels.size()):
				if panels[i] == h.bar_box and panels[j] == h.gear_panel:
					continue # only the decorative margins intentionally meet
				assert(not a.intersects(panels[j].get_global_rect()),"overlap: %s %s" % [panels[i].name,panels[j].name])
		var quick := h.bar_box.get_global_rect()
		var gear := h.gear_panel.get_global_rect()
		assert(gear.position.y < quick.position.y)
		assert(absf(gear.get_center().x - quick.get_center().x) < 0.1)
		assert(absf(gear.end.y - quick.position.y - 8.0 * minf(h.bar_box.scale.y,h.gear_panel.scale.y)) < 0.1)
		for cell in h.hot:
			assert(not gear.intersects(cell.get_global_rect()), "Docking must not cover an item")
		assert(not h.top.get_global_rect().intersects(h.gold_panel.get_global_rect()))
		assert(not h.top.get_global_rect().intersects(h.goal.get_global_rect()), str(h.top.get_global_rect())+" "+str(h.goal.get_global_rect()))
		assert(not h.bar_box.get_global_rect().intersects(h.active_gear.get_global_rect()))
		assert(not h.gear_panel.get_global_rect().intersects(h.active_gear.get_global_rect()))
	print("Cel-HUD: Wasser unverändert, gemalter Himmel mit Tag/Nacht, Toon-Materialien, Status, Chat und Layout OK")
	get_tree().quit()
