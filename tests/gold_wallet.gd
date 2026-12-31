extends Node
const Wallet = preload("res://scripts/gold_wallet.gd")

func _ready() -> void:
	var a := {"crew":1,"slots":[["gold",9],["wood",2],["gold",4]],"gold":999,"poker_credit":2}
	var b := {"crew":1,"slots":[["gold",1]],"gold":500}
	var c := {"crew":2,"slots":[],"gold":500}
	var d := {"known":{"A":a,"B":b,"C":c},"things":[
		[1,"box",Vector3.ZERO,0,1,0,[["gold",5],["wood",8]],1],
		[2,"ship",Vector3.ZERO,0,1,0,{"store":[["gold",6]],"boxes":[[1,Vector3.ZERO,0,[["gold",4],["stone",3]]]]},1],
		[3,"box",Vector3.ZERO,0,1,0,[["gold",7]],0],
		[4,"admin_chest",Vector3.ZERO,0,1,0,{"contents":{"gold":20}},1]
	],"isles":{7:{"things":[[5,"box",Vector3.ZERO,0,1,0,[["gold",11]],2]]}}}
	Wallet.migrate(d)
	# 15 personal + 8 from shared storage, 1 + 7, 11 assigned to sole owner.
	assert(a.wallet==23 and b.wallet==8 and c.wallet==11)
	assert(a.slots==[null,["wood",2],null] and not a.has("poker_credit"))
	assert(d.things[0][6]==[null,["wood",8]] and d.things[1][6].store==[null])
	assert(d.things[1][6].boxes[0][3]==[null,["stone",3]])
	assert(d.isles[7].things[0][6]==[null])
	assert(d.things[2][6]==[null] and d.things[3][6].gold_reward==20 and not d.things[3][6].contents.has("gold"))
	assert(d.things[-1][1]=="p_gold" and d.things[-1][4]==7)
	var once := d.duplicate(true)
	Wallet.migrate(d)
	assert(d==once)
	var inv := Inv.new([["gold",8]])
	for i in Inv.PACK:
		inv.slots[i]=["stone",99]
	assert(inv.add("gold",100)==0 and inv.gold==108 and inv.count("gold")==108)
	inv.take("gold",5)
	assert(inv.gold==103 and not inv.slots.any(func(s):return s!=null and s[0]=="gold"))
	var loot := [["gold",12],["wood",2]]
	assert(Crate.move(inv,loot,"out",0) and inv.gold==115 and loot[0]==null)
	loot[0]=["gold",3]
	assert(Crate.move(inv,loot,"swap",0) and inv.gold==118 and loot[0]==null)
	assert(not Crate.accepts("box","gold") and Crate.put(loot,"gold",10)==10)
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.players.has(1)):
		await get_tree().physics_frame
	var g: Game = main.game
	g.save_path = ""
	g._give(1,"gold",17)
	assert(g.stats[1].inv.gold==17 and g.bag.gold==17)
	assert(g._snapshot().known[g.stats[1].pid].wallet==17)
	for frame in 4:
		await get_tree().process_frame
	assert(main.hud.gold_display.text=="Gold: 17")
	assert(main.hud.gold_display.get_global_rect().end.y<main.hud.bar_box.get_global_rect().position.y)
	var crew: int = g.stats[1].crew
	var pid: String = g.stats[1].pid
	g.known["offline-mate"] = {"crew":crew,"wallet":10,"gold":0}
	g._give(1,"gold",5)
	assert(g.stats[1].inv.gold + int(g.known["offline-mate"].wallet)==32)
	assert(g.stats[1].inv.gold in [19,20] and int(g.known["offline-mate"].wallet) in [12,13])
	g._give(1,"gold",5)
	assert(g.stats[1].inv.gold==22 and g.known["offline-mate"].wallet==15)
	assert(g.bag.gold==22)
	# Remaining odd coins alternate so repeated tiny finds are fair.
	g._give(1,"gold",1)
	g._give(1,"gold",1)
	assert(g.stats[1].inv.gold==23 and g.known["offline-mate"].wallet==16)
	g.known.erase("offline-mate")
	print("Goldkonto-Migration und Bündnisverteilung: OK")
	get_tree().quit()
