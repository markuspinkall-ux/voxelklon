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
	await click(find(menu, "charakter"))
	var p: CharPanel = menu.get_children().filter(func(c): return c is CharPanel)[0]
	check(not menu.root.visible and p.size == menu.root.size, "Schild „Charakter“ öffnet die Seite in voller Größe")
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
	check(Figure.clean({}, 0) == {"model": "pirate", "hat": "own", "tone": 0, "vest": 0} and Figure.clean({}, 1) == {"model": "captain", "hat": "own", "tone": 0, "vest": 0}, "alte Spielstände bekommen Seebär oder Kapitän")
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
