extends Node
var g:Game
var main:Node
var failures:=0
func until(fn:Callable,s:float=35)->bool:
	var end:=Time.get_ticks_msec()+int(s*1000)
	while Time.get_ticks_msec()<end:
		if fn.call():return true
		await get_tree().create_timer(.05,true,false,true).timeout
	return false
func check(ok:bool,msg:String)->bool:
	print(("ok " if ok else "FEHLER ")+Cfg.player_name+": "+msg)
	failures+=int(not ok)
	return ok
func done()->void:
	print("ERGEBNIS ",Cfg.player_name,": ",failures)
	get_tree().quit(int(failures>0))
func _ready()->void:
	main=get_node("/root/Main")
	Cfg.pid="parrot-prank-"+Cfg.player_name
	if Net.dedicated:
		if not check(await until(func():return main.game and main.game.roster.size()==2,60),"two clients"):return done()
		g=main.game
		var admin:=0
		var victim:=0
		for id in g.roster:
			if g.roster[id].name=="A":admin=id
			else:victim=id
		g.ranks[admin]="admin"
		g._one(admin,"cl_harbor_admin",[true])
		# Use open sea, high above the water, so no terrain or roof can intercept the test.
		var at:=Vector3(g.terrain.mid.x,10,g.terrain.mid.y+80)
		g._put(victim,at)
		g._put(admin,at+Vector3.UP*7)
		var hp:float=g.stats[victim].hp
		var inventory:Array=g.stats[victim].inv.slots.duplicate(true)
		if not check(await until(func():return g.prank_target_last.has(victim),30),"server detected actual falling hit"):return done()
		check(g.prank_next==2 and g.prank_last.size()==1 and g.prank_last.has(admin),"non-admin and repeated requests blocked")
		check(g.stats[victim].hp==hp and g.stats[victim].inv.slots==inventory,"no HP or inventory effects")
		if not check(await until(func():return g.stats.has(admin) and g.stats[admin].get("admin_parrot",false) and not g.stats[admin].get("admin_flight",false),16),"server tracked walking parrot"):return done()
		check(await until(func():return g.stats.has(admin) and not g.stats[admin].get("admin_parrot",false),12),"server tracked return to human")
		await get_tree().create_timer(5.0).timeout
		done()
	else:
		if not check(await until(func():return main.game and main.game.ready_to_play and main.game.players.has(main.game.me),60),"joined"):return done()
		g=main.game
		var p:Player=g.players[g.me]
		p.set_physics_process(false)
		p.frozen=true
		var pulse:=Timer.new()
		pulse.timeout.connect(func():
			if is_instance_valid(g) and g.is_inside_tree() and is_instance_valid(p):g.srv_state.rpc_id(1,p.position,0.0,0.0,0,0))
		add_child(pulse)
		pulse.start(.05)
		if not check(await until(func():return g.roster.size()==2 and p.position.y>9.0,20),"positioned"):return done()
		if Cfg.player_name=="A":
			check(g.is_admin(),"admin status")
			g.srv_parrot_prank.rpc_id(1) # not flying
			g.srv_admin_mode.rpc_id(1,true)
			g.srv_admin_fly.rpc_id(1,true)
			if not check(await until(func():return p.admin_flying,8),"flight"):return done()
			await get_tree().create_timer(.8).timeout
			g.srv_parrot_prank.rpc_id(1)
			g.srv_parrot_prank.rpc_id(1) # cooldown
			check(await until(func():return not g.prank_visuals.is_empty(),5),"visual falling object")
			check(await until(func():return g.prank_visuals.is_empty(),8),"visual object removed on impact")
			# F9 cannot land over the water. Move above the home island, then land.
			g.srv_admin_bird_walk.rpc_id(1,true)
			await get_tree().create_timer(.3).timeout
			check(p.admin_flying and p.admin_parrot,"landing over open water rejected")
			var ground:=g.terrain.at(g.terrain.mid.x,g.terrain.mid.y)
			p.position=ground+Vector3.UP*10.0
			await get_tree().create_timer(.6).timeout
			g.srv_admin_bird_walk.rpc_id(1,true)
			if not check(await until(func():return p.admin_parrot and not p.admin_flying,8),"landed still in parrot form"):return done()
			await get_tree().create_timer(2.0).timeout
			g.srv_admin_bird_walk.rpc_id(1,false)
			check(await until(func():return p.admin_flying and p.admin_parrot,5),"takeoff without transforming")
			g.srv_admin_fly.rpc_id(1,false)
			check(await until(func():return not p.admin_flying and not p.admin_parrot,5),"F3 restores human form")
			g.srv_admin_mode.rpc_id(1,false)
		else:
			var hp:=p.hp
			var inv:=g.bag.slots.duplicate(true)
			g.srv_parrot_prank.rpc_id(1)
			g.srv_admin_bird_walk.rpc_id(1,true)
			check(await until(func():return g.prank_screen_until>Time.get_ticks_msec()/1000.0,15),"target received temporary splat")
			check(p.hp==hp and g.bag.slots==inv,"only visual effect")
			var other:=int(g.roster.keys().filter(func(id):return id!=g.me)[0])
			check(await until(func():return g.players.has(other) and g.players[other].admin_parrot and not g.players[other].admin_flying,14),"remote walking bird remained transformed")
			check(await until(func():return g.players.has(other) and not g.players[other].admin_parrot,12),"remote human form restored")
		pulse.stop()
		await get_tree().create_timer(1.0).timeout
		done()
