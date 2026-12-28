extends Node
## Bild vom Startbildschirm: --bot=res://tests/menue.gd --out=/tmp/menue.png
func _ready() -> void:
	var pop: String = Net.args.get("pop", "")
	if pop != "":
		for b in get_node("/root/Main").menu.find_children("*", "TextureButton", true, false):
			if b.name == pop.to_lower():
				b.pressed.emit()
	for i in 6:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(Net.args.get("out", "/tmp/menue.png"))
	if Net.args.has("klick"):
		await _click()
	get_tree().quit()

## Schilder mit echten Mausklicks: Neue Insel fragt nach, Solospiel startet
func _click() -> void:
	var main := get_node("/root/Main")
	var signs: Array = main.menu.find_children("*", "TextureButton", true, false).filter(func(b): return b.is_visible_in_tree())
	print("%s  neun Schilder bei gespeicherter Insel" % ("ok    " if signs.size() == 9 else "FEHLER"))
	for i in [2, 1]:
		var at: Vector2 = get_window().get_screen_transform() * signs[i].get_global_rect().get_center()
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			e.position = at
			e.global_position = at
			Input.parse_input_event(e)
			for k in 3:
				await get_tree().process_frame
		if i == 2:
			var ask: Array = main.menu.find_children("*", "Label", true, false).filter(func(l): return "verwerfen" in l.text and l.visible)
			print("%s  Neue Insel fragt erst nach" % ("ok    " if ask.size() == 1 and main.game == null else "FEHLER"))
	for k in 30:
		await get_tree().process_frame
	print("%s  Solospiel startet" % ("ok    " if main.game != null and main.menu == null else "FEHLER"))
