extends "res://tests/kiste.gd"

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.big):
		await get_tree().physics_frame
	g=main.game
	p=g.players[1]
	p.frozen=true
	g.save_path=""
	await wait(.3)
	have({"wood":12,"ore":3,"rope":2,"bucket_salt":1})
	craft("brine_barrel")
	check(inv().count("brine_barrel")==1 and inv().count("bucket")==1 and inv().count("wood")==0 and inv().count("bucket_salt")==0,"Rezept liefert Salzlakefass und leeren Eimer")
	var model:=Crate.brine_model()
	check(model.has_node("OpenLid") and model.has_node("SaltBrine"),"Originalfass, offener Deckel und Lake")
	model.free()
	site=_flat()
	put(site+Vector3(0,.2,1.8))
	await wait(.2)
	g.srv_place("brine_barrel",site,0.0,0,hold("brine_barrel"))
	var barrels:=only("brine_barrel")
	check(barrels.size()==1,"Fass an Land aufgestellt")
	if barrels.is_empty():
		get_tree().quit(1)
		return
	var b:Thing=barrels[0]
	have({"coconut":5,"wood":10})
	g.srv_box(b.id,"in",hold("wood"))
	check(inv().count("wood")==10,"Fass nimmt kein Holz")
	g.srv_box(b.id,"in",hold("coconut"))
	check(b.data.size()==20 and b.data[0]==["coconut",5],"Fass nimmt Lebensmittel, 20 Fächer")
	g.srv_box(b.id,"out",0)
	inv().slots[Inv.HAND]=["coconut",1]
	g.srv_box(b.id,"swap",19)
	check(b.data[19]==["coconut",1],"20. Fach nutzbar")
	var box_id:=g._spawn("box",site+Vector3(1,0,0),0)
	g.srv_box(box_id,"in",hold("coconut"))
	check(Crate.empty(g.things[box_id].data),"Normale Kiste lehnt Lebensmittel ab")
	var old:=[];old.resize(18);old[0]=["coconut",1]
	g._set_data(box_id,old)
	g.srv_box(box_id,"out",0)
	check(g.things[box_id].data[0]==null,"Alte Lebensmittel bleiben entnehmbar")
	var s:=g.big
	g._board(1,s)
	await wait(.2)
	var at:=Vector3.ZERO
	for z in range(-40,50):
		for x in [-1.6,1.6,-1.2,1.2,0.0]:
			var q:=Vector3(x,ShipDeck.HOLD,z*.1)
			if Crate.room(s,q,0,Crate.BRINE)=="":
				at=q
				break
		if at!=Vector3.ZERO:break
	p.deck=at+Vector3(-.5,0,0)
	await wait(.2)
	have({"brine_barrel":1,"coconut":2,"wood":3})
	g.srv_box_down(at,0,hold("brine_barrel"))
	var boxes:Array=s.data.get("boxes",[])
	check(boxes.size()==1,"Fass unter Deck aufgestellt")
	if not boxes.is_empty():
		var nr:int=boxes[0][0]
		g.srv_box(-nr,"in",hold("coconut"))
		var entry:Array=s.data.boxes[0]
		check(Crate.kind(entry)==Crate.BRINE and entry[3].size()==20 and entry[3][0]==["coconut",2],"Typ und Lebensmittel an Bord gespeichert")
		g.srv_box(-nr,"in",hold("wood"))
		check(inv().count("wood")==3,"Bordfass lehnt Holz ab")
		check(bytes_to_var(var_to_bytes(entry))==entry,"Fassdaten serialisierbar")
		g.srv_box(-nr,"out",0)
		g.srv_box_up(nr,false,0)
		check(s.data.boxes.is_empty() and inv().count("brine_barrel")==1,"Leeres Fass wieder einpackbar")
	_cabin(s)
	_stove(s)
	print("ERGEBNIS: ",fails," Fehler")
	get_tree().quit(mini(1,fails))


