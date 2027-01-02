extends "res://tests/runden.gd"
func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.big):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	g.save_path = ""
	g.battle.calm = 1e9
	for i in 12:
		var w := i * 77 + 1000
		var isles := [[Vector2.ZERO, 70.0]] + Isles.plan(w).map(func(f): return [f.mid, f.radius])
		var plan := Zones.plan(w, isles)
		check(plan.size() == 2, "Zwei Arenen in Welt %d" % w)
		if plan.size() != 2:
			continue
		check(plan[0].mid.distance_to(plan[1].mid) >= plan[0].r + plan[1].r + 120.0, "Arenen getrennt")
		check(isles.all(func(e): return e[0].distance_to(plan[1].mid) >= e[1] + plan[1].r + Zones.SHORE), "Megalodonriff auf offener See")
	if g.zones.list.size() != 2:
		get_tree().quit(1)
		return
	var z: Dictionary = g.zones.list[1]
	var far := Vector2(150, -220)
	var marker := Chart.arena_marker(far, 80.0)
	check(is_equal_approx(marker.length(), 67.0) and marker.normalized().is_equal_approx(far.normalized()), "Megalodon-Kompassmarker auch ausserhalb des Radars")
	check(Chart.arena_marker(Vector2(12, 9), 80.0) == Vector2(12, 9), "Nahe Arenamarkierung bleibt an ihrer Position")
	check(Zones.RING_RANGE > 1500.0, "Rote Arenagrenze aus grösserer Entfernung sichtbar")
	var s: Thing = g.big
	g._board(1,s)
	var d: Dictionary = s.data.duplicate(true)
	d.merge({"guns": {0:true,1:true,2:true,3:true,4:true,5:true}, "store": [["ball",200],["wood",60]], "leaks": [], "water":0.0},true)
	g._set_data(s.id,d)
	g.cl_halt(s.id,Vector3(z.mid.x+z.r+20,Catalog.SHIP_Y,z.mid.y),-PI/2)
	await wait(.2)
	g.zones.srv_enter(1)
	check(g.zones.beasts.has(1), "Zweite Arena betretbar")
	if not g.zones.beasts.has(1):
		get_tree().quit(1)
		return
	g.cl_halt(s.id,Vector3(z.mid.x,Catalog.SHIP_Y,z.mid.y),0)
	var m: Megalodon = g.zones.beasts[1]
	var hull := Battle.hull(s)
	for i in 60:
		await wait(0.5)
		if Battle.hull(s)<hull:break
	check(Battle.hull(s)<hull and not s.data.leaks.is_empty(),"Biss beschädigt Rumpf und verursacht Leck")
	check(m.struck(m.net_pos+Vector3.UP) and not m.struck(m.net_pos+Vector3(50,0,50)),"Trefferzone am Körper")
	# Real projectiles through the existing solo broadside.
	g.zones.set_physics_process(false)
	m.net_pos = s.to_global(Vector3(38,0,0)) * Vector3(1,0,1)
	m.position = m.net_pos
	m.net_speed = 0
	m.net_yaw = -PI/2
	m.rotation.y = m.net_yaw
	var before := m.hp
	g.battle._solo_volley(1,s)
	await wait(2.0)
	check(m.hp < before,"Echte Kanonenkugeln aus der Breitseite treffen")
	g.zones.set_physics_process(true)
	var hp := m.hp
	g.battle._hit(m,m.position, -999)
	check(m.hp == hp, "Nicht zugewiesene Treffer zählen nicht")
	check(g.battle._targets(s).has(m), "Kanonen erkennen Megalodon")
	for i in hp:
		g.battle._hit(m,m.position,s.id)
	check(m.hp == 0 and g.zones.state[1].won and g.crews[s.crew].get("megalodon_blueprint_unlocked",false),"Sieg und Freischaltungsvermerk")
	check(not g.zones.state[0].won, "Krakenarena bleibt unabhängig")
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails,1))
