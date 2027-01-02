extends "res://tests/runden.gd"
## Verify the prepared user models, authoritative reward upgrade, and intact
## deck/cargo contract. Rendering and clipping are verified separately in CI.
func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.big):
		await get_tree().physics_frame
	g=main.game
	g.save_path=""
	p=g.players[1]
	var ship_:Thing=g.big
	var c:int=g.stats[1].crew
	var v:Variant=ShipVariant.create(ShipVariant.START)
	var w:Variant=ShipVariant.create(ShipVariant.REWARD)
	check(v is Node3D and w is Node3D,"Beide neuen Schiffsmodelle importiert")
	if v and w:
		for root:Node3D in [v,w]:
			var shells:=0
			var sails:=0
			for mesh:MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
				shells+=int(String(mesh.name).begins_with("Shell_"))
				sails+=int(mesh.has_meta("sail_rest"))
			check(shells>0 and sails>0,"Rumpf und bewegliche Segel für "+str(root.get_meta("variant")))
			var open_sails:=root.find_children("*","MeshInstance3D",true,false).filter(func(m):return m.has_meta("sail_rest"))
			var open_sizes:=open_sails.map(func(m):return m.get_aabb().size.y*m.scale.y)
			check(open_sizes.all(func(n):return n>1.0),"Gesetzte Segel wirklich entfaltet")
			ShipVariant.trim(root,1.0,1.0)
			for i in open_sails.size():
				check(open_sails[i].scale.y*open_sails[i].get_aabb().size.y<open_sizes[i]*.15,"Segel eingeholt")
			ShipVariant.trim(root,0.0,0.0)
			for i in open_sails.size():
				check(open_sails[i].visible and is_equal_approx(open_sails[i].scale.y*open_sails[i].get_aabb().size.y,open_sizes[i]),"Segel wieder vollständig gesetzt")
			var ghost:=StandardMaterial3D.new()
			ShipVariant.show_stage(root,0,ghost)
			ShipVariant.show_stage(root,5,ghost)
			check(root.find_children("*","MeshInstance3D",true,false).all(func(m):return m.material_override!=ghost),"Bauphase stellt Originalmaterial wieder her")
			root.free()
	check(ship_.model.find_child("hull",true,false)==null and ship_.model.find_child("deck",true,false)==null and ship_.model.find_child("mast",true,false)==null,"Keine alte Schiffsgeometrie mehr im Spielerschiff")
	check(ship_.wheel!=null and ship_.wheel.get_parent().name=="VariantDeck","Eigenes Steuerrad und festes Gestell")
	var ground:Vector3=g.home.coast_at(.7,-7.0)
	put(ground+Vector3.UP*.1)
	var sea:Vector3=g.home.coast_at(.7,12.0)
	sea.y=Catalog.SHIP_Y
	g.cl_halt(ship_.id,sea,0.0)
	await wait(.2)
	var tid:int=g._spawn("desk",ground+Vector3(1,0,0),0.0,0,1.0,true,c)
	var table:Thing=g.things[tid]
	check(g.apply_voc_plan(1,table)!="","Ohne Megalodon-Sieg keine VOC-Blaupause")
	g.crews[c]["megalodon_blueprint_unlocked"]=true
	check(g.apply_voc_plan(1,table)!="","Umbau ohne Holz und Seile abgelehnt")
	var inv_:Inv=g.stats[1].inv
	for key in ShipVariant.UPGRADE_COST:
		inv_.add(key,ShipVariant.UPGRADE_COST[key])
	var old:Dictionary=ship_.data.duplicate(true)
	old["guns"]={0:true,3:true}
	old["store"]=[["ball",12],["wood",8]]
	var brine:Array=[]
	brine.resize(Crate.BRINE_SLOTS)
	old["boxes"]=[[12,Crate.CABIN_BRINE[0],0.0,brine,Crate.BRINE]]
	old["water"]=0.0
	old["leaks"]=[]
	g._set_data(ship_.id,old)
	var why:=g.apply_voc_plan(1,table)
	check(why=="","VOC-Umbau: "+why)
	check(ShipVariant.kind(ship_.data)==ShipVariant.REWARD,"Neuer Typ serverseitig gespeichert")
	check(ship_.data.guns==old.guns and ship_.data.store==old.store and ship_.data.boxes==old.boxes,"Kanonen, Bordvorräte und Kajüte erhalten")
	check(g.crew_list()[c].megalodon_blueprint_unlocked and g.crew_list()[c].ship_variant_plan==ShipVariant.REWARD,"Blaupause an Multiplayer-Clients übertragen")
	check(g._thing_list().any(func(e):return e[0]==ship_.id and e[6].get("variant")==ShipVariant.REWARD),"Schiffstyp im Speicherformat")
	check(g.apply_voc_plan(1,table)!="","Kein doppelter Umbau")
	g._board(1,ship_)
	await wait(.2)
	check(g.ship_of(1)==ship_ and ShipDeck.spot(ShipDeck.HELM)=="helm","An Bord und Steuerposition")
	check(ShipDeck.gun_at(ShipDeck.GUNS[0])==0 and Crate.CABIN_BRINE.size()==2,"Kanonen und zwei Fässerplätze")
	check(ship_.model.get_children().filter(func(n):return n.name=="VariantExterior").size()==1,"Nur eine Schiffsvariante nach Umbau")
	p.deck=ShipDeck.NEST
	ship_.net_speed=0.0
	if not ship_.data.get("sails",true):g.srv_sails()
	g.srv_sails()
	check(not ship_.data.sails,"F holt Segel ein")
	for i in 12:ship_._sail(.2)
	check(ship_.reef>.99 and ship_.furl>.99,"Eingeholte Segel synchronisiert")
	g.srv_sails()
	check(ship_.data.sails,"F setzt Segel erneut")
	for i in 12:ship_._sail(.2)
	check(ship_.reef<.01 and ship_.furl<.01,"Auch bei Stillstand und im Ausguck vollständig gesetzt")
	print("ERGEBNIS: %s" % ("alles bestanden" if fails==0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails,1))
