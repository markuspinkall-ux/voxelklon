extends "res://tests/runden.gd"

func _ready()->void:
	var main:=get_node("/root/Main")
	while not (main.game and main.game.ready_to_play):await get_tree().physics_frame
	g=main.game
	p=g.players[1]
	p.frozen=true
	g.save_path=""
	for m in ["tavern_counter","tavern_chair","tavern_table","tavern_glasses","tavern_torch","pirate_woman","goat","komodo","doberman"]:
		check(Catalog.has_model(m),"Modell "+m)
	for kind in ["bar_table","bar_poker"]:
		var table:=PiratesHarbor.furniture(kind,true)
		add_child(table)
		for n in PiratesHarbor.SEATS.size():
			var chair:Node3D=table.get_child(2+n*2)
			var outward:=chair.position.normalized()
			var back:=Vector3.ZERO
			var count:=0
			for mesh_node in chair.find_children("*","MeshInstance3D",true,false):
				var mesh_instance:MeshInstance3D=mesh_node
				for surface in mesh_instance.mesh.get_surface_count():
					for vertex in mesh_instance.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
						var local:=table.to_local(mesh_instance.to_global(vertex))-chair.position
						if local.y>.8:
							back+=local
							count+=1
			check(count>0 and (back/maxi(1,count)).dot(outward)>.12,"%s: Stuhl %d zeigt zum Tisch" % [kind,n+1])
		table.queue_free()
	var look:=Figure.clean({"model":"pirate_woman"})
	var figure:=Figure.build(look)
	add_child(figure)
	var a:AnimationPlayer=figure.find_child("AnimationPlayer",true,false)
	check(a!=null and a.has_animation("idle"),"Anne Blackwood mit Idle-Animation")
	Figure.move(figure,look,2.0)
	Figure.move(figure,look,0.0)
	figure.queue_free()
	_natural_animals()
	var pos:=g.terrain.coast_at(0.0,-12.0)
	var goat:=g._make_beast(60001,"goat",pos)
	var lizard:=g._make_beast(60002,"komodo",pos+Vector3(2,0,0))
	g._hurt_crab(goat,999.0,pos)
	g._hurt_crab(lizard,999.0,pos)
	check(all(func(o):return o.type=="p_goat_raw").size()==3,"Ziege hinterlässt drei Stück Fleisch")
	check(all(func(o):return o.type=="p_leather").size()==2,"Waran hinterlässt zwei Stück Leder")
	check(Catalog.ITEMS.goat_raw.cooks=="goat_cooked","Ziegenfleisch kochbar")
	check(not g.crabs.values().any(func(c):return c is Beast and c.kind=="doberman" and not c.isle.form.has("navy")),"Wachhunde nicht auf normalen Inseln")
	_night_test()
	await _salt_test()
	print("ERGEBNIS: ",fails," Fehler")
	get_tree().quit(mini(fails,1))


func _natural_animals() -> void:
	var counts := {"goat":0, "komodo":0}
	var groups := {"goat":0, "komodo":0}
	for seed_ in 100:
		for nr in 30:
			for kind in counts:
				var count := Beast.island_population(seed_,nr,kind)
				if count>0:counts[kind]+=1
				if count>1:groups[kind]+=1
	check(counts.goat>=2100 and counts.goat<=2400 and groups.goat>0, "Ziegen auf etwa 75 Prozent der Inseln, auch in Gruppen")
	check(counts.komodo>=1650 and counts.komodo<=1950 and groups.komodo>0, "Komodowarane auf etwa 60 Prozent der Inseln, auch zu zweit")
	var old_world := g.world
	for seed_ in 100:
		if Beast.island_population(seed_,0,"goat")==3 and Beast.island_population(seed_,0,"komodo")==2:
			g.world=seed_
			break
	for b in g.crabs.values():
		if b is Beast and b.kind in counts:
			g.crabs.erase(b.id)
			b.queue_free()
	g._prowl(g.terrain)
	check(g.crabs.values().filter(func(b):return b is Beast and b.kind=="goat" and b.isle==g.terrain).size()==3,"Drei wilde Ziegen werden auf bestehender Insel erzeugt")
	check(g.crabs.values().filter(func(b):return b is Beast and b.kind=="komodo" and b.isle==g.terrain).size()==2,"Zwei wilde Warane werden auf bestehender Insel erzeugt")
	g.world=old_world

