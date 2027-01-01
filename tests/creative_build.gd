extends "res://tests/kiste.gd"
func _ready()->void:
	var main:=get_node("/root/Main")
	while not (main.game and main.game.ready_to_play):await get_tree().physics_frame
	g=main.game
	g.save_path=""
	p=g.players[1]
	p.frozen=true
	var pos:=Vector3.ZERO
	for i in 2000:
		var q:=g.terrain.coast_at(i*.37,-12.0-(i%24))
		q.y=Palisade.ground(g,q,0).y
		if Palisade.check(g,q,0)=="" and g.things.values().all(func(t):return t.def.has("soft") or t.def.kind=="pickup" or t.position.distance_to(q)>3.5):
			pos=q
			break
	check(pos!=Vector3.ZERO,"Ebener Bauplatz")
	if pos==Vector3.ZERO:get_tree().quit(1);return
	put(pos+Vector3(0,.15,1.5))
	await wait(.2)
	have({"wood":32,"rope":8,"ore":4})
	var before:=inv().slots.duplicate(true)
	g.srv_admin_build("h_palisade",pos,0,0)
	g.srv_admin_spawn("box",pos,0)
	check(only("h_palisade").is_empty() and only("box").is_empty() and before==inv().slots,"Ohne Adminmodus kein kostenloses Setzen")
	g.srv_place("h_palisade_gate",pos,0,0,0)
	var gates:=only("h_palisade_gate")
	check(gates.size()==1 and inv().count("wood")==16 and inv().count("rope")==4 and inv().count("ore")==2,"Spieler baut Tor gegen Material")
	if gates.is_empty():get_tree().quit(1);return
	var gate:Thing=gates[0]
	await wait(.2)
	check(gate.door_shape!=null and not gate.door_shape.disabled,"Geschlossenes Tor blockiert Durchgang")
	g.srv_use(gate.id,0)
	await wait(.2)
	check(gate.door_open() and gate.door_shape.disabled,"E öffnet Tor und Durchgang")
	g.srv_use(gate.id,0)
	await wait(.2)
	check(not gate.door_open() and not gate.door_shape.disabled,"E schließt Tor")
	g.srv_admin_mode(true)
	var panel:AdminPanel=main.hud.admin_panel
	panel.open(false)
	check(panel.tabs.get_tab_count()>=7 and panel.valid_asset("palm") and panel.valid_asset("box"),"Kreativinventar zeigt Natur und Kisten")
	panel.assign(0,"navy_watchtower")
	panel.assign(8,"h_palisade")
	panel.select_slot(8)
	check(panel.selected=="h_palisade" and panel.slots[0]=="navy_watchtower","Schnellleiste getrennt belegt und ausgewählt")
	panel.open(true)
	check(panel.tabs.get_tab_count()==3 and panel.tabs.get_child(1).name=="Marine","Admin-Baumenü enthält Marine")
	var original:=inv().slots.duplicate(true)
	g.srv_admin_remove("thing",gate.id)
	g.srv_admin_build("h_palisade",pos,0,0)
	check(only("h_palisade").size()==1 and inv().slots==original,"Admin baut ohne Material")
	g.srv_admin_build("h_palisade_gate",pos,0,0)
	check(only("h_palisade_gate").is_empty(),"Überlappende Palisaden werden abgewiesen")
	var fence:Thing=only("h_palisade")[0]
	g.srv_admin_remove("thing",fence.id)
	g.srv_admin_spawn("box",pos,0)
	check(only("box").size()==1 and only("box")[0].data.size()==Crate.SLOTS,"Kreativ-Kiste ist funktionstüchtig")
	g.srv_admin_spawn("unsupported",pos,0)
	check(inv().slots==original,"Unbekannte Assets ändern Inventar nicht")
	panel.close()
	g.srv_admin_mode(false)
	await wait(.2)
	check(not panel.hotbar.visible and inv().slots==original,"Normales Inventar unverändert zurück")
	_mine_fence()
	_slope_fence()
	print("ERGEBNIS: ",fails," Fehler")
	get_tree().quit(mini(1,fails))


func _mine_fence() -> void:
	var t := g.terrain
	var yaw: float = t.mine.yaw
	have({"wood": 52, "rope": 10, "ore": 2})
	for e in [[Vector3(0,0,3),0.0,"h_palisade_gate"],
			[Vector3(-1.5,0,4.5),PI/2,"h_palisade"],
			[Vector3(1.5,0,4.5),PI/2,"h_palisade"],
			[Vector3(0,0,6),0.0,"h_palisade"]]:
		var q := t.mine_spot(e[0])
		var angle: float = yaw + e[1]
		q.y = Palisade.ground(g,q,angle).y
		put(q + Vector3.UP)
		check(t.at_mouth(q.x,q.z,1.5), "Bauplatz im bisherigen Stollen-Sperrbereich")
		var why := g.check_place(e[2],q,angle,0,p.net_pos)
		check(why == "", "Palisade am Stollen erlaubt: " + why)
		g.srv_place(e[2],q,angle,0,0)
	check(only("h_palisade").size()==3 and only("h_palisade_gate").size()==1,"Geschlossener Zaun mit Tor am Stollen")
	var inside:=t.mine_spot(Vector3(0,0,-10))
	check(g.check_place("h_palisade",inside,yaw,0,inside)!="","Im unterirdischen Gang weiterhin kein Zaun")
	var mouth:=t.mine_spot(Vector3(0,0,4.5))
	check(g.check_place("h_floor",mouth,yaw,0,mouth)!="","Andere Gebäude am Mineneingang weiterhin gesperrt")


func _slope_fence() -> void:
	var pos:=Vector3.ZERO
	for i in 2000:
		var q:=g.terrain.coast_at(i*.37,-12.0-(i%24))
		var h:=Palisade.ground(g,q,0)
		q.y=h.y
		if h.y-h.x>.45 and h.y-h.x<2.0 and g.check_place("h_palisade",q,0,0,q)=="":
			pos=q
			break
	check(pos!=Vector3.ZERO,"Unebener Bauplatz mit über 45 cm Höhenunterschied")
	if pos==Vector3.ZERO:return
	have({"wood":32,"rope":8,"ore":4})
	put(pos+Vector3.UP)
	g.srv_place("h_palisade_gate",pos,0,0,0)
	var gates:=only("h_palisade_gate").filter(func(t):return t.position.distance_to(pos)<.1)
	check(gates.size()==1,"Tor auch am Hang baubar")
	if gates.is_empty():return
	var gate:Thing=gates[0]
	check(gate.data is Dictionary and not gate.data.get("earth_fill",PackedVector3Array()).is_empty(),"Lokaler Erdausgleich gespeichert")
	if not gate.data is Dictionary:return
	var faces:PackedVector3Array=gate.data.earth_fill
	check(faces.size()%3==0 and gate.find_children("*","CollisionShape3D",true,false).any(func(c):return c.shape is ConcavePolygonShape3D),"Erdfundament mit Kollision")
	g.srv_use(gate.id,0)
	check(gate.door_open() and gate.data.earth_fill==faces,"Tor öffnet ohne Verlust des Erdfundaments")
	g.srv_use(gate.id,0)
	check(not gate.door_open() and bytes_to_var(var_to_bytes(gate.data))==gate.data,"Tor schließt und Fundament bleibt serialisierbar")
