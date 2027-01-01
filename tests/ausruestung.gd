extends Node
func _key(k:Key) -> void:
	var e:=InputEventKey.new()
	e.physical_keycode=k
	e.keycode=k
	e.pressed=true
	Input.parse_input_event(e)
	await get_tree().process_frame
	e=InputEventKey.new()
	e.physical_keycode=k
	e.keycode=k
	e.pressed=false
	Input.parse_input_event(e)
	await get_tree().process_frame

func _ready() -> void:
	if Net.args.has("out"):
		RenderingServer.render_loop_enabled=false
	var main:=get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.players.has(1)):
		await get_tree().physics_frame
	var g:Game=main.game
	g.save_path=""
	var p:Player=g.players[1]
	var hud:Hud=main.hud
	var inv:Inv=g.stats[1].inv
	for item in ["saber","pick","shovel"]:
		inv.add(item,1)
	for item in ["wood","ball","rope","coconut","stone"]:
		inv.add(item,12)
	g._send_inv(1)
	var slots:=[Inv.EQUIP,Inv.EQUIP+1,Inv.EQUIP+2,Inv.EQUIP+3]
	# The hotbar must be unaffected by empty/unassigned number keys.
	p.select(5)
	for k in range(9):
		p.select_shortcut(k)
		assert(p.sel==5)
	# Same server RPC the graphical inventory uses.
	for item in ["saber","pistol","pick","shovel"]:
		var i:=range(Inv.PACK).filter(func(j):return inv.item_at(j)==item)[0] as int
		g.srv_inv("equip",i)
	assert(inv.item_at(slots[0])=="saber" and inv.item_at(slots[1])=="pistol")
	assert(inv.item_at(slots[2])=="pick" and inv.item_at(slots[3])=="shovel")
	assert(inv.count("pistol")==1 and inv.count("pick")==1)
	# Wrong type rejected with no loss.
	var i:int=range(Inv.PACK).filter(func(j):return inv.item_at(j)=="wood")[0]
	g.srv_inv("left",i)
	g.srv_inv("left",slots[0])
	assert(inv.item_at(Inv.HAND)=="wood" and inv.item_at(slots[0])=="saber")
	g.srv_inv("close",0)
	var saved:=Inv.new(inv.slots.duplicate(true),true)
	assert(saved.item_at(slots[0])=="saber" and saved.item_at(slots[3])=="shovel")
	for k in 4:
		p.select_shortcut(k)
		assert(p.sel==slots[k])
	p.select(slots[0])
	for k in range(4,9):
		p.select_shortcut(k)
		assert(p.sel==slots[0])
	p._wheel(1)
	assert(p.sel==0)
	p._wheel(-1)
	assert(p.sel==Inv.BAR-1)
	p._wheel(1)
	assert(p.sel==0)
	p.select_shortcut(0)
	assert(p.item()=="saber" and g._held(1,slots[0])=="saber")
	assert(g._held(1,Inv.HAND)=="")
	# A backpack is craftable, adds exactly ten storage slots and cannot be
	# unequipped (including through drop RPC) until every bonus slot is empty.
	var backpack:=Inv.new()
	backpack.add("leather",8)
	backpack.add("rope",3)
	var recipe:=Catalog.RECIPES.find(Catalog.RECIPES.filter(func(r):return r.out=="leather_backpack")[0])
	assert(backpack.craft(recipe)==1)
	var bi:int=range(Inv.PACK).filter(func(j):return backpack.item_at(j)=="leather_backpack")[0]
	assert(backpack.storage_slots().size()==36)
	backpack.equip_quick(bi)
	assert(backpack.has_backpack() and backpack.storage_slots().size()==46)
	assert(backpack.add("wood",64*46)==0)
	assert(backpack.add("wood",1)==1)
	backpack.click(Inv.BACKPACK,false)
	backpack.equip_quick(Inv.BACKPACK)
	assert(backpack.has_backpack())
	var restored:=Inv.new(backpack.slots,true)
	assert(restored.has_backpack() and restored.count("wood")==64*46)
	restored.take("wood",64*10)
	assert(not restored.extra_occupied())
	restored.click(Inv.BACKPACK,false)
	assert(not restored.has_backpack() and restored.item_at(Inv.HAND)=="leather_backpack")
	var ruins:=g.things.values().filter(func(o):return o.type=="abandoned_house")
	assert(ruins.size()==1,"Exactly one ruin on fresh home island")
	var ruin:Thing=ruins[0]
	p.position=ruin.position+Vector3(0,0,4)
	p.net_pos=p.position
	var wood_before:=inv.count("wood")
	g.stats[1].hit_t=0.0
	g.srv_hit(ruin.id,Inv.EQUIP)
	assert(ruin.hp==8.0)
	var rid:=ruin.id
	for hit in 8:
		g.stats[1].hit_t=0.0
		g.srv_hit(rid,Inv.EQUIP+2)
	assert(not g.things.has(rid) and inv.count("wood")==wood_before+24)
	assert(g.terrain.pack().ruin_revision==1)
	inv.take("wood",24)
	var ship:Thing=g.crew_ship(g.crew_of(1))
	if Net.args.has("schiff"):
		for j in 120:
			if ship!=null:
				break
			await get_tree().physics_frame
			ship=g.crew_ship(g.crew_of(1))
		assert(ship!=null)
	if ship:
		var store:=[];store.resize(Battle.STORE)
		g.battle._change(ship,{"store":store,"boxes":[]})
		assert(g.bag.count("ball")>0 and Battle.supplies(ship,"ball")==0 and not g.battle._take_ball(1,ship))
		assert(g.bag.count("wood")>0 and Battle.spend_supply(ship,"wood",2).is_empty())
		store[0]=["ball",3]
		var box_store:=[];box_store.resize(Crate.SLOTS);box_store[0]=["wood",6]
		g.battle._change(ship,{"store":store,"boxes":[[1,Vector3.ZERO,0.0,box_store]]})
		assert(g.battle._take_ball(1,ship) and Battle.supplies(ship,"ball")==2 and inv.count("ball")==12)
		var stock:=Battle.spend_supply(ship,"wood",2)
		g.battle._change(ship,stock)
		assert(Battle.supplies(ship,"wood")==4 and inv.count("wood")==12)
		# no fixture crate should remain in the game view
		g.battle._change(ship,{"boxes":[]})
	if hud:
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
		await _key(KEY_C)
		assert(hud.bag.visible and hud.equipment_mode and hud.equipment_column.visible)
		assert(hud.equipment_names[0].text=="Säbel")
		for k in 4:
			var cap := hud.equipment_column.find_child("GearKey%d" % (k+1),true,false) as PanelContainer
			assert(cap!=null and cap.get_child(0).text==str(k+1))
		var out:String=Net.args.get("out","")
		if out!="":
			RenderingServer.render_loop_enabled=true
			for j in 8:
				await get_tree().process_frame
			DirAccess.make_dir_recursive_absolute(out)
			var image:=get_viewport().get_texture().get_image()
			assert(image.save_png(out+"/Ausruestungsmenue_0.20.3_Ingame.png")==OK)
			RenderingServer.render_loop_enabled=false
		await _key(KEY_C)
		assert(not hud.bag.visible)
		if DisplayServer.get_name()=="headless":
			p.select_shortcut(2)
		else:
			await _key(KEY_3)
		assert(p.sel==Inv.EQUIP+2 and p.item()=="pick")
		if DisplayServer.get_name()!="headless":
			await _key(KEY_KP_4)
			assert(p.sel==Inv.EQUIP+3 and p.item()=="shovel")
			await _key(KEY_KP_1)
			assert(p.sel==Inv.EQUIP and p.item()=="saber")
		await _key(KEY_ESCAPE)
		assert(hud.pause.visible)
		var control:=hud.pause.find_children("*","Button",true,false).filter(func(b):return b.text=="Steuerung")
		assert(control.size()==1)
		control[0].pressed.emit()
		assert(hud.help.visible and not hud.pause.visible)
	# Unequip and save round trip; gear is not duplicated.
	g.srv_inv("equip",slots[2])
	assert(inv.item_at(slots[2])=="" and inv.count("pick")==1)
	p.select(6)
	p.select_shortcut(2)
	assert(p.sel==6)
	print("Ausrüstung: RPC, Kategorien, vier Tasten, UI, Spielstand und Bordvorräte bestanden")
	get_tree().quit()