func _night_test() -> void:
	check(Catalog.has_model("skeleton_animated"), "Original-Skelett importiert")
	var model := Catalog.scene("skeleton_animated")
	add_child(model)
	var animation: AnimationPlayer = model.find_child("AnimationPlayer", true, false)
	check(animation != null and not animation.get_animation_list().is_empty(), "Skelett mit Originalanimation")
	model.queue_free()
	var before := g.clock
	var kinds := func(): return g.crabs.values().filter(func(c): return c is NightSkeleton)
	var at := g.terrain.at(g.terrain.mid.x, g.terrain.mid.y)
	put(at)
	g.clock = Catalog.DAY * .25
	g._night_skeletons()
	check(kinds.call().is_empty(), "Tagsüber keine Skelette")
	g.clock = Catalog.DAY * .8
	g._night_skeletons()
	var night: Array = kinds.call()
	check(not night.is_empty(), "Nachts erscheinen Skelette")
	if not night.is_empty():
		var skeleton: NightSkeleton = night[0]
		check(skeleton.hp == 100 and skeleton.position.distance_to(p.net_pos) > 10, "Skelett 100 HP, Sicherheitsabstand beim Erscheinen")
		skeleton.think(.1)
		check(skeleton.prey == 1, "Greift ohne Provokation an")
		check(skeleton.bar != null and skeleton.shown_hp == 100, "Lebensbalken über dem Skelett")
		var near := skeleton.isle.at(skeleton.position.x + 1.1, skeleton.position.z)
		put(near)
		var hp: float = g.stats[1].hp
		skeleton.think(.1)
		check(is_equal_approx(g.stats[1].hp, hp - 14.0), "Nahkampftreffer kostet 14 Leben")
		g.stats[1].hp = hp
		g._hurt_crab(skeleton, 40, p.net_pos)
		check(skeleton.hp == 60, "Treffer zieht 40 HP ab")
		skeleton._refresh_bar()
		check(skeleton.shown_hp == 60, "Lebensbalken zeigt verbleibende HP")
		var packet := g._creatures(p.net_pos)
		var encoded := false
		for o in range(0, packet.size() - 14, 15):
			if packet.decode_u16(o) == skeleton.id:
				encoded = packet.decode_u8(o + 14) == 60
		check(encoded, "Lebenspunkte im Netzwerkzustand")
		var gold := all(func(o): return o.type == "p_gold").size()
		g._hurt_crab(skeleton, 100, p.net_pos)
		var drops := all(func(o): return o.type == "p_gold").size() - gold
		check(skeleton.dead and drops >= 2 and drops <= 5, "Tödlicher Treffer lässt Gold fallen")
		g.skeleton_cooldown.clear()
		g._night_skeletons()
	g.clock = Catalog.DAY * .25
	g._night_skeletons()
	check(kinds.call().is_empty(), "Bei Sonnenaufgang verschwinden Skelette")
	g.clock = before

func _salt_test() -> void:
	check(Catalog.has_model("salt_giant"), "Salzriese: GLB vorhanden")
	var model := Catalog.scene("salt_giant")
	add_child(model)
	var animation: AnimationPlayer = model.find_child("AnimationPlayer", true, false)
	check(animation != null and animation.has_animation("Motion") and animation.get_animation("Motion").length > 12.0, "Originalanimation Motion ist importiert")
	model.queue_free()
	g.clock = Catalog.DAY * .25
	var kind := func(): return g.crabs.values().filter(func(c): return c is SaltGiant)
	check(not SaltGiant.foreign_island(g, g.terrain), "Startinsel bleibt frei")
	var foreign: Terrain = null
	for t in g.isles:
		if SaltGiant.foreign_island(g, t):
			foreign = t
			break
	check(foreign != null, "Fremde Insel vorhanden")
	if foreign == null:
		return
	put(Vector3(foreign.mid.x, 3.0, foreign.mid.y))
	g._watch()
	await until(func(): return foreign.state == Terrain.AWAKE and g.waiting.is_empty(), 25)
	check(foreign.state == Terrain.AWAKE, "Fremde Insel geladen")
	if foreign.state != Terrain.AWAKE:
		return
	var spot := foreign.at(foreign.mid.x, foreign.mid.y)
	put(spot)
	g._salt_giants()
	check(kind.call().is_empty() and not SaltGiant.hunter(g, p), "Ohne fertiges Schiff kein Riese")
	var sid := g._spawn("ship", g.terrain.coast_at(1.0, 25.0), 0.0, 0, 1.0, {"stage":0, "have":{}, "aboard":[], "helm":0}, 1)
	g._salt_giants()
	check(kind.call().is_empty(), "Unfertiger Schiffsrumpf reicht nicht")
	g._set_data(sid, {"stage":Catalog.SHIP.size(), "have":{}, "aboard":[], "helm":0})
	check(SaltGiant.hunter(g, p), "Fertiges Bündnisschiff schaltet Gegner auf fremder Insel frei")
	for i in 12:
		g._salt_giants()
		if not kind.call().is_empty():
			break
	check(kind.call().size() == 1, "Genau ein Salzriese auf der Insel")
	if kind.call().is_empty():
		return
	var giant: SaltGiant = kind.call()[0]
	check(giant.hp == 240 and giant.bar != null and giant.shown_hp == 240, "240 HP mit Lebensbalken")
	g._night_skeletons()
	check(g.crabs.has(giant.id), "Salzriese bleibt auch tagsüber")
	var close := foreign.at(giant.position.x + 1.8, giant.position.z)
	put(close)
	var hp: float = g.stats[1].hp
	giant.think(.1)
	check(giant.prey == 1 and is_equal_approx(g.stats[1].hp, hp - 24.0), "Salzriese greift an und verursacht 24 Schaden")
	g.stats[1].hp = hp
	g._hurt_crab(giant, 60.0, close)
	giant._refresh_bar()
	check(giant.shown_hp == 180, "Lebensbalken nach Treffer")
	var packet := g._creatures(p.net_pos)
	var synced := false
	for o in range(0, packet.size() - 14, 15):
		if packet.decode_u16(o) == giant.id:
			synced = packet.decode_u8(o+14) == 180 and packet.decode_u8(o+13) == Beast.KINDS.find("salt_giant") + 10
	check(synced, "Salzriese und HP im Netzwerkpaket")
	var gold := all(func(o): return o.type=="p_gold").size()
	g._hurt_crab(giant, 999.0, close)
	var coins := all(func(o): return o.type=="p_gold").size() - gold
	check(giant.dead and coins >= 10 and coins <= 16 and all(func(o):return o.type=="p_ore" and o.hp==3).size()>0 and all(func(o):return o.type=="p_powder" and o.hp==3).size()>0, "Bossbeute: Gold, Erz und Schwarzpulver")
	g._salt_giants()
	check(kind.call().is_empty(), "Kein sofortiger Respawn nach Sieg")
