extends Node
## Genuine Godot viewport capture, using only existing game world geometry.
func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.players.has(1)):
		await get_tree().physics_frame
	var g: Game = main.game
	g.save_path = ""
	var p: Player = g.players[1]
	p.frozen = true
	p.hide()
	var home: Terrain = g.home
	g.clock = Catalog.DAY * 0.32
	Net.args["wetter"] = "0"
	var cam := Camera3D.new()
	cam.far = 1500.0
	cam.fov = 70.0
	g.add_child(cam)
	cam.make_current()
	var hud: Hud = main.hud
	var inv: Inv = g.stats[1].inv
	for i in Inv.GEAR_COUNT:
		inv.slots[Inv.EQUIP+i] = [["saber",1],["pistol",1],["pick",1],["shovel",1]][i]
	for i in 9:
		inv.slots[i] = [["wood",12],["stone",8],["rope",6],["coconut",3],["crab_cooked",5],["fish_cooked",2],["leaf",18],["ball",6],["map",1]][i]
	inv.gold = 128
	g._send_inv(1)
	p.select_shortcut(0)
	p.hp = 86
	p.hunger = 65
	p.thirst = 74
	for i in 4:
		await get_tree().process_frame
	# Show existing multiplayer/chat and unlocked map controls in this offline screenshot.
	# Do not change live-network state or savegame.
	hud.set_process(false)
	hud.chat_hint.show()
	hud.radar.show()
	hud._fit_hud()
	var out: String = Net.args.get("out", "/tmp/island-preview")
	DirAccess.make_dir_recursive_absolute(out)
	for entry in [[0.8, 28.0, 7.0, "Insel_HUD_Kueste"], [2.4, -2.0, 2.4, "Insel_HUD_Strand"], [0.8, 50.0, 40.0, "Insel_HUD_Uebersicht"]]:
		var a: float = entry[0]
		var at: Vector3 = home.coast_at(a, entry[1])
		at.y = maxf(at.y, Terrain.WATER) + entry[2]
		var goal := Vector3(home.mid.x, 3.5, home.mid.y)
		p.position = home.coast_at(a, -2.0) + Vector3.UP
		p.net_pos = p.position
		cam.look_at_from_position(at, goal)
		for i in 20:
			await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		assert(not im.is_empty() and im.save_png(out + "/" + entry[3] + ".png") == OK)
		print("Ingame screenshot: ", entry[3])
	get_tree().quit()
