extends Node
## Genuine Godot screenshots of the completed ship and its cabin.
var g:Game
var p:Player
var cam:Camera3D
var out:String

func shot(s:Thing, filename:String, from:Vector3, target:Vector3, fov:float)->void:
	cam.fov=fov
	cam.look_at_from_position(s.to_global(from),s.to_global(target))
	RenderingServer.render_loop_enabled=true
	for i in 4:await RenderingServer.frame_post_draw
	var im:=get_viewport().get_texture().get_image()
	assert(not im.is_empty() and im.save_png(out+"/"+filename+".png")==OK)
	print("Screenshot: ",filename)
	RenderingServer.render_loop_enabled=false

func _ready()->void:
	RenderingServer.render_loop_enabled=false
	var main:=get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.big):await get_tree().physics_frame
	g=main.game
	g.save_path=""
	p=g.players[1]
	p.frozen=true
	p.hide()
	var s:=g.big
	# Put the built ship in deep water, not on the beach.
	s.position+=s.basis.z*55.0
	s.position.y=Catalog.SHIP_Y
	s.net_pos=s.position
	g._board(1,s)
	p.deck=Vector3(0,4.4,-5.5)
	p.position=s.to_global(p.deck)
	p.net_pos=p.position
	g.clock=Catalog.DAY*.32
	var d:Dictionary=s.data.duplicate(true)
	d["anchor"]=true
	d["boxes"]=[]
	g._set_data(s.id,d)
	cam=Camera3D.new()
	cam.far=1600
	g.add_child(cam)
	cam.make_current()
	main.hud.root.hide()
	out=Net.args.get("out","/tmp/ship-preview")
	DirAccess.make_dir_recursive_absolute(out)
	for i in 40:await get_tree().physics_frame
	await shot(s,"Hijacked_Ship_Aussen",Vector3(22,9,-23),Vector3(0,7,0),53)
	await shot(s,"Hijacked_Ship_Hecklaternen",Vector3(3.8,11,-16.5),Vector3(0,9.5,-10.65),48)
	await shot(s,"Hijacked_Ship_Kajuete_Bauplaetze",Vector3(0,5.75,-4.45),Vector3(0,5.3,-7.4),93)
	var slots:Array=[]
	slots.resize(Crate.BRINE_SLOTS)
	d=s.data.duplicate(true)
	d["boxes"]=[[1,Crate.CABIN_BRINE[0],0.0,slots.duplicate(true),Crate.BRINE],[2,Crate.CABIN_BRINE[1],0.0,slots.duplicate(true),Crate.BRINE],[3,Crate.CABIN_STOVE,0.0,[["wood",8],["fish_raw",3],["fish_cooked",2]],Crate.STOVE,0.0]]
	g._set_data(s.id,d)
	# Refresh the data once to activate the stove's existing fire glow.
	g._set_data(s.id,s.data.duplicate(true))
	await shot(s,"Hijacked_Ship_Kajuete_Fertig",Vector3(0,5.75,-4.45),Vector3(0,5.3,-7.4),93)
	await shot(s,"Hijacked_Ship_Kajuetenofen",Vector3(-.2,5.8,-6.75),Vector3(0,5.6,-8.7),54)
	await shot(s,"Hijacked_Ship_Salzlakefaesser",Vector3(0,5.95,-7.6),Vector3(0,4.9,-5.4),85)
	get_tree().quit()
