extends Node
var g:Game
var failures:=0
func until(fn:Callable,seconds:float=25.0)->bool:
	var end:=Time.get_ticks_msec()+int(seconds*1000)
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
	var main:=get_node("/root/Main")
	Cfg.pid="admin-animals-"+Cfg.player_name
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
		var at:=g.terrain.coast_at(PI/2,36.0)
		at.y=-1.5
		g._put(admin,at)
		g._put(victim,at+Vector3.FORWARD*2.5)
		var hp:float=g.stats[victim].hp
		var admin_hp:float=g.stats[admin].hp
		if not check(await until(func():return g._animal_kind(admin)=="shark",15),"authenticated shark transformation"):return done()
		g.hurt_player(admin,500,at)
		check(g.stats[admin].hp==admin_hp and g.stats[admin].alive,"server rejects damage to admin animal")
		if not check(await until(func():return g.stats[victim].hp<hp-20,15),"actual shark attack damages nearby player"):return done()
		check(g.stats[victim].hp>hp-35 and g._animal_kind(victim)=="","cooldown and unauthorised transformation enforced")
		check(await until(func():return g._animal_kind(admin)=="" and not g.can_edit_harbor(admin),12),"F2 restores human and disables admin")
		g.hurt_player(admin,10,at)
		check(g.stats[admin].hp<admin_hp-8,"ordinary damage after F2")
		await get_tree().create_timer(4.0).timeout
		done()
	else:
		if not check(await until(func():return main.game and main.game.ready_to_play and main.game.players.has(main.game.me),60),"joined"):return done()
		g=main.game
		var p:Player=g.players[g.me]
		p.set_physics_process(false)
		p.frozen=true
		var pulse:=Timer.new()
		pulse.timeout.connect(func():
			if is_instance_valid(g) and is_instance_valid(p):g.srv_state.rpc_id(1,p.position,0.0,0.0,0,0))
		add_child(pulse)
		pulse.start(.05)
		if not check(await until(func():return g.roster.size()==2 and p.position.y<-.9,20),"positioned at sea"):return done()
		if Cfg.player_name=="A":
			g.srv_admin_mode.rpc_id(1,true)
			g.srv_admin_animal.rpc_id(1,"shark")
			if not check(await until(func():return p.admin_animal=="shark",8),"local shark"):return done()
			await get_tree().create_timer(1.0).timeout
			g.srv_animal_attack.rpc_id(1)
			g.srv_animal_attack.rpc_id(1)
			await get_tree().create_timer(2.0).timeout
			g.srv_admin_mode.rpc_id(1,false)
			check(await until(func():return p.admin_animal=="" and not g.admin_mode,8),"normal form")
		else:
			var hp:=p.hp
			g.srv_admin_mode.rpc_id(1,true)
			g.srv_admin_animal.rpc_id(1,"kraken")
			g.srv_animal_attack.rpc_id(1)
			check(await until(func():return g.players.values().any(func(o):return o.peer!=g.me and o.admin_animal=="shark"),15),"sees remote shark")
			check(p.admin_animal=="","non-admin stays human")
			check(await until(func():return p.hp<hp-20,10),"received bite damage")
			check(await until(func():return not g.players.values().any(func(o):return o.peer!=g.me and o.admin_animal!=""),10),"sees human restored")
		pulse.stop()
		await get_tree().create_timer(1.0).timeout
		done()
