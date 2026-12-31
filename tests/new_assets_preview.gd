extends Node
var out:String
var g:Game
var p:Player
var cam:Camera3D
func capture(name:String)->void:
	for i in 5:await RenderingServer.frame_post_draw
	var im:=get_viewport().get_texture().get_image()
	assert(not im.is_empty() and im.save_png(out+"/"+name+".png")==OK)
	print("Screenshot: ",name)
func aim(at:Vector3,target:Vector3,fov:float=65.0)->void:
	cam.fov=fov
	cam.position=at
	cam.look_at(target)
func visit(t:Terrain,offset:Vector3)->void:
	p.position=Vector3(t.mid.x,4,t.mid.y)+offset
	p.net_pos=p.position
	g._watch()
	for i in 2500:
		if t.state==Terrain.AWAKE and g.waiting.is_empty():break
		await get_tree().physics_frame
func animal(t:Terrain,kind:String,id:int,file:String,angle:float)->void:
	var at:=t.coast_at(angle,-13.0)
	if kind=="doberman":at=t.at(t.mid.x,t.mid.y+3.0)
	var b:=g._make_beast(id,kind,at)
	for other in g.crabs.values():
		if other!=b and other is Beast and other.kind==kind:
			other.hide()
	b.home=at
	b.wait=1000.0
	b.goal=at
	b.rotation.y=0.0
	aim(at+Vector3(2.5,1.3,3.8),at+Vector3.UP*.45,43.0)
	await capture(file)
	b.queue_free()
	g.crabs.erase(id)
func _ready()->void:
	RenderingServer.render_loop_enabled=false
	var main:=get_node("/root/Main")
	while not (main.game and main.game.ready_to_play):await get_tree().process_frame
	g=main.game
	g.save_path=""
	p=g.players[g.me]
	p.frozen=true
	p.hide()
	out=Net.args.get("out","/tmp/new-assets-preview")
	DirAccess.make_dir_recursive_absolute(out)
	var harbor:Terrain=g.isles.back()
	await visit(harbor,Vector3(0,0,8))
	for i in 1200:
		if not g.bar_counters.is_empty():break
		await get_tree().physics_frame
	assert(not g.bar_counters.is_empty())
	var center:=Vector3(harbor.mid.x,3.22,harbor.mid.y)
	g.clock=Catalog.DAY*.38
	cam=Camera3D.new()
	g.add_child(cam)
	cam.make_current()
	main.hud.root.hide()
	aim(center+Vector3(4.0,2.0,5.4),center+Vector3(-1,1.1,-5.7),75.0)
	RenderingServer.render_loop_enabled=true
	if Net.args.has("chairs"):
		aim(center+Vector3(-3.0,2.4,6.1),center+Vector3(-6,0.64,3.8),56.0)
		await capture("Pirates_Bar_Stuehle_Korrigiert")
		aim(center+Vector3(2.5,2.6,.65),center+Vector3(0,.61,-2.5),61.0)
		await capture("Pirates_Bar_Pokerstuehle_Korrigiert")
		get_tree().quit()
		return
	await capture("Pirates_Bar_Ingame")
	aim(center+Vector3(2.6,1.75,-1.7),center+Vector3(0,1.2,-5.6),69.0)
	await capture("Pirates_Bar_Tresen_Ingame")
	aim(center+Vector3(-3.3,1.7,5.1),center+Vector3(-6,0.65,3.8),60.0)
	await capture("Pirates_Bar_Moebel_Ingame")
	aim(center+Vector3(-7.9,2.25,4.0),center+Vector3(-10.2,2.10,3.0),55.0)
	await capture("Pirates_Bar_Wandleuchte_Ingame")
	RenderingServer.render_loop_enabled=false
	await visit(g.terrain,Vector3(0,0,0))
	RenderingServer.render_loop_enabled=true
	await animal(g.terrain,"goat",60001,"Ziege_Ingame",0.0)
	await animal(g.terrain,"komodo",60002,"Komodowaran_Ingame",1.3)
	var loc:=g.terrain.coast_at(2.6,-14.0)
	var figure:=Figure.build(Figure.clean({"model":"pirate_woman"}))
	g.add_child(figure)
	figure.position=loc
	aim(loc+Vector3(1.0,1.3,3.2),loc+Vector3.UP*.85,44.0)
	await capture("Anne_Blackwood_Ingame")
	figure.queue_free()
	var navy:Terrain
	for t in g.isles:
		if t.form.has("navy"):
			navy=t
			break
	assert(navy!=null)
	RenderingServer.render_loop_enabled=false
	await visit(navy,Vector3(27,0,0))
	RenderingServer.render_loop_enabled=true
	await animal(navy,"doberman",60003,"Marine_Wachhund_Ingame",0.0)
	print("Vorschauen gespeichert")
	get_tree().quit()
