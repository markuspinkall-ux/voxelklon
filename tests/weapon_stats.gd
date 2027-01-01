extends Node
func _ready():
	var main:=get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.players.has(1)):await get_tree().physics_frame
	var g:Game=main.game
	g.save_path=""
	var p:Player=g.players[1]
	var roll:=RandomNumberGenerator.new()
	roll.seed=11
	var critical:=false
	for i in 200:
		var dmg:=Catalog.weapon_damage("crystal_sword",roll)
		assert(dmg>=35.0 and dmg<=84.0001)
		if dmg>48.0:critical=true
	assert(critical and Catalog.weapon_damage("spear",roll)==25.0)
	var inv:Inv=g.stats[1].inv
	inv.add("crystal_sword",1)
	var i:int=range(Inv.PACK).filter(func(j):return inv.item_at(j)=="crystal_sword")[0]
	inv.equip_quick(i)
	assert(inv.item_at(Inv.EQUIP)=="crystal_sword")
	var land:=g.at(p.position.x+3,p.position.z)
	var goat:=g._make_beast(61001,"goat",land)
	assert(goat.health_meter!=null and goat.max_hp()==3.0)
	goat.hurt(25.0,p.position)
	assert(goat.hp==2.0)
	goat.hurt(45.0,p.position)
	assert(is_equal_approx(goat.hp,.2))
	var payload:=g._creatures(land)
	var matched:=false
	for offset in range(0,payload.size(),15):
		if payload.decode_u16(offset)==goat.id:
			assert(payload.decode_u8(offset+14)>0 and payload.decode_u8(offset+14)<30)
			matched=true
	assert(matched)
	var boss:=g._make_beast(61002,"salt_giant",land+Vector3(2,0,0))
	boss.hp=1.0
	var lucky:=0
	while true:
		roll.seed=lucky
		if roll.randf()<Catalog.CRYSTAL_DROP_CHANCE:break
		lucky+=1
	g.rng.seed=lucky
	g._hurt_crab(boss,2.0,p.position)
	assert(g.things.values().any(func(o):return o.type=="p_crystal_sword"))
	print("WEAPON STATS: equip, crit range, animal damage, health network and boss loot passed")
	get_tree().quit()
