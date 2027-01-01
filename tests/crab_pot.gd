extends Node
func _ready():
	var main:=get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.players.has(1)):await get_tree().physics_frame
	var g:Game=main.game
	g.save_path=""
	var p:Player=g.players[1]
	var inv:Inv=g.stats[1].inv
	inv.slots.fill(null)
	for k in {"wood":16,"rope":8,"grass":12}:inv.add(k,{"wood":16,"rope":8,"grass":12}[k])
	var recipe:int=range(Catalog.RECIPES.size()).filter(func(i):return Catalog.RECIPES[i].out=="crab_pot")[0]
	assert(inv.craft(recipe,true)==2)
	var sel:int=range(Inv.BAR).filter(func(i):return inv.item_at(i)=="crab_pot")[0]
	var spot:=Vector3.INF
	for r in range(2,120):
		for a in 36:
			var q:=g.at(p.position.x+cos(a*TAU/36)*r,p.position.z+sin(a*TAU/36)*r)
			if g.check_place("crab_pot",q,0,0,q+Vector3.UP)=="":spot=q;break
		if spot.is_finite():break
	assert(spot.is_finite())
	p.position=spot+Vector3.UP
	p.net_pos=p.position
	g.srv_place("crab_pot",spot,0,0,sel)
	var pots:Array=g.things.values().filter(func(t):return t.type=="crab_pot")
	assert(pots.size()==1 and inv.count("crab_pot")==1)
	var t:Thing=pots[0]
	var tid:=t.id
	var laid:float=t.data.laid
	assert(t.pot_buoy!=null and g.crab_pot_markers.size()==1)
	assert(g.check_place("crab_pot",spot,0,0,p.position)!="")
	g.srv_use(tid,sel)
	assert(g.things.has(tid) and inv.count("crab_pot")==1)
	var record:Array=g._thing_list().filter(func(d):return d[0]==tid)[0]
	g._free_thing(tid)
	var island:=g.isle_of(spot)
	island.stored.append(record)
	g._send_crab_pots()
	assert(g.crab_pot_markers.size()==1)
	island.stored.erase(record)
	g._add(record)
	t=g.things[tid]
	g.clock=laid+Catalog.DAY
	var owner:int=g.stats[1].crew
	g.stats[1].crew=owner+999
	g.srv_use(tid,sel)
	assert(g.things.has(tid))
	g.stats[1].crew=owner
	# Persist a full-inventory roll and ensure reopening never rerolls.
	var before:=inv.slots.duplicate(true)
	for i in Inv.PACK:inv.slots[i]=["stone",Catalog.ITEMS.stone.max]
	g.srv_use(tid,sel)
	assert(g.things.has(tid) and t.data.has("catch"))
	var caught:int=t.data["catch"]
	g.srv_use(tid,sel)
	assert(t.data["catch"]==caught)
	inv.slots=before
	g.srv_use(tid,sel)
	assert(not g.things.has(tid) and inv.count("crab_pot")==2 and inv.count("crab_raw")==caught)
	assert(g.crab_pot_markers.is_empty())
	var random:=RandomNumberGenerator.new()
	random.seed=344
	var successes:=0
	var seen:Dictionary={}
	for i in 20000:
		var n:=Game.pot_roll(random)
		assert(n>=0 and n<=6)
		seen[n]=true
		if n>0:successes+=1
	assert(seen.size()==7 and absf(successes/20000.0-.75)<.02)
	print("CRAB POT: craft x2, shallow placement, crew ownership, day timer, dormant-island marker, storage, catch odds and recovery passed")
	get_tree().quit()
