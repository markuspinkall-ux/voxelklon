extends Node
## Regression for the supplied HUD atlas, wallet and equipment shortcuts.
func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play and main.game.players.has(1)):
		await get_tree().physics_frame
	var game: Game = main.game
	game.save_path = ""
	var hud: Hud = main.hud
	var p: Player = game.players[1]
	var inv: Inv = game.stats[1].inv
	for i in Inv.GEAR_COUNT:
		inv.slots[Inv.EQUIP + i] = [["saber",1],["pistol",1],["pick",1],["shovel",1]][i]
	inv.gold = 123456
	game._send_inv(1)
	await get_tree().process_frame
	assert(hud.gold_display.text == "123456")
	for i in Inv.GEAR_COUNT:
		assert(hud.gear_icons[i].texture == Hud.icon(inv.item_at(Inv.EQUIP + i)))
		p.select_shortcut(i)
		await get_tree().process_frame
		await get_tree().process_frame
		assert(p.sel == Inv.EQUIP + i)
		for j in Inv.GEAR_COUNT:
			assert(hud.gear_marks[j].visible == (i == j))
	p._wheel(1)
	await get_tree().process_frame
	await get_tree().process_frame
	assert(p.sel == 0)
	for mark in hud.gear_marks:
		assert(not mark.visible)
	inv.slots[Inv.EQUIP + 1] = null
	inv.gold = 765
	game._send_inv(1)
	await get_tree().process_frame
	assert(hud.gear_icons[1].texture == null)
	assert(hud.gold_display.text == "765")
	hud.root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	for extent in [Vector2(1280,720), Vector2(1920,1080), Vector2(1024,576)]:
		hud.root.size = extent
		for i in 5:
			await get_tree().process_frame
		var vp := Rect2(Vector2.ZERO, extent)
		assert(vp.encloses(hud.gear_panel.get_global_rect()))
		assert(vp.encloses(hud.gold_panel.get_global_rect()))
		var gear := hud.gear_panel.get_global_rect()
		var quick := hud.bar_box.get_global_rect()
		assert(gear.position.y < quick.position.y)
		assert(absf(gear.end.y - quick.position.y - 8.0 * minf(hud.bar_box.scale.y,hud.gear_panel.scale.y)) < 0.1)
		for cell in hud.hot:
			assert(not gear.intersects(cell.get_global_rect()))
		assert(not hud.gold_panel.get_global_rect().intersects(hud.top.get_global_rect()))
		assert(not hud.gold_panel.get_global_rect().intersects(hud.goal.get_global_rect()))
		for bar: ProgressBar in hud.bars.values():
			assert(not hud.gear_panel.get_global_rect().intersects(bar.get_parent().get_global_rect()))
		assert(not hud.gear_panel.get_global_rect().intersects(hud.radar.get_global_rect()))
	print("Piraten-HUD: Gold, vier Ausrüstungsslots, Mausrad und Layout OK")
	get_tree().quit()
