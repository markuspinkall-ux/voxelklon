extends Node

func _ready()->void:
	var main:=get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.players.has(1)):
		await get_tree().physics_frame
	var g:Game=main.game
	g.save_path=""
	g.srv_admin_mode(true)
	var t:Terrain=g.isles.back()
	var p:Player=g.players[1]
	p.frozen=true
	p.position=Vector3(t.mid.x,4,t.mid.y+18)
	p.net_pos=p.position
	g._watch()
	for i in 1800:
		if t.state==Terrain.AWAKE and g.waiting.is_empty():break
		await get_tree().physics_frame
	assert(t.state==Terrain.AWAKE and t.harbor_revision==4)
	var list:=g.things.values().filter(func(o):return g.neutral_at(o.position))
	for kind in ["bar_side_table","bar_chandelier","bar_carpet","bar_cue"]:
		assert(list.filter(func(o):return o.type==kind).size()==(2 if kind in ["bar_side_table","bar_chandelier"] else 1),"Decor seeded once: "+kind)
	var palms:=list.filter(func(o):return o.type=="palm")
	var docks:=list.filter(func(o):return o.type=="h_pier")
	var floors:=list.filter(func(o):return o.type=="h_floor")
	assert(palms.size()>=85,"Dense palm stock")
	assert(docks.size()==36 and floors.size()==42,"Native harbor structures")
	assert(palms.all(func(o):return not PiratesHarbor.clear_path(Vector2(o.position.x,o.position.z)-t.mid)),"Paths clear")
	var floor:Thing=floors[0]
	var candidate:=floor.position+Vector3(-3,0,0)
	var pos:=candidate
	assert(g.check_place("h_floor",pos,0,floor.id,pos,1,PackedVector2Array(),42)!="","Regular player denied")
	g.ranks[42]="moderator"
	assert(not g.can_edit_harbor(42))
	g.ranks[42]="admin"
	g.stats[42]={"admin_mode":true}
	assert(g.can_edit_harbor(42))
	assert(g.check_place("h_floor",pos,0,floor.id,pos,1,PackedVector2Array(),42)=="","Admin placement passes")
	g.stats.erase(42)
	g.ranks.erase(42)
	# Simulate a connected non-admin and an administrator with the same authoritative actor.
	p.position=floor.position+Vector3.UP
	p.net_pos=p.position
	var id:=floor.id
	var old_online:=Net.online
	Net.online=true
	g.ranks[1]="moderator"
	g.srv_demolish(id)
	assert(g.things.has(id),"Moderator cannot demolish")
	g.ranks[1]="admin"
	g.srv_demolish(id)
	assert(not g.things.has(id),"Admin can demolish")
	Net.online=old_online
	g.stats[1].inv.add("wood",10)
	var before:int=g.stats[1].inv.count("wood")
	# Rebuild the removed tile, attached to its neighbor.
	var adjacent:Thing=floors.filter(func(o):return is_instance_valid(o) and o.id!=id and o.position.distance_to(p.position-Vector3.UP)<3.05)[0]
	g.srv_place("h_floor",p.position-Vector3.UP,0,adjacent.id,0)
	assert(g.stats[1].inv.count("wood")==before-4)
	assert(g.bar_tables.size()==5 and g.bar_tables.has(4),"Four dining tables and one poker table")
	var table:Thing=g.bar_tables[0]
	var table_id:=table.id
	var table_pos:=table.position
	p.position=table_pos+Vector3(0,0,1.8)
	p.net_pos=p.position
	g.srv_admin_mode(false)
	g.srv_admin_remove("thing",table_id)
	assert(g.things.has(table_id),"Normal player cannot remove furniture")
	g.srv_poker_seat(0,0)
	assert(g.poker_seats.has(1),"Dining chair usable by regular players")
	var health:float=g.stats[1].hp
	g.hurt_player(1,99.0,p.position)
	assert(g.stats[1].hp==health,"Neutral harbor protects seated players")
	g.srv_poker_leave()
	assert(not g.poker_seats.has(1))
	g.srv_admin_mode(true)
	g.srv_admin_remove("thing",table_id)
	assert(not g.bar_tables.has(0),"Admin removed furniture")
	g.srv_admin_spawn("bar_table",table_pos,PI/2)
	assert(g.bar_tables.has(0) and g.bar_tables[0].id!=table_id and is_equal_approx(g.bar_tables[0].rotation.y,PI/2),"Admin rebuilt rotated dining table")
	var rebuilt:int=g.bar_tables[0].id
	var n:=g.isles.find(t)
	var count:=g._belongings(t).size()
	g._doze(n)
	await get_tree().process_frame
	g._watch()
	for i in 1800:
		if t.state==Terrain.AWAKE and g.waiting.is_empty():break
		await get_tree().physics_frame
	assert(t.harbor_revision==4 and not g.things.has(id),"Removal persists across sleeping")
	assert(g._belongings(t).size()==count,"No duplicate native parts after reload")
	assert(t.pack().harbor_revision==4)
	assert(g.bar_tables[0].id==rebuilt and is_equal_approx(g.bar_tables[0].rotation.y,PI/2),"Furniture survives streaming")
	print("Pirates Harbor: ",palms.size()," palms, 36 piers, admin ACL, rebuild and reload OK")
	get_tree().quit()
