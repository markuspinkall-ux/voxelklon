extends "res://tests/runden.gd"
## Verify the actual ship asset, harbor discovery-independent label and visual animal/fish transforms.
func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	p.frozen = true
	g.save_path = ""
	var ship := Thing.make_model("ship")
	var deck := ship.find_child("deck",true,false) as MeshInstance3D
	var original := Coarse.count(deck.mesh)
	var wheel := Thing.steering_wheel(ship)
	check(wheel != null,"Steuerrad vom Gestell getrennt")
	if wheel:
		var part := wheel.get_node("WheelMesh") as MeshInstance3D
		check(Coarse.count(part.mesh)==4572,"Nur die 4572 Raddreiecke drehen sich")
		check(Coarse.count(deck.mesh)+Coarse.count(part.mesh)==original,"Keine Dreiecke verloren")
		check(deck.mesh.get_surface_count()==2 and part.mesh.surface_get_material(0)!=null,"Gestell und Deckmaterial bleiben erhalten")
		var fixed := deck.transform
		var center := wheel.position
		wheel.rotation.z=PI*.5
		check(deck.transform==fixed and wheel.position==center,"Feste Halterung, Drehung um Radmitte")
	ship.free()
	var chart := Chart.new()
	chart.game = g
	var harbor: Terrain = g.isles.back()
	harbor.seen = false
	check(harbor.form.has("harbor") and chart._label(harbor)=="Pirates Bar" and chart._tone(harbor)==Chart.HARBOR,"Hafen auf Karte vor der Entdeckung sichtbar")
	chart.free()
	if DisplayServer.get_name()!="headless":
		g.srv_admin_mode(true)
		g.srv_admin_fly(true)
		check(p.admin_flying and is_instance_valid(p.admin_bird),"Papageienflug aktiv")
		if is_instance_valid(p.admin_bird):
			check((p.admin_bird.basis*Vector3.BACK).normalized().dot(Vector3.FORWARD)>.99 and p.cam.position.z>0,"Papagei zeigt in Flugrichtung, Kamera hinter ihm")
		check(main.hud._prompt(p).contains("F9: landen"),"Flugsteuerung statt Essenshinweis")
		g.srv_admin_fly(false)
		g.srv_admin_mode(false)
		var sh: Shoals = g.find_children("*","Shoals",false,false)[0]
		sh.settle(g.terrain)
		var bad := 0
		for s in sh.shoals:
			sh._swim(s,.016)
			for j in s.pos.size():
				var x := s.show.multimesh.get_instance_transform(j)
				var lengths := x.basis.get_scale().abs()
				if not x.is_finite() or x.origin.length()>8.01 or not lengths.is_equal_approx(Vector3.ONE*s.size[j]):
					bad+=1
		check(bad==0,"Alle Fischinstanzen haben begrenzte, korrekte Transformationen (%d Fehler)" % bad)
		main.hud.map.show()
		await get_tree().process_frame
		await get_tree().process_frame
	print("ERGEBNIS: Grafikregression %d Fehler" % fails)
	get_tree().quit(mini(fails,1))
