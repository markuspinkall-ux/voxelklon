extends Node
## Run once with --solo, once with --join against a test server.
func _ready() -> void:
	var main := get_node("/root/Main")
	var view: TitleLoading
	var last := 0.0
	var saw_full := false
	var seen := false
	var until := Time.get_ticks_msec() + 110000
	while Time.get_ticks_msec() < until:
		if main.loading_view:
			view = main.loading_view
			seen = true
			assert(main.menu != null and not main.menu.root.get_node("TitleOptions").visible)
			assert(view.shown >= last and view.shown <= view.target)
			last = view.shown
			if view.target >= 1.0:
				assert(main.game.entry_synced and main.game.players.has(main.game.me))
			if view.shown >= 1.0:
				saw_full = true
			if main.game:
				assert(not main.game.ready_to_play)
				assert(not main.hud.visible)
		elif seen:
			assert(saw_full and main.game.ready_to_play and main.game.entry_synced)
			assert(main.menu == null and main.hud.visible)
			print("Titelmenü: echter Beitritt, Fortschritt 0–100 %, erst dann Spielansicht OK")
			main.leave()
			await get_tree().process_frame
			assert(main.menu != null and not main.entering)
			Cfg.look = Figure.clean({"model":"pirate_woman"})
			main.menu._show_who()
			var avatar = main.menu.who.find_child("PlayerPortrait", true, false)
			assert(avatar != null and avatar.texture != null and avatar.get_child(0).get_meta("model") == "pirate_woman")
			assert(avatar.custom_minimum_size == Vector2(88, 88))
			print("Titelmenü: zurück zum Menü und echtes 3D-Porträt im Rahmen OK")
			get_tree().quit()
			return
		await get_tree().process_frame
	push_error("Ladeanzeige: Zeitlimit oder fehlender Wechsel, gesehen=%s, Fortschritt=%s, Ziel=%s, Phase=%s" % [seen, last, view.target if is_instance_valid(view) else -1, view.phase if is_instance_valid(view) else "kein Ladefenster"])
	get_tree().quit(1)
