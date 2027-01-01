extends "res://tests/runden.gd"
## Kanonen, Kugeln, Vorratskiste, Lecks und das feindliche Schiff.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/gefecht.gd

var b: Battle
var s: Thing

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.big):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	b = g.battle
	await wait(0.5)
	g.save_path = ""
	s = g.big
	g._board(1, s)
	await wait(0.2)
	await _gear()
	await _fight()
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))

func _give(d: Dictionary) -> void:
	for k in d:
		g.stats[1].inv.add(k, d[k])
	g._send_inv(1)

func _supply(item: String,n:int) -> void:
	var store:Array=s.data.get("store",[]).duplicate(true)
	assert(Crate.put(store,item,n)==0)
	b._change(s,{"store":store})

func _stand(at: Vector3) -> void:
	p.deck = at
	await wait(0.3)

func _gear() -> void:
	var gun: Vector3 = ShipDeck.GUNS[2]
	await _stand(Vector3(1.1, ShipDeck.HOLD, gun.z))
	check(ShipDeck.spot(p.deck) == "gun" and ShipDeck.gun_at(p.deck) == 2, "Am Kanonenplatz")
	p._use_deck()
	check(s.data.get("guns", {}).is_empty(), "Ohne Material keine Kanone")
	_give({"powder": 40, "flint": 20, "stone": 64, "rope": 10, "wood": 20, "fish_cooked": 5})
	p._use_deck()
	check(s.data.guns.has(2) and g.bag.count("powder") == 36 and g.bag.count("stone") == 54 and g.bag.count("flint") == 18, "Kanone gebaut, Material verbraucht")
	p._use_deck()
	p.attack()
	check(b.shots.is_empty(), "Ohne Kugel kein Schuss")
	p.use()
	await _stand(ShipDeck.BENCH + Vector3(0, 0, 0.9))
	check(ShipDeck.spot(p.deck) == "bench", "An der Werkbank")
	for i in 3:
		p._use_deck()
	check(g.bag.count("ball") == 9 and g.bag.count("rope") == 7, "Neun Kugeln hergestellt")
	await _stand(ShipDeck.STORE + Vector3(0, 0, 0.9))
	check(ShipDeck.spot(p.deck) == "store", "An der Vorratskiste")
	var at := -1
	for i in Inv.PACK:
		if g.bag.item_at(i) == "fish_cooked":
			at = i
	b.srv_store("in", at)
	check(g.bag.count("fish_cooked")==5, "Essen darf nicht in die Vorratskiste")
	var old_store:Array=[]
	old_store.resize(Battle.STORE)
	old_store[0]=["fish_cooked",5]
	b._change(s,{"store":old_store})
	b.srv_store("swap",0)
	check(g.bag.slots[Inv.HAND]==["fish_cooked",5] and s.data.store[0]==null,"Altes Essen bleibt entnehmbar")
	b.srv_store("swap",7)
	check(g.bag.slots[Inv.HAND]==["fish_cooked",5] and s.data.store[7]==null,"Altes Essen kann nicht wieder eingelagert werden")
	g.srv_inv("close",0)
	check(g.bag.count("fish_cooked")==10,"Altes Essen wurde gerettet")
	b.srv_store("out", 99)
	b.srv_store("in", -4)
	var own: Inv = g.stats[1].inv
	own.add("finger", 1)
	for i in Inv.PACK:
		if own.item_at(i) == "finger":
			b.srv_store("in", i)
			own.click(i, false)
	b.srv_store("swap", 3)
	check(own.item_at(Inv.HAND) == "finger" and not s.data.store.any(func(e): return e != null and e[0] == "finger"), "Arnis Wurstfinger geht nicht in die Kiste")
	own.close()
	for i in Inv.PACK:
		if own.item_at(i)=="ball":
			b.srv_store("in",i)
	check(g.bag.count("ball")==0 and Battle.supplies(s,"ball")==9,"Kugeln liegen jetzt in Bordkiste")
	var d: Dictionary = s.data.duplicate(true)
	d.guns = {0: true, 1: true, 2: true, 3: true, 4: true, 5: true}
	g._set_data(s.id, d)

