extends Node
## Fotos aus dem echten Godot-Fenster, nicht aus einem nachgebauten Menü.
func capture(path:String)->void:
	for i in 4:
		await RenderingServer.frame_post_draw
	var image:=get_viewport().get_texture().get_image()
	assert(image!=null and not image.is_empty())
	assert(image.save_png(path)==OK)
	print("Screenshot: ",path)

func _ready()->void:
	var main:=get_node("/root/Main")
	RenderingServer.render_loop_enabled=false
	while not (main.game and main.game.ready_to_play):
		await get_tree().process_frame
	var g:Game=main.game
	g.save_path=""
	var p:Player=g.players[g.me]
	p.frozen=true
	g.srv_admin_mode(true)
	var panel:AdminPanel=main.hud.admin_panel
	var out:String=Net.args.get("out","/tmp/creative-screenshots")
	DirAccess.make_dir_recursive_absolute(out)
	panel.open(false)
	RenderingServer.render_loop_enabled=true
	await capture(out+"/Admin_Inventar_Ingame.png")
	panel.open(true)
	panel.tabs.current_tab=1
	await capture(out+"/Admin_Baumenue_Marine_Ingame.png")
	panel.close()
	get_tree().quit()
