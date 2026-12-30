extends Node
func _ready()->void:
	RenderingServer.render_loop_enabled=false
	var main:=get_node("/root/Main")
	while not (main.game and main.game.ready_to_play):await get_tree().process_frame
	var g:Game=main.game
	g.save_path=""
	var p:Player=g.players[g.me]
	p.frozen=true
	var t:Terrain=g.isles.back()
	p.position=Vector3(t.mid.x,4,t.mid.y+10)
	p.net_pos=p.position
	g._watch()
	for i in 2000:
		if t.state==Terrain.AWAKE and g.bar_tables.has(4) and g.waiting.is_empty():break
		await get_tree().physics_frame
	assert(g.bar_tables.has(4))
	p.position=g.poker.seat_at(4,0)
	p.net_pos=p.position
	g.srv_poker_seat(4,0)
	var info:={"phase":"play","players":[{"id":1,"name":"Kapitän","seat":0},{"id":42,"name":"Bootsmann","seat":1},{"id":43,"name":"Freibeuter","seat":2},{"id":44,"name":"Seebär","seat":3}],"balance":25,"round":1,"stake":5,"until":35.0,"board":[8,17,38],"cards":[0,51],"pot":20,"folded":[],"paid":{1:5,42:5,43:5,44:5},"street":1,"turn":1,"turn_no":3,"call":0,"raise":true}
	g.cl_poker_view(info)
	await get_tree().process_frame
	await get_tree().process_frame
	var panel:PokerPanel=main.hud.poker_panel
	assert(panel.visible and panel.size.y<410 and panel.global_position.y>250,"Poker panel occupies only lower portion")
	if DisplayServer.get_name()!="headless":
		RenderingServer.render_loop_enabled=true
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(Net.args.get("shot","/tmp/poker-ui-final.png"))
	print("POKER VIEW: panel fits lower viewport")
	get_tree().quit()
