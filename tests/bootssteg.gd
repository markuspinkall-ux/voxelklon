extends Node
func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.players.has(1)):
		await get_tree().physics_frame
	var g:Game=main.game
	g.save_path=""
	var p:Player=g.players[1]
	var start:=Vector3.INF
	var yaw:=0.0
	for i in 144:
		var angle:=i*TAU/144
		for distance in range(-4,5):
			var q:=g.terrain.coast_at(angle,distance*.25)
			q.y=Building.PIER_Y
			var turn:=PI/2-angle
			if Building._pier_check(g,q,turn,0)=="" and Building._pier_ground(g,q+Vector3(0,0,3).rotated(Vector3.UP,turn),turn,false)=="" and Building._pier_ground(g,q+Vector3(0,0,6).rotated(Vector3.UP,turn),turn,false)=="":
				start=q
				yaw=turn
				break
		if start.is_finite(): break
	assert(start.is_finite(),"No suitable shore")
	p.position=start+Vector3.UP*.5
	p.net_pos=p.position
	p.frozen=true
	g.stats[1].inv.add("wood",24)
	var wood:int=g.stats[1].inv.count("wood")
	assert(Building._pier_check(g,start,yaw,0)=="")
	g.srv_place("h_pier",start,yaw,0,0)
	var docks:=g.things.values().filter(func(t):return t.type=="h_pier")
	assert(docks.size()==1)
	assert(g.stats[1].inv.count("wood")==wood-6)
	var id:int=docks[0].id
	var next:=start+Vector3(0,0,3).rotated(Vector3.UP,yaw)
	# If the chosen direction points landward, another free side still snaps.
	assert(Building._pier_check(g,next,yaw,id)=="")
	g.srv_place("h_pier",next,yaw,id,0)
	assert(g.things.values().filter(func(t):return t.type=="h_pier").size()==2)
	assert(g.stats[1].inv.count("wood")==wood-12)
	assert(Building._pier_check(g,next,yaw,id)!="")
	assert(Building._pier_check(g,next+Vector3.UP,yaw,id)!="")
	assert(Building._pier_check(g,next+Vector3(10,0,0),yaw,id)!="")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var hit:=g.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(next+Vector3.UP,next-Vector3.UP,Catalog.L_STRUCT))
	assert(not hit.is_empty() and hit.collider.type=="h_pier")
	var model:=Thing.make_model("h_pier")
	assert(model.find_children("*","MeshInstance3D",true,false).size()>=2)
	model.free()
	print("Bootssteg: Ufer, Raster, Server-RPC, Holzkosten, Kollision und Duplikatschutz OK")
	get_tree().quit()