func _cabin(s: Thing) -> void:
	have({"brine_barrel":3})
	for i in Crate.CABIN_BRINE.size():
		var q:Vector3=Crate.CABIN_BRINE[i]
		var marker:=s.inside.get_node("BrineSlot%d"%i) as Node3D
		check(marker.visible,"Freier Kajütenstellplatz sichtbar")
		inv().add("coconut",4)
		p.deck=Vector3(q.x*.45,q.y,q.z)
		check(Crate.can_place_on_deck(Crate.BRINE,p.deck),"Salzlakefass in der Kapitänskajüte baubar")
		g.srv_box_down(q,0,hold("brine_barrel"))
		var boxes:Array=s.data.get("boxes",[])
		var entry:=boxes.filter(func(b):return b[1]==q)
		check(entry.size()==1,"Fass am eigenen Kajütenstellplatz")
		check(not marker.visible,"Markierung bei belegtem Fass ausgeblendet")
		if entry.is_empty():continue
		var nr:int=entry[0][0]
		check(Crate.facing(s,p.deck,(q-p.deck).normalized())==nr,"Fass vom Gang sichtbar und benutzbar")
		g.srv_box(-nr,"in",hold("coconut"))
		var k:=Crate.find(s,nr)
		check(s.data.boxes[k][3].size()==20 and s.data.boxes[k][3][0]==["coconut",4],"Kajütenfass: 20 Lebensmittelfächer")
		g.srv_box_down(q,0,hold("brine_barrel"))
		check(s.data.boxes.filter(func(b):return b[1]==q).size()==1,"Doppelt belegter Stellplatz abgelehnt")
	check(s.data.boxes.size()==2 and inv().count("brine_barrel")==1,"Genau zwei zusätzliche Fässer in der Kajüte")
	p.deck=Vector3(0,6.6,-5.55)
	check(not Crate.can_place_on_deck(Crate.BRINE,p.deck) and Crate.facing(s,p.deck,Vector3.LEFT)==0,"Oberdeck hat keinen Zugriff auf die Kajütenfässer")

func _stove(s:Thing)->void:
	var marker:=s.inside.get_node("StoveSlot") as Node3D
	check(marker.visible,"Kajütenofen markiert")
	have({"wood":10,"ore":20,"powder":5})
	craft(Crate.STOVE)
	check(inv().count(Crate.STOVE)==1 and inv().count("wood")==0 and inv().count("ore")==0 and inv().count("powder")==0,"Ofenrezept stimmt")
	p.deck=Crate.CABIN_STOVE+Vector3(0,0,1.1)
	g.srv_box_down(Crate.CABIN_STOVE,0,hold(Crate.STOVE))
	var boxes:Array=s.data.get("boxes",[])
	var ovens:=boxes.filter(func(b):return Crate.kind(b)==Crate.STOVE)
	check(ovens.size()==1 and not marker.visible,"Ofen auf seinem Stellplatz gebaut")
	if ovens.is_empty():return
	var id:int=ovens[0][0]
	have({"wood":2,"fish_raw":3,"stone":1})
	g.srv_box(-id,"in",hold("fish_raw"))
	g.srv_box(-id,"in",hold("stone"))
	var oven:Array=s.data.boxes[Crate.find(s,id)]
	check(oven[3][0]==null and oven[3][1]==["fish_raw",3] and oven[3][2]==null and inv().count("stone")==1,"Ofen nimmt nur Holz und Rohkost")
	g._fires(Crate.COOK_SECONDS)
	check(oven[3][1]==["fish_raw",3] and oven[3][2]==null,"Ohne Holz kein Braten")
	g.srv_box(-id,"in",hold("wood"))
	check(Battle.supplies(s,"wood")==0,"Brennholz ist kein Reparaturmaterial")
	g._fires(Crate.COOK_SECONDS)
	oven=s.data.boxes[Crate.find(s,id)]
	check(oven[3]==[["wood",1],["fish_raw",2],["fish_cooked",1]],"Erste Portion verbraucht genau ein Holz")
	g._fires(Crate.COOK_SECONDS)
	oven=s.data.boxes[Crate.find(s,id)]
	check(oven[3]==[null,["fish_raw",1],["fish_cooked",2]],"Holzvorrat reicht automatisch für weitere Portion")
	g._fires(Crate.COOK_SECONDS)
	check(oven[3][2]==["fish_cooked",2],"Nach Brennstoffende stoppt der Ofen")
	g.srv_box(-id,"out",2)
	check(inv().count("fish_cooked")==2,"Gebratenes Essen entnehmbar")
