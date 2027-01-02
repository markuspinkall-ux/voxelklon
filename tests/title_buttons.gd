extends Node
func _ready() -> void:
	var main := get_node("/root/Main")
	await get_tree().process_frame
	assert(main.menu != null)
	var menu: Menu = main.menu
	for n in ["beitreten","solospiel","neue_insel","charakter","verwaltung","forum","einstellungen","lizenzen","beenden","einloggen","registrieren","abmelden","patreon"]:
		var tex := load("res://ui/menu_buttons/%s.webp" % n) as Texture2D
		assert(tex != null and tex.get_width() > tex.get_height() * 2.6)
	var root := menu.root
	for n in ["beitreten","solospiel","charakter","verwaltung","forum","einstellungen","lizenzen","beenden","einloggen","registrieren","PatreonSupport"]:
		var b := root.find_child(n, true, false) as TextureButton
		assert(b != null and b.texture_normal.resource_path.begins_with("res://ui/menu_buttons/"))
		assert(b.stretch_mode == TextureButton.STRETCH_KEEP_ASPECT_CENTERED and b.pressed.get_connections().size() > 0)
	assert(Menu.PATREON_URL == "https://www.patreon.com/cw/HijackedShip/membership")
	print("Titelmenü: 13 Grafiken, proportionale Buttons und Signale OK")
	get_tree().quit()
