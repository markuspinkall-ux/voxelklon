extends Node
## Charakter erstellen im Startmenü mit echten Klicks, danach Figuren und alte Spielstände:
## xvfb-run godot --path . --rendering-method gl_compatibility --audio-driver Dummy -- --bot=res://tests/charakter.gd --out=/tmp/charakter.png
var fails := 0

func check(ok: bool, what: String) -> void:
	print(("ok      " if ok else "FEHLER  ") + what)
	fails += int(not ok)

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func click(c: Control) -> void:
	if DisplayServer.get_name()=="headless":
		(c as BaseButton).pressed.emit()
		await frames(3)
		return
	var at: Vector2 = get_window().get_screen_transform() * c.get_global_rect().get_center()
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
		await frames(3)

func find(root: Node, n: String) -> Control:
	return root.find_child(n, true, false)

func _ready() -> void:
	var before := [Cfg.look, Cfg.player_name]
	Cfg.look = {}
	await frames(5)
	var menu: Menu = get_node("/root/Main").menu
	var support := find(menu, "PatreonSupport") as TextureButton
	var options := find(menu, "TitleOptions") as ScrollContainer
	check(support != null and support.is_visible_in_tree() and support.texture_normal != null and support.texture_normal.resource_path == "res://ui/menu_buttons/patreon.webp" and not support.tooltip_text.is_empty() and not support.disabled and support.pressed.get_connections().size() == 1, "Patreon-Button im Titelmenü, auch ohne Konto")
	if support and options:
		check(menu.root.get_global_rect().encloses(support.get_global_rect()) and not options.get_global_rect().intersects(support.get_global_rect()), "Patreon bleibt sichtbar, ohne die Menüeinträge zu überlappen")
	check(menu.who.get_theme_stylebox("panel") is StyleBoxEmpty, "Spielername und Abmelden haben keinen Hintergrund")
	var title_options := options.get_child(0) as VBoxContainer
	check(title_options.get_combined_minimum_size().y <= options.size.y + 1, "Titelmenü passt ohne Scrollen bei 1280×720")
	# Auch mit gespeichertem Charakter, allen normalen Schildern und einem langen Serverstatus.
	var prev_look := Cfg.look
	Cfg.look = Figure.clean({"model":"pirate"})
	menu._show_who()
	menu.member_signs.show()
	menu.staff_sign.show()
	menu.guest_signs.hide()
	menu.status.text = "Mit dem Server verbunden. 24 von 24 spielen.\nTag 20, Schiff 5 von 5 Teilen"
	await frames(3)
	check(title_options.get_combined_minimum_size().y <= options.size.y + 1, "Angemeldeter Spieler mit Verwaltung passt ohne Scrollen")
	# Dieselben zusätzlichen Zeilen wie bei einem gespeicherten Solospiel, ohne Spielstände zu verändern.
	var saved_day := menu._line(title_options, "Tag 13", 15)
	var saved_sign := menu._sign(title_options, "neue_insel", Callable())
	await frames(3)
	check(title_options.get_combined_minimum_size().y <= options.size.y + 1, "Auch mit gespeichertem Solospiel kein Scrollen")
	title_options.remove_child(saved_day)
	title_options.remove_child(saved_sign)
	saved_day.queue_free()
	saved_sign.queue_free()
	Cfg.look = prev_look
	menu._account_changed()
	await frames(3)
	check(Menu.PATREON_URL == "https://www.patreon.com/cw/HijackedShip/membership", "Patreon-Zieladresse entspricht dem Mitgliedschaftslink")
	for page in ["einstellungen", "lizenzen"]:
		await click(find(menu, page))
		var panel := menu.pop.get_theme_stylebox("panel") as StyleBoxFlat
		check(menu.pop.visible and panel.bg_color == Style.forum_panel().bg_color, "%s nutzt den braunen Forumhintergrund" % page)
		check((menu.pop.theme.get_stylebox("normal", "Button") as StyleBoxFlat).bg_color == Style.WOOD, "%s nutzt die braunen Forumknöpfe" % page)
		await click(find(menu, page))
	await click(find(menu, "charakter"))
	var p: CharPanel = menu.get_children().filter(func(c): return c is CharPanel)[0]
	check(not menu.root.visible and p.size == menu.root.size, "Schild „Charakter“ öffnet die Seite in voller Größe")
	var card := p.find_children("*", "PanelContainer", true, false)[0] as PanelContainer
	check((card.get_theme_stylebox("panel") as StyleBoxFlat).bg_color == Style.forum_panel().bg_color, "Charakterauswahl im braunen Forenfarbschema")
	check((find(p, "model_captain").get_theme_stylebox("normal") as StyleBoxFlat).bg_color == Style.WOOD, "Charakterkacheln in Braun")
	await _preview_models(p)
	await click(find(p, "model_captain"))
	check(p.look.model == "captain" and p.look.hat == "own" and find(p, "vest_1") == null, "Kapitän hat seinen eigenen Hut und keine Weste")
	for m in ["barbarian", "dwarf"]:
		await click(find(p, "model_" + m))
		check(p.look.model == m and find(p, "hat_own") == null and find(p, "vest_1") == null, "%s ist wählbar, ohne eigenen Hut und ohne Weste" % Figure.MODELS[m].title)
	await click(find(p, "model_pirate"))
	await click(find(p, "tone_5"))
	await click(find(p, "hat_hat_tricorn"))
	await click(find(p, "vest_2"))
	p.name_edit.text = "Rote Anna"
	p.name_edit.text_changed.emit("Rote Anna")
	await frames(4)
	if Net.args.has("out"):
		get_viewport().get_texture().get_image().save_png(Net.args["out"])
	var want := {"model": "pirate", "hat": "hat_tricorn", "tone": 5, "vest": 2}
	await click(p.find_children("*", "Button", true, false).filter(func(b): return b.text == "Speichern")[0])
	check(menu.root.visible and Cfg.look == want and Cfg.player_name == "Rote Anna", "Speichern übernimmt Aussehen und Name")
	var f := ConfigFile.new()
	f.load(Cfg.PATH)
	check(f.get_value("s", "look") == want and f.get_value("s", "player_name") == "Rote Anna", "steht nach einem Neustart noch da")
	if Net.args.has("out"):
		get_viewport().get_texture().get_image().save_png(Net.args["out"].replace(".png", "_menue.png"))
	check(Figure.clean({}, 0) == {"model": "pirate", "hat": "own", "tone": 0, "vest": 0} and Figure.clean({}, 1) == {"model": "captain", "hat": "own", "tone": 0, "vest": 0}, "alte Spielstände behalten ihre originalen Figuren")
	check(Figure.clean({"model": "../x", "hat": 7, "tone": 99, "vest": "a"}) == {"model": "pirate", "hat": "own", "tone": Figure.TONES.size() - 1, "vest": 0}, "Unsinn aus dem Netz wird ersetzt")
	for m in Figure.MODELS:
		for h in Figure.HATS:
			var n := Figure.build(Figure.clean({"model": m, "hat": h, "tone": 3, "vest": 1}))
			check(n.find_children("*", "MeshInstance3D", true, false).size() >= 1, "Figur %s mit Hut „%s“" % [m, Figure.HATS[h]])
			n.free()
	for m in ["barbarian", "dwarf"]:
		var n := Figure.build(Figure.clean({"model": m, "hat": "hat_tricorn"}))
		add_child(n)
		var a: AnimationPlayer = n.find_child("AnimationPlayer", true, false)
		var clips := []
		for v in [0.0, 1.5, 6.0]:
			Figure.move(n, {"model": m}, v)
			clips.append(String(a.current_animation))
		var box: AABB = n.find_children("*", "MeshInstance3D", true, false)[0].mesh.get_aabb()
		check(clips == ["idle", "walk", "run"] and n.find_children("*", "BoneAttachment3D", true, false).size() == 1, "%s steht, geht und rennt, der Hut sitzt am Kopf" % Figure.MODELS[m].title)
		check(box.end.y > 1.55 and box.end.y < 1.9 and absf(box.position.y) < 0.02, "%s passt durch Türen und steht auf dem Boden (%.2f m)" % [Figure.MODELS[m].title, box.end.y])
		n.free()
	Cfg.look = before[0]
	Cfg.player_name = before[1]
	Cfg.save()
	print("ERGEBNIS: %d Fehler" % fails)
	get_tree().quit(mini(fails, 1))