func _fight() -> void:
	# Find open sea for the ship AND the attacker's actual forward spawn arc.
	# Nearby islands previously made the single radial search flaky.
	var sea := Vector3.ZERO
	for ring in range(150, int(Isles.EDGE)-230, 50):
		for step in 36:
			var a := float(step)*TAU/36.0
			var q := Vector3(cos(a)*ring,Catalog.SHIP_Y,sin(a)*ring)
			if not b.open_sea(q) or not b.open_sea(q+Vector3(100,0,0)) or not b.open_sea(q-Vector3(100,0,0)):
				continue
			if b.open_sea(q+Vector3(0,0,180)) and b.open_sea(q+Vector3(90,0,160)) and b.open_sea(q+Vector3(-90,0,160)):
				sea=q
				break
		if sea!=Vector3.ZERO:break
	check(sea!=Vector3.ZERO,"Freier Testbereich für Piratenschiff gefunden")
	if sea==Vector3.ZERO:return
	g.cl_halt(s.id,sea,0.0)
	await wait(0.3)
	b.calm = 1e9
	await _stand(ShipDeck.HELM)
	g.srv_helm(true)
	await wait(0.2)
	_supply("ball",3)
	var before := b._balls(1,s)
	b.srv_broadside(true)
	check(b._balls(1,s)==before and b.shots.is_empty(),"Ohne Gegner keine Breitseite und kein Munitionsverbrauch")
	var r := b.attack(s)
	check(r != null, "Ein Feind greift an")
	if r == null:return
	# Der Feind liegt querab, die Breitseite muss ihn treffen
	for side in [1.0, -1.0]:
		for dist in [30.0, 60.0, 90.0]:
			for k in b.loading.keys():
				b.loading.erase(k)
			_supply("ball",3)
			r.hp = Raider.HITS
			r.wait = 99.0
			r.net_speed = 0.0
			r.net_pos = s.to_global(Vector3(side * dist, 0, 0)) * Vector3(1, 0, 1) + Vector3(0, Catalog.SHIP_Y, 0)
			r.position = r.net_pos
			r.set_physics_process(false)
			p.rotation.y = s.rotation.y - side * PI / 2
			b.srv_broadside(side < 0.0) # solo chooses the real flank, even if the request points the other way
			check([0,1,2,3,4,5].filter(func(i): return b.loading.has("%d/%d" % [s.id,i])).all(func(i): return signf(ShipDeck.GUNS[i].x)==side), "Automatisch nur die feindliche Flanke")
			var n := b.shots.size()
			for i in 200:
				r.net_pos = s.to_global(Vector3(side * dist, 0, 0)) * Vector3(1, 0, 1) + Vector3(0, Catalog.SHIP_Y, 0)
				await get_tree().physics_frame
			check(n == 3 and r.hp <= Raider.HITS - 2, "Breitseite %s auf %d m: %d von %d Treffern" % ["rechts" if side > 0 else "links", dist, Raider.HITS - r.hp, n])
	# Von Hand unter Deck, geradeaus gezielt
	g.srv_helm(false)
	await _stand(Vector3(1.1, ShipDeck.HOLD, 0.5))
	b.loading.clear()
	r.net_pos = s.to_global(Vector3(30, 0, 0)) * Vector3(1, 0, 1) + Vector3(0, Catalog.SHIP_Y, 0)
	r.position = r.net_pos
	r.hp = 1
	r.wait = 99.0
	p.rotation.y = s.rotation.y - PI / 2
	p.pitch = 0.0
	await wait(0.1)
	r.net_pos = s.to_global(Vector3(30, 0, 0)) * Vector3(1, 0, 1) + Vector3(0, Catalog.SHIP_Y, 0)
	var balls := Battle.supplies(s,"ball")
	# Das Deck neigt sich, also wie ein Spieler mit dem Blick auf dem Feind bleiben
	var way := (s.global_basis.inverse() * (r.global_position + Vector3.UP * 3.2 - s.to_global(Battle.muzzle(2)))).normalized()
	p.rotation.y = s.rotation.y + atan2(-way.x, -way.z)
	p.pitch = asin(way.y) - 0.04
	await get_tree().process_frame
	p._use_deck()
	check(p.cannon_aim == 2, "Kanonenperspektive aktiviert")
	p.cannon_yaw = -atan2(way.z,way.x)
	p.cannon_pitch = asin(way.y)
	p.fire_t = 0.0
	var gold_before: int = g.stats[1].inv.gold
	p.attack()
	check(Battle.supplies(s,"ball") == balls - 1 and b.shots.size() == 1, "Von Hand gefeuert")
	p.fire_t = 0.0
	p.attack()
	check(b.shots.size() == 1, "Nachladen dauert")
	p.use()
	check(p.cannon_aim < 0, "Kanonenperspektive verlassen")
	await wait(1.5)
	check(r.sinking > 0.0, "Der Feind sinkt")
	var loot := {}
	for e in s.data.store:
		if e != null:
			loot[e[0]] = loot.get(e[0], 0) + e[1]
	check(g.stats[1].inv.gold - gold_before >= 20 and not loot.has("gold") and loot.get("powder", 0) >= 4, "Beute in der Kiste: %s" % loot)
	await wait(15.0)
	check(b.raiders.is_empty(), "Das Wrack ist weg")
	# Ein neuer Feind schiesst zurück
	r = b.attack(s)
	var t := 0.0
	while s.data.get("leaks", []).is_empty() and t < 180.0:
		await wait(1.0)
		t += 1.0
	check(not s.data.get("leaks", []).is_empty(), "Getroffen nach %d s" % t)
	t = 0.0
	while s.data.leaks.size() < 3 and t < 240.0:
		await wait(1.0)
		t += 1.0
	check(s.data.leaks.size() >= 3, "%d Lecks nach weiteren %d s" % [s.data.leaks.size(), t])
	b._drop(r.id)
	await wait(10.0)
	var w: float = s.data.water
	check(w > 0.03 and g.ship_limit(s) < Catalog.SHIP_SPEED * 0.97, "Wasser im Schiff: %d %%, höchstens %.1f m/s" % [w * 100, g.ship_limit(s)])
	g.stats[1].inv.take("wood", 99)
	_supply("wood",20)
	var wood_stock:=Battle.supplies(s,"wood")
	var leaks: int = s.data.leaks.size()
	var damaged_hull := Battle.hull(s)
	check(damaged_hull < Battle.HULL, "Kanonen beschädigen den Rumpf")
	g._sail_to(s, s.net_pos, s.net_yaw, 4.0, 0.0)
	for i in leaks:
		var at: Vector3 = s.data.leaks[0]
		await _stand(Vector3(signf(at.x) * 1.6, ShipDeck.HOLD, at.z))
		if Battle.leak_at(s, p.deck) < 0:
			print("LECK nicht erreichbar ", at, " steht bei ", p.deck)
		p._use_deck()
	check(s.data.leaks.is_empty() and Battle.supplies(s,"wood") == wood_stock - leaks * Battle.PATCH, "Alle Lecks mit Holz geflickt")
	check(Battle.hull(s) == Battle.HULL and s.net_speed > 3.0, "Rumpf während der Fahrt repariert")
	# Drain in sheltered water: open-sea breakers can legitimately refill a
	# repaired ship (tested in wellen.gd), so the maximum-speed assertion
	# needs a deterministic, calm anchorage rather than disabling waves.
	var calm_pos:=Vector3.INF
	var calm_yaw:=0.0
	for coast_offset in range(15,51,5):
		for step in 36:
			var a:=step*TAU/36.0
			var q:Vector2=g.home.mid+Vector2.from_angle(a)*(float(g.home.form.get("radius",70.0))+coast_offset)
			var pos:=Vector3(q.x,Catalog.SHIP_Y,q.y)
			var yaw:=PI/2-a
			if Waves.open(pos.x,pos.z)==0.0 and g.ship_room(pos,yaw,s)>.2 and not g.zones.inside(pos):
				calm_pos=pos
				calm_yaw=yaw
				break
		if calm_pos.is_finite():break
	check(calm_pos.is_finite(),"Ruhiger, tiefer Ankerplatz zum Abpumpen gefunden")
	if calm_pos.is_finite():g.cl_halt(s.id,calm_pos,calm_yaw)
	w = s.data.water
	await wait(5.0)
	check(s.data.water < w, "Das Wasser läuft ab")
	await wait(46.0)
	check(s.data.water == 0.0 and g.ship_limit(s) == Catalog.SHIP_SPEED, "Trocken und wieder schnell")
	# Niemand flickt: Das Schiff sinkt
	g._halt(s)
	var plan: bool = g.has_plan(1)
	var d: Dictionary = s.data.duplicate(true)
	d.merge({"leaks": [Vector3(2.7, 2, 1.7)], "water": 0.995}, true)
	g._set_data(s.id, d)
	await wait(4.0)
	check(s.data.has("sinking") and g.ship_limit(s) == 0.0 and g.stats[1].alive, "Vollgelaufen, das Schiff sinkt")
	await wait(3.0)
	check(s.position.y < Catalog.SHIP_Y - 1.0 and p.position.y < 3.0, "Es geht mit allen an Bord unter")
	var nr := s.id
	await wait(6.0)
	check(not g.things.has(nr) and g.crew_ship(1) == null and not g.stats[1].alive and not g.aboard(1), "Schiff weg, Spieler tot")
	await wait(9.0)
	check(g.stats[1].alive and p.position.distance_to(g.spawn_point(1)) < 4.0 and g.has_plan(1) == plan, "Auf der eigenen Insel aufgewacht, die Blaupause bleibt")
