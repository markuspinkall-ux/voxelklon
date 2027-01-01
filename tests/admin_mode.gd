extends Node
func _ready()->void:
	var main:=get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.players.has(1)):
		await get_tree().physics_frame
	var g:Game=main.game
	g.save_path=""
	var p:Player=g.players[1]
	p.frozen=true
	assert(g.is_admin() and not g.can_edit_harbor() and not g.admin_mode)
	g.srv_admin_mode(true)
	assert(g.admin_mode and g.can_edit_harbor())
	var stats:Dictionary=g.stats[1]
	var vitals:=[stats.hp,stats.hunger,stats.thirst,stats.air]
	g.hurt_player(1,99,p.position)
	g._players_tick(120.0)
	assert([stats.hp,stats.hunger,stats.thirst,stats.air]==vitals,"Human admin is immune and vitals frozen")
	g.srv_admin_fly(true)
	assert(p.admin_flying and p.admin_parrot and g.stats[1].admin_flight)
	g.srv_admin_fly(false)
	assert(not p.admin_flying and not p.admin_parrot)
	g.srv_admin_mode(false)
	assert(not g.can_edit_harbor() and not g.admin_mode)
	# Exercise server directly using the same actor for role checks.
	Net.online=true
	g.ranks[1]="moderator"
	g.srv_admin_mode(true)
	assert(not g.admin_mode)
	g.ranks[1]="admin"
	g.srv_admin_mode(true)
	assert(g.admin_mode)
	Net.online=false
	var t:Terrain=g.isles.back()
	p.position=Vector3(t.mid.x,4,t.mid.y+18)
	p.net_pos=p.position
	g._watch()
	for i in 1800:
		if t.state==Terrain.AWAKE and g.waiting.is_empty():break
		await get_tree().physics_frame
	assert(t.harbor_revision==4 and t.state==Terrain.AWAKE)
	var lamp:Thing=g.things.values().filter(func(o):return o.type=="bar_wall_torch")[0]
	assert(lamp.get_children().any(func(n):return n is Area3D and n.collision_layer==Catalog.L_ADMIN_PICK))
	var lamp_id:=lamp.id
	p.position=lamp.position+Vector3.UP
	p.net_pos=p.position
	g.srv_admin_remove("thing",lamp_id)
	assert(not g.things.has(lamp_id),"Admin can remove a non-solid torch")
	var midway:=Vector3(t.mid.x,10,t.mid.y+13)
	p.position=midway
	p.net_pos=midway
	g.srv_admin_fly(true)
	g.srv_admin_bird_walk(true)
	assert(p.admin_parrot and not p.admin_flying,"Land without changing the model")
	var walked_from:=p.position
	p.bot_wish=Vector3.BACK
	for i in 45:await get_tree().physics_frame
	p.bot_wish=Vector3.ZERO
	assert(p.admin_parrot and not p.admin_flying and p.position.distance_to(walked_from)>.6,"Walk as parrot")
	g.srv_admin_fly(false)
	assert(not p.admin_parrot and not p.admin_flying,"F3 returns to human from ground")
	g.srv_admin_fly(true)
	g.srv_admin_bird_walk(true)
	assert(p.admin_parrot and not p.admin_flying)
	g.srv_admin_mode(false)
	assert(not p.admin_parrot and not p.admin_flying,"F2 returns to human from ground")
	g.srv_admin_mode(true)
	var f:Thing=g.things.values().filter(func(o):return o.type=="h_floor" and g.neutral_at(o.position))[0]
	p.position=f.position+Vector3.UP
	p.net_pos=p.position
	var fid:=f.id
	g.srv_admin_mode(false)
	g.srv_demolish(fid)
	assert(g.things.has(fid))
	g.srv_admin_mode(true)
	g.srv_demolish(fid)
	assert(not g.things.has(fid))
	p.position=Vector3(t.mid.x,4,t.mid.y+18)
	p.net_pos=p.position
	var pos:=Vector3(t.mid.x,3,t.mid.y+20)
	g.srv_admin_spawn("admin_chest",pos,0,{"gold":17,"wood":5})
	var chest:Thing=g.things.values().filter(func(o):return o.type=="admin_chest")[0]
	assert(chest.data.gold_reward==17 and not chest.data.contents.has("gold") and not chest.data.opened)
	g.srv_admin_mode(false)
	var gold:int=g.stats[1].inv.count("gold")
	g.srv_use(chest.id,0)
	assert(chest.data.opened and g.stats[1].inv.count("gold")==gold+17)
	g.srv_use(chest.id,0)
	assert(g.stats[1].inv.count("gold")==gold+17)
	g.srv_admin_mode(true)
	var nt:Terrain=g.isles[g.isles.size()-2]
	p.position=Vector3(nt.mid.x,4,nt.mid.y)
	p.net_pos=p.position
	g._watch()
	for i in 1800:
		if nt.state==Terrain.AWAKE and g.waiting.is_empty():break
		await get_tree().physics_frame
	assert(nt.navy_edit_revision==1)
	var parts:=g.things.values().filter(func(o):return o.def.kind=="navy_build" and g.navy_at(o.position))
	assert(parts.size()>40)
	var part:Thing=parts.filter(func(o):return nt.from_mid(o.position)<35.0)[0]
	p.position=part.position+Vector3.UP*2
	p.net_pos=p.position
	var pid:=part.id
	g.srv_admin_mode(false)
	g.srv_navy_remove(pid)
	assert(g.things.has(pid))
	g.srv_admin_mode(true)
	g.srv_navy_remove(pid)
	assert(not g.things.has(pid))
	g.srv_admin_spawn("navy_soldier",Vector3(nt.mid.x,3,nt.mid.y),0)
	assert(g.battle.guards.values().any(func(o):return o.admin_home.is_finite()))
	g.srv_admin_mode(false)
	assert(not g.admin_mode and not p.admin_flying)
	print("ADMIN MODE: permission, flight toggle, user chest claims once, protected harbor and navy parts, soldier spawn passed")
	get_tree().quit()
