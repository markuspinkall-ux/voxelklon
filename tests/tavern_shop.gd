extends "res://tests/runden.gd"

func _ready()->void:
	var main:=get_node("/root/Main")
	while not (main.game and main.game.ready_to_play):await get_tree().physics_frame
	g=main.game
	g.save_path=""
	p=g.players[g.me]
	p.frozen=true
	var island:Terrain=g.isles.back()
	put(Vector3(island.mid.x,4,island.mid.y+8))
	g._watch()
	for i in 2000:
		if island.state==Terrain.AWAKE and not g.bar_counters.is_empty() and g.waiting.is_empty():break
		await get_tree().physics_frame
	check(not g.bar_counters.is_empty(),"Bartresen verfügbar")
	if g.bar_counters.is_empty():
		get_tree().quit(1)
		return
	var counter:Thing=g.bar_counters.values()[0]
	put(counter.to_global(Vector3(0,.1,1.35)))
	await wait(.2)
	check(g.tavern_near(p.net_pos),"Kaufreichweite vor dem Tresen")
	inv().slots.fill(null)
	inv().add("gold",15)
	g._send_inv(1)
	g.srv_tavern_buy("beer")
	g.srv_tavern_buy("wine")
	g.srv_tavern_buy("rum")
	check(inv().count("gold")==6 and inv().count("beer")==1 and inv().count("wine")==1 and inv().count("rum")==1,"Kauf der drei Getränke für 2, 3 und 4 Gold")
	g.srv_tavern_buy("wood")
	check(inv().count("gold")==6 and inv().count("wood")==0,"Kein unerlaubtes Item erwerbbar")
	put(counter.to_global(Vector3(0,.1,10)))
	g.srv_tavern_buy("beer")
	check(inv().count("beer")==1 and inv().count("gold")==6,"Fernkauf abgelehnt")
	put(counter.to_global(Vector3(0,.1,1.35)))
	inv().take("gold",5)
	g.srv_tavern_buy("beer")
	check(inv().count("gold")==1 and inv().count("beer")==1,"Kauf ohne genügend Gold abgelehnt")
	var s:Dictionary=g.stats[1]
	s.thirst=20.0;s.hunger=20.0
	g.srv_eat(hold("beer"))
	check(s.thirst>=39.9 and s.hunger>=24.9 and p.drunk_total==2.0,"Bier wirkt zwei Sekunden")
	p.drunk=0
	g.srv_eat(hold("wine"))
	check(p.drunk_total==4.0,"Wein wirkt vier Sekunden")
	p.drunk=0
	g.srv_eat(hold("rum"))
	check(p.drunk_total==6.0,"Rum wirkt sechs Sekunden")
	check(inv().count("rum")==0,"Getränke verbraucht")
	if DisplayServer.get_name()!="headless":
		inv().add("gold",12);g._send_inv(1)
		main.hud.tavern_panel.open()
		check(main.hud.tavern_panel.visible,"Getränkedialog geöffnet")
		main.hud.tavern_panel.close()
	print("ERGEBNIS: ",fails," Fehler")
	get_tree().quit(mini(1,fails))
