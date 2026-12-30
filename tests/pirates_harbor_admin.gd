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
	assert(t.state==Terrain.AWAKE and t.harbor_revision==1)
	var list:=g.things.values().filter(func(o):return g.neutral_at(o.position))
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
	var n:=g.isles.find(t)
	var count:=g._belongings(t).size()
	g._doze(n)
	await get_tree().process_frame
	g._watch()
	for i in 1800:
		if t.state==Terrain.AWAKE and g.waiting.is_empty():break
		await get_tree().physics_frame
	assert(t.harbor_revision==1 and not g.things.has(id),"Removal persists across sleeping")
	assert(g._belongings(t).size()==count,"No duplicate native parts after reload")
	assert(t.pack().harbor_revision==1)
	print("Pirates Harbor: ",palms.size()," palms, 36 piers, admin ACL, rebuild and reload OK")
	get_tree().quit()
