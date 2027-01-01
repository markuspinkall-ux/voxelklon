extends Node
## Regression: all buttons (including admin and available update) fit, and chat
## stays clear of every status bar, including the temporary underwater air bar.

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.players.has(1)):
		await get_tree().physics_frame
	var hud: Hud = main.hud
	hud.set_process(false)
	hud._show_pause(true)
	var buttons := hud.pause.find_children("*", "Button", true, false)
	for b: Button in buttons:
		b.show()
		if b.get_class() == "Button" and b.text == "":
			b.text = "Auf v0.21.7 aktualisieren"
	hud.chat_hint.show()
	hud.chat_badge.text = "60"
	hud.chat_badge.show()
	hud.bars.air.get_parent().show()
	hud.chat_panel.show()
	var ok := true
	# Vary the logical layout size independently of the headless display.
	hud.root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	for extent in [Vector2(1280,720), Vector2(1920,1080), Vector2(1024,576)]:
		hud.root.size = extent
		for i in 8:
			await get_tree().process_frame
		ok = _check(hud, buttons) and ok
	# At very small logical sizes the menu stays inside the viewport and scrolls.
	hud.root.size = Vector2(640, 360)
	for i in 8:
		await get_tree().process_frame
	var scroll := hud.pause.get_child(0) as ScrollContainer
	ok = ok and Rect2(Vector2.ZERO, hud.root.size).encloses(hud.pause.get_global_rect())
	ok = ok and scroll.get_v_scroll_bar().visible
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	for i in 4:
		await get_tree().process_frame
	var last := buttons[-1] as Button
	ok = ok and scroll.get_global_rect().encloses(last.get_global_rect())
	print("HUD-Layout: ", "OK" if ok else "FEHLER")
	get_tree().quit(0 if ok else 1)

func _check(hud: Hud, buttons: Array) -> bool:
	var ok := true
	var viewport := Rect2(Vector2.ZERO, hud.root.size)
	var scroller := hud.pause.get_child(0) as ScrollContainer
	print("HUD viewport ", viewport, " pause ", hud.pause.get_global_rect(), " scroll ", scroller.get_global_rect())
	ok = ok and viewport.encloses(hud.pause.get_global_rect())
	for b: Button in buttons:
		var r := b.get_global_rect()
		print(b.text, ": ", r)
		ok = ok and scroller.get_global_rect().encloses(r)
	for bar: ProgressBar in hud.bars.values():
		var row := bar.get_parent() as Control
		ok = ok and not hud.chat_hint.get_global_rect().intersects(row.get_global_rect())
		ok = ok and not hud.chat_panel.get_global_rect().intersects(row.get_global_rect())
	ok = ok and not hud.chat_panel.get_global_rect().intersects(hud.chat_hint.get_global_rect())
	return ok