func _preview_models(p: CharPanel) -> void:
	var original := p.look.duplicate()
	var names := ["Elias Reed","Edward Crowe","Silas Hawke","Tobias Flint","Anne Blackwood"]
	var i := 0
	for model in Figure.MODELS:
		var tile := find(p,"model_"+model)
		var stage_: SubViewportContainer = tile.find_children("*","SubViewportContainer",true,false)[0]
		var figure: Node3D = stage_.get_meta("figure")
		check(is_equal_approx(figure.rotation_degrees.y,0.0 if model=="pirate_woman" else 180.0),"Vorderansicht: "+model)
		var anim := figure.find_child("AnimationPlayer",true,false) as AnimationPlayer
		if not anim:anim=figure.find_child("PreviewIdle",true,false) as AnimationPlayer
		check(stage_.get_meta("model")==model and figure.scene_file_path.ends_with("/"+model+".glb"), "Kachel zeigt eigenes Modell: "+model)
		check(Figure.MODELS[model].title==names[i], "Piratenname: "+names[i])
		i+=1
		check(stage_.get_child(0).render_target_update_mode in [SubViewport.UPDATE_WHEN_VISIBLE,SubViewport.UPDATE_ALWAYS,SubViewport.UPDATE_WHEN_PARENT_VISIBLE] and anim!=null and anim.is_playing(), "Animierte Kachel: "+model)
		if anim:
			var before := anim.current_animation_position
			await frames(6)
			check(not is_equal_approx(before,anim.current_animation_position),"Idle schreitet voran: "+model)
		await click(tile)
		check(p.look.model==model and p.big.get_meta("model")==model and p.doll.scene_file_path.ends_with("/"+model+".glb"),"Große Ansicht zeigt "+model)
		var large := p.doll.find_child("AnimationPlayer",true,false) as AnimationPlayer
		if not large:large=p.doll.find_child("PreviewIdle",true,false) as AnimationPlayer
		check(large!=null and large.is_playing(),"Große Ansicht animiert: "+model)
	p.choose("model",original.model)
	p.choose("hat",original.hat)
	await frames(3)
