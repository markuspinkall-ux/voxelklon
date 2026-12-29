extends Node
## Server für graben.sh: Wer keinen Spaten hat, bekommt einen.

func _ready() -> void:
	while true:
		await get_tree().create_timer(0.2).timeout
		var g: Game = get_parent().game
		if g == null:
			continue
		for id in g.stats:
			if g.stats[id].inv.count("shovel") == 0:
				g.stats[id].inv.slots.fill(null)
				g.stats[id].inv.add("shovel", 1)
				g._send_inv(id)
