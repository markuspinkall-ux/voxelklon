extends Node
func _ready():
	var main:=get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.players.has(1)):await get_tree().physics_frame
	var g:Game=main.game
	g.save_path=""
	var p:Player=g.players[1]
	var inv:Inv=g.stats[1].inv
	inv.slots.fill(null)
	for k in {"wood":12,"ore":4,"rope":3}:inv.add(k,{"wood":12,"ore":4,"rope":3}[k])
	var recipe:int=range(Catalog.RECIPES.size()).filter(func(i):return Catalog.RECIPES[i].out=="spike_trap")[0]
	assert(inv.craft(recipe)==1)
	var sel:int=range(8).filter(func(i):return inv.item_at(i)=="spike_trap")[0]
	var spot:=Vector3.INF
	for r in range(2,30):
		for a in 24:
			var q:=g.at(p.position.x+cos(a*TAU/24)*r,p.position.z+sin(a*TAU/24)*r)
			if g.check_place("spike_trap",q,0,0,q+Vector3.RIGHT*2)=="":spot=q;break
		if spot.is_finite():break
	assert(spot.is_finite())
	p.position=spot+Vector3.RIGHT*2
	p.net_pos=p.position
	g.srv_place("spike_trap",spot,0,0,sel)
	assert(g.traps.size()==1 and inv.count("spike_trap")==0)
	var t:Thing=g.traps.values()[0]
	assert(t.collision_layer==Catalog.L_PICKUP and t.model!=null)
	assert(g.check_place("spike_trap",spot,0,0,p.position)!="")
	assert(g.check_place("spike_trap",spot-Vector3.UP*5,0,0,p.position)!="")
	p.position=spot
	p.net_pos=spot
	var owner:int=g.stats[1].crew
	g.stats[1].hp=100.0
	g._trap_tick()
	assert(g.stats[1].hp==100.0)
	g.stats[1].crew=owner+999
	g._trap_tick()
	assert(g.stats[1].hp==80.0)
	g._trap_tick()
	assert(g.stats[1].hp==80.0)
	g.clock+=Catalog.TRAP_COOLDOWN+.1
	g._trap_tick()
	assert(g.stats[1].hp==60.0)
	g.stats[1].crew=owner
	var skeleton:=g._make_beast(61001,"skeleton",spot)
	var hp:=skeleton.hp
	var goat:=g._make_beast(61002,"goat",spot)
	var goat_hp:=goat.hp
	g._trap_tick()
	assert(skeleton.hp<hp and goat.hp==goat_hp)
	var guard:=g.battle._make_guard(61003,g.isles.find(g.isle_of(spot)),0,spot)
	g._trap_tick()
	assert(guard.hp==80.0)
	var records:=g._thing_list()
	var record:Array=records.filter(func(d):return d[0]==t.id)[0]
	var tid:=t.id
	g._free_thing(tid)
	assert(g.traps.is_empty())
	g._add(record)
	assert(g.traps.has(tid) and g.traps[tid].crew==owner)
	g.srv_demolish(tid)
	assert(g.traps.is_empty() and inv.count("spike_trap")==1)
	print("SPIKE TRAP: crafting, placement, owner immunity, enemy cooldown, NPCs, persistence and recovery passed")
	get_tree().quit()
