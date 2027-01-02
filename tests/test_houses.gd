extends "res://tests/kiste.gd"

func _ready()->void:
	var main:=get_node("/root/Main")
	while not (main.game and main.game.ready_to_play):await get_tree().physics_frame
	g=main.game
	g.save_path=""
	p=g.players[1]
	p.frozen=true
	for k in TestBuild.KITS.size():
		for i in TestBuild.PARTS[k].size():
			var type:=TestBuild.part(k,i)
			var model:=TestBuild.model(type)
			var mesh:=model.get_child(0) as MeshInstance3D
			check(mesh!=null and mesh.mesh.get_aabb().size.length()>.5 and TestBuild.collision(type).get_faces().size()>30,"Bauteil: "+type)
			model.free()
	var site:=Vector3.ZERO
	for i in 200:
		var q:=g.terrain.coast_at(i*.37,-12.0-(i%10))
		if q.y>Terrain.WATER+.5 and not g.terrain.at_mouth(q.x,q.z,2.0) and not g.terrain.inside_mine(q):
			site=q
			break
	check(site!=Vector3.ZERO,"Testbauplatz an Land")
	put(site+Vector3(0,.15,2))
	await wait(.2)
	var before:=inv().slots.duplicate(true)
	var type:=TestBuild.part(0,0)
	var next:=g.next_id
	g.srv_test_build(type,site,deg_to_rad(15))
	check(g.things.has(next) and inv().slots==before,"Kostenloser Testbau mit Kollisionskörper")
	if not g.things.has(next):get_tree().quit(1);return
	var t:Thing=g.things[next]
	check(t.get_child(0) is CollisionShape3D and is_equal_approx(t.rotation.y,deg_to_rad(15)),"Drehwinkel und Kollision")
	check(g.test_build_why(type,site,0,site,999)!="","Andere Spieler dürfen nicht kostenlos bauen")
	g.srv_test_build(type,site,deg_to_rad(15))
	g.srv_test_build("h_floor",site,0)
	g.srv_test_build(type,site+Vector3(100,0,0),0)
	check(g.next_id==next+1,"Doppelte, ungültige und entfernte Platzierungen abgewiesen")
	p.set_building(true)
	p.test_build=true
	p._wheel(1)
	check(is_equal_approx(p.turn,deg_to_rad(15)) and p.test_piece==0,"Mausrad dreht statt Auswahl")
	p.set_building(false)
	check(not p.test_build,"Normalmodus wiederhergestellt")
	g.srv_test_remove(next)
	check(not g.things.has(next) and inv().slots==before,"Testteil ohne Rohstoffgewinn entfernt")
	print("ERGEBNIS: ",fails," Fehler")
	get_tree().quit(mini(fails,1))
