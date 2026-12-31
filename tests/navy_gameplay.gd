extends "res://tests/runden.gd"

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.big):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	g.save_path = ""
	var b := g.battle
	b.calm = 1e9
	var nr := Isles.COUNT+Isles.HOMES+1
	var t: Terrain = g.isles[nr]
	put(Vector3(t.mid.x,3.2,t.mid.y))
	g._watch()
	for i in 600:
		if t.state == Terrain.AWAKE and g.waiting.is_empty():
			break
		await get_tree().physics_frame
	check(t.state == Terrain.AWAKE,"Navy island awake")
	b._navy_watch()
	check(b.guards.size() == NavyGuard.NUMBER, "Four server soldiers")
	check(b.raiders.values().any(func(r): return r.navy == nr),"Navy ship on station")
	if b.guards.is_empty():
		get_tree().quit(1)
		return
	var guard: NavyGuard = b.guards.values()[0]
	var before := guard.position
	g.clock = 300.0
	put(t.at(t.mid.x+40,t.mid.y))
	check(NavyGuard.intruder(g,p,t),"Unarmed visitor on the marine island is an intruder")
	guard.think(.01)
	check(guard.target==1,"Guard reacts to an intruder before being attacked, outside the old 30m zone")
	var dog := g._make_beast(60001,"doberman",p.net_pos+Vector3(0,0,2.0))
	dog.think(.01)
	check(dog.prey==1,"Marine guard dog still attacks land intruders")
	g.crabs.erase(dog.id)
	dog.queue_free()
	await wait(4)
	check(guard.position.distance_to(before) > .3,"Guard walks patrol")
	var gid := guard.id
	put(guard.position+Vector3(0,0,1.2))
	inv().slots[0] = ["saber",1]
	g._send_inv(1)
	g.stats[1].hit_t = 0.0
	g.srv_stab(gid,0)
	check(guard.hp == 60.0,"Guard takes melee damage")
	for i in 2:
		g.stats[1].hit_t = 0.0
		g.srv_stab(gid,0)
	check(not b.guards.has(gid),"Guard defeated")
	b._navy_watch()
	check(not b.guards.has(gid),"No immediate respawn")
	var ship := g.big
	var r: Raider = b.raiders.values().filter(func(o): return o.navy == nr)[0]
	var at := r.net_pos+Vector3(11,0,0)
	g.cl_halt(ship.id,at,0.0)
	g._board(1,ship)
	p.deck = Vector3(-2.2,ShipDeck.MAIN,.6)
	p.net_pos = ship.to_global(p.deck)
	inv().slots[0] = ["grapple",1]
	g._send_inv(1)
	var rid := r.id
	r.net_speed = 0.0
	var old_guns: Dictionary = ship.data.get("guns",{}).duplicate(true)
	ship.data.guns={0:true}
	b._steer(r,0.0)
	check(r.prey==null,"Navy patrol does not attack a nearby armed ship")
	check(not NavyGuard.intruder(g,p,t),"Crew on an anchored ship is not a land intruder")
	b._hit(r,r.position+Vector3.UP*2.5,ship.id)
	b._steer(r,0.0)
	check(r.prey==ship,"Navy retaliates against only the ship that hit it")
	var old_pos := r.net_pos
	r.net_pos += Vector3(200,0,0)
	b._steer(r,0.0)
	check(r.prey==null,"Navy stops pursuing after the attacking ship escapes")
	r.net_pos=old_pos
	b._steer(r,0.0)
	check(r.prey==null,"No automatic reacquisition once the navy disengages")
	ship.data.guns=old_guns
	for i in 4:
		b._hit(r,r.position+Vector3.UP*2.5,ship.id)
	check(r.hp == 4 and not r.disabled,"Five hits leave four of nine hull points")
	b.srv_board_navy(rid,0)
	check(b.raiders.has(rid),"Above one third boarding denied")
	b._hit(r,r.position+Vector3.UP*2.5,ship.id)
	check(r.hp == 3 and r.disabled,"Sixth hit disables the navy patrol at exactly one third")
	b.srv_board_navy(rid,0)
	var captured := g.ship_of(1)
	check(captured != ship and captured != null and not b.raiders.has(rid),"Captured ship has a walkable deck")
	if captured:
		var defenders := b.guards.values().filter(func(o): return o.ship_id == captured.id)
		check(defenders.size()==1 and defenders[0].hp==Battle.SOLO_BOARD_HP,"Solo boarding has one wounded defender")
		check(captured.data.get("store",[]).is_empty(),"Cargo is locked until the defender is defeated")
		p.deck = ShipDeck.HELM
		g.srv_helm(true)
		check(g.helmsman(captured)==0,"Contested helm is locked")
		if not defenders.is_empty():
			var defender: NavyGuard = defenders[0]
			p.deck = defender.ship_deck+Vector3(0,0,1.3)
			p.net_pos = captured.to_global(p.deck)
			inv().slots[0] = ["saber",1]
			g._send_inv(1)
			g.stats[1].hit_t = 0.0
			g.srv_stab(defender.id,0)
			check(defender.hp==15.0,"Solo defender survives one saber hit")
			g.stats[1].hit_t = 0.0
			g.srv_stab(defender.id,0)
			check(captured.data.get("boarding_hp",1.0)==0.0 and not b.guards.has(defender.id),"Second saber hit secures the ship")
	check(captured != null and g.stats[1].inv.gold >= 35 and not captured.data.get("store",[]).any(func(e): return e != null and e[0] == "gold"),"Cargo in captured hold")
	b.srv_board_navy(rid,0)
	check(g.ship_of(1)==captured,"No duplicate capture")
	if captured:
		check(Battle.hull(captured) == 3 and not captured.data.leaks.is_empty(),"Captured hull retains damage and can be repaired")
		check(captured.wheel != null,"Original steering wheel was separated from the deck")
		if captured.wheel:
			captured.data.helm = 1
			captured.net_turn = 1.0
			captured._sail(.2)
			check(captured.wheel.rotation.z < -.1,"Wheel turns left with helm")
			captured.net_turn = -1.0
			captured._sail(.6)
			check(captured.wheel.rotation.z > .1,"Wheel turns right with helm")
			captured.data.helm = 0
		p.deck = ShipDeck.HELM
		g.srv_helm(true)
		g._sail_to(captured,captured.net_pos,captured.net_yaw,4.0,0.0)
		var hp_before := Battle.hull(captured)
		var leaks_before: int = captured.data.leaks.size()
		inv().take("wood",999)
		g._send_inv(1)
		var wood_before := 0
		for e in captured.data.store:
			if e!=null and e[0]=="wood":
				wood_before += int(e[1])
		b.srv_solo_patch()
		var wood_after := 0
		for e in captured.data.store:
			if e!=null and e[0]=="wood":
				wood_after += int(e[1])
		check(Battle.hull(captured)>hp_before and captured.data.leaks.size()==leaks_before-1 and wood_after==wood_before-Battle.PATCH and captured.net_speed>3.0,"H repairs while sailing using wood from ship storage")
		hp_before = Battle.hull(captured)
		b.srv_solo_patch()
		check(Battle.hull(captured)==hp_before,"Quick repair cooldown prevents spam")
		g.srv_helm(false)
		g._halt(captured)
		var gun := 2
		p.deck = Vector3(1.1,ShipDeck.HOLD,ShipDeck.GUNS[gun].z)
		p.net_pos = captured.to_global(p.deck)
		p._use_deck()
		check(p.cannon_aim == gun,"E switches to cannon aiming")
		await wait(.2)
		var heading := (captured.global_basis*Battle.heading(gun,p.cannon_yaw,p.cannon_pitch)).normalized()
		check((-p.cam.global_basis.z).dot(heading) > .999,"Camera and cannon share the same aiming direction")
		var balls := b._balls(1,captured)
		p.fire_t = 0.0
		p.attack()
		check(b._balls(1,captured) == balls-1,"Left click consumes one ball")
		p.use()
		check(p.cannon_aim == -1,"E exits cannon aiming")
	var enemy := b._add(9900, ship.net_pos+Vector3(30,0,0),0.0,nr)
	for i in 8:
		b._hit(enemy,enemy.position+Vector3.UP*2.5,ship.id)
	check(enemy.hp == 1 and enemy.sinking == 0.0,"Navy ship stays afloat with one hull point")
	b._hit(enemy,enemy.position+Vector3.UP*2.5,ship.id)
	check(enemy.hp == 0 and enemy.sinking > 0.0,"Navy ship sinks at zero hull")
	for i in Battle.HULL-1:
		b._hit(ship,ship.position+Vector3.UP*2.5,0)
	check(Battle.hull(ship) == 1 and not ship.data.has("sinking"),"Player ship stays afloat with one hull point")
	b._hit(ship,ship.position+Vector3.UP*2.5,0)
	check(Battle.hull(ship) == 0 and ship.data.has("sinking"),"Player ship sinks at zero hull")
	var sid := ship.id
	var remaining: float = b.going[sid]
	b._hit(ship,ship.position+Vector3.UP*2.5,0)
	check(b.going[sid] == remaining,"Extra hits do not restart sinking")
	await wait(Battle.DOWN+2.0)
	check(not g.ships.has(sid),"Sunk player ship is removed")
	print("ERGEBNIS: %d Fehler" % fails)
	get_tree().quit(mini(fails,1))
