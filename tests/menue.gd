extends Node
## Bild vom Startmenü: --bot=res://tests/menue.gd --out=/tmp/menue.png
func _ready() -> void:
	for i in 10:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(Net.args.get("out", "/tmp/menue.png"))
	get_tree().quit()
