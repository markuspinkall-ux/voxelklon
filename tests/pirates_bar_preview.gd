extends Node
var g:Game
var camera:Camera3D
var out:String

func _ready()->void:
	RenderingServer.render_loop_enabled=false
	var main:=get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.players.has(1)):
		await get_tree().physics_frame
	g=main.game
	g.save_path=""
	g.clock=290
	g.battle.calm=1e9
	var t:Terrain=g.isles.back()
	var p:Player=g.players[1]
	p.frozen=true
	p.position=Vector3(t.mid.x,4,t.mid.y+18)
	p.net_pos=p.position
	g._watch()
	for i in 1200:
		if t.state==Terrain.AWAKE and t.decorated:break
		await get_tree().physics_frame
	assert(t.state==Terrain.AWAKE)
	main.hud.visible=false
	camera=Camera3D.new()
	camera.fov=65
	camera.far=1500
	g.add_child(camera)
	camera.make_current()
	out=Net.args.get("out","/tmp/pirates")
	DirAccess.make_dir_recursive_absolute(out)
	var center:=Vector3(t.mid.x,3.12,t.mid.y)
	camera.look_at_from_position(center+Vector3(20,9,27),center+Vector3(0,3,1))
	await capture("Pirates_Bar_Aussen_Ingame")
	camera.fov=80
	camera.look_at_from_position(center+Vector3(8.3,2.5,6.9),center+Vector3(-1.5,.95,-3.5))
	await capture("Pirates_Bar_Innen_Ingame")
	camera.fov=64
	camera.look_at_from_position(center+Vector3(80,67,86),center+Vector3(0,0,3))
	await capture("Pirates_Bar_Hafen_Ingame")
	get_tree().quit()

func capture(name_:String)->void:
	RenderingServer.render_loop_enabled=true
	for i in 10:
		await get_tree().process_frame
	assert(get_viewport().get_texture().get_image().save_png(out+"/"+name_+".png")==OK)
	print("Screenshot: ",name_)
	RenderingServer.render_loop_enabled=false
