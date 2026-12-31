extends Node
## One actual dedicated server and four independent ENet clients.
var g:Game
var main:Node
var p:Player
var failures:=0
func wait(s:float)->void:
	await get_tree().create_timer(s,true,false,true).timeout
func until(fn:Callable,seconds:float=35)->bool:
	var end:=Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec()<end:
		if fn.call():return true
		await wait(.10)
	return false
func check(ok:bool,what:String)->bool:
	print(("ok " if ok else "FEHLER ")+Cfg.player_name+": "+what)
	if not ok:failures+=1
	return ok
func quit()->void:
	print("ERGEBNIS ",Cfg.player_name,": ",failures)
	get_tree().quit(int(failures>0))
func _ready()->void:
	main=get_node("/root/Main")
	if DisplayServer.get_name()!="headless":RenderingServer.render_loop_enabled=false
	Cfg.pid="poker-test-"+Cfg.player_name
	if not Net.dedicated:
		Cfg.look={"model":"dwarf" if Cfg.player_name=="B" else ("barbarian" if Cfg.player_name=="C" else "pirate"),"hat":"own","tone":0,"vest":0}
	if Net.dedicated:
		await server_test()
	else:
		await client_test()
func server_test()->void:
	if not check(await until(func():return main.game and main.game.roster.size()==4,75),"four independent clients joined"):return quit()
	g=main.game
	var t:Terrain=g.isles.back()
	var a:=0
	for id in g.roster:
		if g.roster[id].name=="A":a=id
		g.stats[id].inv.add("gold",30)
		g._send_inv(id)
		g._put(id,Vector3(t.mid.x,4,t.mid.y+17))
		g.stats[id].hp=100
		g.stats[id].hunger=100
		g.stats[id].thirst=100
	g.ranks[a]="admin"
	g._one(a,"cl_harbor_admin",[true])
	g._watch()
	if not check(await until(func():return t.state==Terrain.AWAKE and g.waiting.is_empty(),40),"neutral harbor streamed"):return quit()
	if not check(await until(func():return g.poker.hand.get("phase","")=="play",50),"all four accepted and ante collected"):return quit()
	check(g.poker.hand.ids.size()==4 and g.poker.hand.pockets.size()==4,"four private hands on server")
	var cards:Array=g.poker.hand.deck.duplicate()
	for pocket in g.poker.hand.pockets.values():cards.append_array(pocket)
	var unique:={}
	for c in cards:unique[c]=true
	check(unique.size()==52 and cards.size()==52,"no repeated cards")
	check(g.poker.escrow().size()==4,"restart escrow contains all four accounts")
	if not check(await until(func():return not g.poker.result.is_empty(),70),"hand settled"):return quit()
	var total:=0
	for id in g.stats:total+=g.poker._balance(id)
	for pid in g.known:
		if not g.stats.values().any(func(s):return s.pid==pid):
			var old:Dictionary=g.known[pid]
			total+=int(old.get("wallet",0))+Inv.new(old.slots,true).count("gold")+int(old.get("poker_credit",0))
	check(total==120,"all Gold conserved after payout: "+str(total))
	check(g.poker.result.pot==35,"four antes and legal raise/calls, folded player's stake remains")
	check(await until(func():return g.poker.seats.is_empty(),15),"all seats released after hand")
	# The graphical client may still be rendering its screenshot on software GL.
	# Keep ENet alive until every client has checked the final seat release.
	check(await until(func():return g.roster.is_empty(),60),"all clients confirmed final state and disconnected")
	quit()
