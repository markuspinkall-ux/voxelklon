extends "res://tests/runden.gd"
## Papageien: sitzen in den Kronen, rufen und fliegen weiter.
## godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/papageien.gd

func _ready() -> void:
	var main := get_node("/root/Main")
	while not (main.game and main.game.ready_to_play):
		await get_tree().physics_frame
	g = main.game
	p = g.players[1]
	p.frozen = true
	g.save_path = ""
	await wait(0.3)
	# Papageien
	var cam := get_viewport().get_camera_3d()
	if cam:
		put(g.terrain.at(0, 0) + Vector3.UP * 0.2)
		var birds := Parrots.new()
		birds.game = g
		g.add_child(birds)
		await wait(0.3)
		var seated := func() -> int: return birds.birds.filter(func(b): return b.way == null and g.things.has(b.tree) and b.node.position.distance_to(Parrots.perch(g.things[b.tree])) < 0.1).size()
		check(seated.call() == Parrots.COUNT, "%d Papageien sitzen in den Kronen" % seated.call())
		birds.scare(birds.birds[0].node.position, 3.0)
		check(birds.birds[0].way != null, "Ein Schuss scheucht auf")
		var was: int = birds.birds[0].tree
		g._all("cl_gone", [birds.birds[1].tree, false])
		await until(func(): return birds.birds[0].way == null, 30)
		check(birds.birds[0].tree == was and g.things.has(was), "Er landet auf einer anderen Palme")
		check(birds.birds[1].way != null or g.things.has(birds.birds[1].tree), "Wessen Palme fällt, der fliegt weiter")
	print("ERGEBNIS: %s" % ("alles bestanden" if fails == 0 else "%d Fehler" % fails))
	get_tree().quit(mini(fails, 1))