func client_test()->void:
	if not check(await until(func():return main.game and main.game.ready_to_play and main.game.players.has(main.game.me),70),"joined"):return quit()
	g=main.game
	p=g.players[g.me]
	p.frozen=true
	p.set_physics_process(false)
	var tick:=Timer.new()
	tick.timeout.connect(func():
		if is_instance_valid(g) and is_instance_valid(p):g.srv_state.rpc_id(1,p.position,p.rotation.y,0.0,0,0))
	add_child(tick)
	tick.start(.05)
	if not check(await until(func():return g.roster.size()==4 and g.bag.count("gold")==30 and g.neutral_at(p.position),70),"server seeded gold and moved player"):return quit()
	var t:Terrain=g.isles.back()
	if not check(await until(func():return t.state==Terrain.AWAKE and g.bar_tables.has(4) and g.things.values().any(func(o):return o.type=="h_pier" and g.neutral_at(o.position)),40),"harbor assets received"):return quit()
	var who:=Cfg.player_name
	var barrier:=Vector3(t.mid.x,4,t.mid.y+14)
	p.position=barrier
	if not check(await until(func():return g.players.values().all(func(o):return o==p or o.net_pos.distance_to(barrier)<2.0),40),"all clients loaded harbor"):return quit()
	if who=="A":
		check(g.is_admin(),"admin rank was communicated")
		g.srv_admin_mode.rpc_id(1,true)
		check(await until(func():return g.admin_mode,5),"admin mode enabled over RPC")
		g.srv_admin_fly.rpc_id(1,true)
		check(await until(func():return p.admin_flying,5),"parrot flight enabled over RPC")
		await wait(6.0)
		g.srv_admin_mode.rpc_id(1,false)
		check(await until(func():return not p.admin_flying and not g.admin_mode,8),"admin and flight disabled over RPC")
	else:
		g.srv_admin_mode.rpc_id(1,true)
		g.srv_admin_fly.rpc_id(1,true)
		await wait(.7)
		check(not g.is_admin() and not p.admin_flying and not g.admin_mode,"unauthorized admin RPC rejected")
		var admin_id:=0
		for id in g.roster:
			if g.roster[id].name=="A":admin_id=id
		check(await until(func():return g.players[admin_id].admin_flying,8),"other player's parrot visible in network state")
		check(await until(func():return not g.players[admin_id].admin_flying,8),"other player's original form restored")
	p.position=g.poker.center(4)+Vector3(0,0,1.8)
	await wait(.5)
	var seat:="ABCD".find(who)
	g.srv_poker_seat.rpc_id(1,4,seat)
	if not check(await until(func():return g.poker_seats.has(g.me) and not g.poker_view.is_empty(),10),"seated at table"):return quit()
	if not check(await until(func():return g.poker_seats.size()==4 and g.poker_view.players.size()==4,15),"all four occupy distinct seats"):return quit()
	if who=="A":
		g.srv_poker_invite.rpc_id(1,5)
	else:
		if not check(await until(func():return g.poker_view.get("phase","")=="invite",10),"invitation received"):return quit()
		g.srv_poker_answer.rpc_id(1,g.poker_view.round,true)
	if not check(await until(func():return g.poker_view.get("phase","")=="play",10),"hand started"):return quit()
	check(g.poker_view.cards.size()==2 and not g.poker_view.has("pockets") and not g.poker_view.has("deck"),"only own cards sent")
	check(g.poker_view.balance==25,"ante deducted")
	# Wrong turn and stale token are ignored. D leaves after ante; the rest raise once then check.
	g.srv_poker_act.rpc_id(1,g.poker_view.round,g.poker_view.turn_no-1,"raise")
	if who=="D":
		g.srv_poker_leave.rpc_id(1)
		check(await until(func():return not g.poker_seats.has(g.me),8),"fold/leave restores normal control")
		check(g.bag.count("gold")==25,"forfeited the ante")
		check(await until(func():return g.poker_seats.is_empty(),75),"other players completed hand")
		return quit()
	var acted:=-1
	var raised:=false
	var last_street:=-1
	var end:=Time.get_ticks_msec()+60000
	while Time.get_ticks_msec()<end:
		var v:Dictionary=g.poker_view
		if v.get("phase","")=="result":
			check(v.board.size()==5 and v.pot==35,"showdown with five public cards; expected pot")
			if DisplayServer.get_name()!="headless":
				RenderingServer.render_loop_enabled=true
				await RenderingServer.frame_post_draw
				var shot:=get_viewport().get_texture().get_image()
				check(shot!=null and not shot.is_empty() and main.hud.poker_panel.visible,"rendered poker view and UI")
				if Net.args.has("shot"):shot.save_png(Net.args["shot"])
				RenderingServer.render_loop_enabled=false
			check(v.revealed.size()==3,"folded hand stays hidden")
			check(await until(func():return is_instance_valid(g) and not g.poker_seats.has(g.me),25),"automatic return to normal view")
			return quit()
		if v.get("phase","")=="play":
			last_street=maxi(last_street,v.street)
			if v.turn==g.me and v.turn_no!=acted and not g.poker_seats.values().any(func(s):return s==[4,3]):
				acted=v.turn_no
				var action:="raise" if v.street==0 and v.raise and who=="A" and not raised else "call"
				raised=raised or action=="raise"
				g.srv_poker_act.rpc_id(1,v.round,v.turn_no,action)
		await wait(.15)
	check(false,"showdown timed out, street "+str(last_street))
	quit()
